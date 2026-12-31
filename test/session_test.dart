import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/models.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('signing in, from the phone number to a complete profile', () async {
    final demo = DemoSense();
    final session = demo.sense.session;
    final states = <bool>[];
    session.addListener(() => states.add(session.isSignedIn));
    await demo.sense.start();
    expect(session.isSignedIn, isFalse);

    await expectLater(session.requestOtp('123'), failsWith(StylzErrorKind.invalid));
    await session.requestOtp('9999900000');
    await expectLater(session.verifyOtp('0000'), failsWith(StylzErrorKind.invalid));
    expect(session.isSignedIn, isFalse);
    await session.verifyOtp('1234');
    expect(session.isSignedIn, isTrue);
    expect(states, [true]);
    expect(session.shopperName, 'Asha');

    expect((await session.loadProfile()).nextStep, StylzProfileStep.gender);
    expect((await session.saveGender(StylzGender.male)).nextStep, StylzProfileStep.bodyShape);
    final shapes = await session.bodyShapes();
    expect(shapes.every((shape) => shape.gender == StylzGender.male), isTrue);
    final afterShape = await session.saveBodyShape(StylzGender.male, shapes.first.id);
    expect(afterShape.nextStep, StylzProfileStep.faceScan);
    expect(session.isProfileComplete, isFalse);
    final photo = await demo.sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.faceScan);
    expect((await session.saveFacePhoto(photo!)).nextStep, StylzProfileStep.complete);
    expect(session.isProfileComplete, isTrue);

    await session.saveBodyShape(StylzGender.male, shapes.last.id);
    expect(demo.server.events, [
      'login_otp_sent',
      'login_success',
      'onboarding_user_info_complete',
      'onboarding_body_shape_complete',
      'onboarding_face_scan_complete',
      'onboarding_complete',
    ]);
  });

  test('a code without a request asks for a new one', () async {
    final demo = DemoSense();
    await demo.sense.start();
    await expectLater(demo.sense.session.verifyOtp('1234'), failsWith(StylzErrorKind.invalid));
  });

  test('a partner that sells to one gender never asks for it', () async {
    final demo = DemoSense();
    demo.server.config['shopperGender'] = 'FEMALE';
    await demo.signIn();
    final profile = await demo.sense.session.loadProfile();
    expect(profile.nextStep, StylzProfileStep.bodyShape);
    expect(profile.gender, StylzGender.female);
  });

  test('scores are cached for the shopper and gone after signing out', () async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    final scores = demo.sense.scores;
    final product = StylzDemoServer.products.first;
    int asked() =>
        demo.server.requests.where((request) => request.path == '/auth/score-outfit').length;

    expect(scores.knownScore(product), isNull);
    final both = await Future.wait([scores.load(product), scores.load(product)]);
    await scores.load(product);
    expect(asked(), 1);
    expect(scores.knownScore(product), both.first.overallScore);
    final event = demo.server.requests.lastWhere((request) => request.path == '/r').body;
    expect(event['eventName'], 'score_success');
    expect(event['additionalData'], containsPair('fitScore', both.first.overallScore! - 5));

    await demo.sense.session.signOut();
    expect(scores.knownScore(product), isNull);
    expect(demo.server.events.last, 'logout');
    await expectLater(scores.load(product), failsWith(StylzErrorKind.signInNeeded));
  });

  test('scores are cleared when the style profile changes', () async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    final product = StylzDemoServer.products.first;
    await demo.sense.scores.load(product);
    await demo.sense.session.saveBodyShape(StylzGender.female, 'RECTANGLE');
    expect(demo.sense.scores.knownScore(product), isNull);
  });

  test('a score that arrives after signing out is not kept for the next shopper', () async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    final product = StylzDemoServer.products.first;
    final loading = demo.sense.scores.load(product);
    final signingOut = demo.sense.session.signOut();
    await Future.wait([loading.then((_) {}, onError: (_) {}), signingOut]);
    expect(demo.sense.scores.knownScore(product), isNull);
  });

  test('the shopper, their profile and their scores are still there after a restart', () async {
    final storage = StylzMemoryStorage();
    final server = StylzDemoServer(delays: false);
    StylzSense launch() =>
        StylzSense.demo(host: HostCalls().host, server: server, storage: storage);
    final first = DemoSense();
    final before = launch();
    await before.start();
    await before.session.requestOtp('9999900000');
    await before.session.verifyOtp('1234');
    await before.session.saveGender(StylzGender.female);
    await before.session.saveBodyShape(StylzGender.female, 'OVAL');
    final photo = await first.sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.faceScan);
    await before.session.saveFacePhoto(photo!);
    final score = await before.scores.load(StylzDemoServer.products.first);

    final after = launch();
    var told = false;
    after.session.addListener(() => told = true);
    await after.start();
    expect(told, isTrue);
    expect(after.session.isSignedIn, isTrue);
    expect(after.session.shopperName, 'Asha');
    expect(after.session.isProfileComplete, isTrue);
    expect(after.scores.knownScore(StylzDemoServer.products.first), score.overallScore);
  });

  test('a new install does not find the last shopper in the iOS keychain', () async {
    final storage = StylzMemoryStorage();
    await storage.writeSecret('session', '{"token":"left-behind"}');
    final scripted = ScriptedSense((_) => json({}), storage: storage);
    await scripted.sense.start();
    expect(scripted.sense.session.isSignedIn, isFalse);
    expect(await storage.readSecret('session'), isNull);
  });

  test('deleting the account signs out, and a failure to delete does not', () async {
    final demo = DemoSense();
    await demo.signIn();
    demo.server.failNext('/auth/delete-account');
    await expectLater(demo.sense.session.deleteAccount(), failsWith(StylzErrorKind.server));
    expect(demo.sense.session.isSignedIn, isTrue);

    await demo.sense.session.deleteAccount();
    expect(demo.sense.session.isSignedIn, isFalse);
  });
}
