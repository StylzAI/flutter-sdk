import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _shapeStep = 'Which shape is closest to yours?';
const _faceStep = 'A clear view of your features.';
const _saveFace = 'Save face scan & continue';

void main() {
  late List<bool> results;
  setUp(() => results = []);

  Future<void> openProfileSteps(WidgetTester tester, StylzSense sense, {double textScale = 1}) =>
      tester.openFrom(
        sense,
        (context) async => results.add(await ensureStyleProfile(context, source: 'score_badge')),
        textScale: textScale,
      );

  Future<DemoSense> signedIn({StylzPhotoPicker? photoPicker}) async {
    final demo = DemoSense(photoPicker: photoPicker);
    await demo.signIn();
    return demo;
  }

  Future<void> chooseShape(WidgetTester tester) async {
    await tester.tapText('Feminine');
    await tester.tapText('Hourglass');
    await tester.tapText('Continue');
  }

  /// Decodes the photo first, because a picture without a size has no label on Flutter 3.22.
  Future<void> expectPhotoShown(WidgetTester tester) async {
    final photo = find.byType(Image);
    await tester.runAsync(
      () => precacheImage(tester.widget<Image>(photo).image, tester.element(photo)),
    );
    await tester.pumpAndSettle();
    expect(tester.getSize(photo).height, greaterThan(100));
    expect(find.bySemanticsLabel('Your photo'), findsOneWidget);
  }

  testWidgets('goes from gender to a complete profile and closes', (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    expect(find.text('2 OF 3 · PERSONALISATION'), findsOneWidget);
    expect(isEnabled(tester, 'Continue'), isFalse);
    await chooseShape(tester);
    expect(find.text('3 OF 3 · PERSONALISATION'), findsOneWidget);
    expect(find.text('Face forward, in natural light'), findsOneWidget);
    await tester.tapText('Take a selfie');
    await expectPhotoShown(tester);
    await tester.tapText(_saveFace);
    expect(partnerPage, findsOneWidget);
    expect(results, [true]);
    expect(demo.sense.session.isProfileComplete, isTrue);
    expect(demo.server.events, contains('onboarding_start'));
  });

  testWidgets('starts at the part that is missing', (tester) async {
    final demo = await signedIn();
    await demo.sense.session.saveGender(StylzGender.male);
    final shapes = await demo.sense.session.bodyShapes();
    await demo.sense.session.saveBodyShape(StylzGender.male, shapes.first.id);
    await openProfileSteps(tester, demo.sense);
    expect(find.text(_faceStep), findsOneWidget);
    expect(demo.server.events, isNot(contains('onboarding_start')));
    await tester.tapBack();
    expect(results, [false]);
  });

  testWidgets('a partner that sells to one gender is not asked for it', (tester) async {
    final demo = DemoSense();
    demo.server.config['shopperGender'] = 'FEMALE';
    await demo.signIn();
    await openProfileSteps(tester, demo.sense);
    expect(find.text('Your style direction'), findsNothing);
    expect(find.text('Hourglass'), findsOneWidget);
  });

  testWidgets('back returns from the face photo to body shape', (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    await tester.tapBack();
    expect(find.text(_shapeStep), findsOneWidget);
    await tester.tapText('Continue');
    expect(find.text(_faceStep), findsOneWidget);
    await tester.tapBack();
    await tester.tapBack();
    expect(results, [false]);
  });

  testWidgets('a quick change of gender shows and saves the last one', (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    await tester.tap(find.text('Feminine'));
    await tester.tap(find.text('Masculine'));
    await tester.pumpAndSettle();
    expect(find.text('Trapezoid'), findsOneWidget);
    expect(find.text('Hourglass'), findsNothing);
    expect(demo.sense.session.profile?.gender, StylzGender.male);
  });

  testWidgets('body shapes that fail to load can be tried again', (tester) async {
    final demo = await signedIn();
    demo.server.failNext('/onboarding/master-data');
    await openProfileSteps(tester, demo.sense);
    await tester.tapText('Feminine');
    expect(find.text('Hourglass'), findsNothing);
    await tester.tapText('Try again');
    expect(find.text('Hourglass'), findsOneWidget);
  });

  testWidgets('a body shape that fails to save stays chosen', (tester) async {
    final demo = await signedIn();
    demo.server.failNext('/onboarding/user-info', error: 'Something broke.');
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    expect(find.text('Something broke.'), findsOneWidget);
    await tester.tapText('Continue');
    expect(find.text(_faceStep), findsOneWidget);
  });

  testWidgets('a rejected face photo says what to change and asks for another', (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    await tester.tapText('Choose a photo');
    demo.server.failNext('/onboarding/face-data', status: 422);
    await tester.tapText(_saveFace);
    expect(find.textContaining('Please use a clear, well-lit selfie'), findsOneWidget);
    await tester.tapText('Take a selfie');
    expect(find.textContaining('Please use a clear, well-lit selfie'), findsNothing);
    await tester.tapText(_saveFace);
    expect(results, [true]);
  });

  testWidgets('a face photo that fails to send is kept, and a limit says how long to wait',
      (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    await tester.tapText('Take a selfie');
    demo.server.failNext('/onboarding/face-data', status: 429, headers: {'retry-after': '3000'});
    await tester.tapText(_saveFace);
    expect(find.text("That's a lot of tries. You can try again in 50 minutes."), findsOneWidget);
    await expectPhotoShown(tester);
    await tester.tapText('Try another photo');
    expect(find.text('Take a selfie'), findsOneWidget);
  });

  testWidgets('a refused camera, a broken picker and backing out leave the choice open',
      (tester) async {
    const denied = 'Allow camera access in your settings.';
    final picker = ScriptedPicker([
      const StylzException(StylzErrorKind.photoAccessDenied, denied),
      StateError('picker bug'),
      null,
    ]);
    final demo = await signedIn(photoPicker: picker);
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    await tester.tapText('Take a selfie');
    expect(find.text(denied), findsOneWidget);
    await tester.tapText('Choose a photo');
    expect(find.text("We couldn't open that photo. Please try another."), findsOneWidget);
    expect(demo.calls.errors, hasLength(1));
    await tester.tapText('Choose a photo');
    expect(find.text('Take a selfie'), findsOneWidget);
    expect(picker.asked, [
      StylzPhotoSource.camera,
      StylzPhotoSource.gallery,
      StylzPhotoSource.gallery,
    ]);
  });

  testWidgets('a sign-in that expires part way is renewed, and the photo is still sent',
      (tester) async {
    final demo = await signedIn();
    await openProfileSteps(tester, demo.sense);
    await chooseShape(tester);
    await tester.tapText('Take a selfie');
    demo.server.expireTokens(refreshToo: true);
    await tester.tapText(_saveFace);
    await tester.tapText('Sign in');
    await tester.enterText(find.byType(TextField), '9999900000');
    await tester.pump();
    await tester.tapText('Send verification code');
    await tester.enterText(find.byType(TextField), '1234');
    await tester.pumpAndSettle();
    expect(partnerPage, findsOneWidget);
    expect(results, [true]);
  });

  testWidgets('a double tap saves once, and leaving while saving is safe', (tester) async {
    final answer = Completer<http.Response>();
    final scripted = ScriptedSense(
      (request) => switch (request.path) {
        '/onboarding/status' => json({...sample('onboarding-status'), 'step': 'bodyShape'}),
        '/onboarding/master-data' => json(sample('master-data')),
        '/onboarding/user-info' => answer.future,
        _ => json({'ok': true}),
      },
    );
    await scripted.startSignedIn();
    await openProfileSteps(tester, scripted.sense);
    await tester.tap(button('Continue'));
    await tester.tap(button('Continue'));
    await tester.pump();
    expect(scripted.sentTo('/onboarding/user-info'), hasLength(1));
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    answer.complete(json({'ok': true}));
    await tester.pumpAndSettle();
    expect(partnerPage, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (size, textScale) in layouts) {
    testWidgets('fits $size at ${textScale}x text', (tester) async {
      final handle = tester.ensureSemantics();
      tester.useSize(size);
      final demo = await signedIn();
      await openProfileSteps(tester, demo.sense, textScale: textScale);
      await tester.tapText('Feminine');
      await tester.expectAccessible();
      expect(find.bySemanticsLabel(RegExp('^Hourglass')), findsOneWidget);
      await tester.tapText('Hourglass');
      await tester.tapText('Continue');
      await tester.expectAccessible();
      await tester.tapText('Take a selfie');
      await tester.expectAccessible();
      handle.dispose();
    });
  }
}
