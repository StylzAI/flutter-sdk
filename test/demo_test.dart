import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<DemoSense> ready() async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    return demo;
  }

  testWidgets('photos are uploaded, used for a try-on and deleted', (tester) async {
    final demo = await ready();
    final api = demo.sense.api;
    final product = StylzDemoServer.products.first;
    expect(await api.tryOnAvailable(), isTrue);
    expect(await api.tryOnPhotos(), isEmpty);
    expect(await api.lastTryOn(product), isNull);

    final photo = (await demo.sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.tryOn))!;
    final first = await api.uploadTryOnPhoto(photo);
    final second = await api.uploadTryOnPhoto(photo);
    expect((await api.tryOnPhotos()).map((saved) => saved.id), [second.id, first.id]);
    expect(demo.sense.imageProvider(first.imageUrl!), isA<MemoryImage>());

    final result = api.tryOn(photoId: first.id, product: product);
    for (var i = 0; i <= StylzDemoServer.tryOnPolls; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    final url = await result;
    expect(url, 'stylz-demo://try-on/rust-block-print-kurta');
    expect(await api.lastTryOn(product), url);
    expect((await api.tryOnHistory()).items.single.productUrl, product.productUrl);
    expect((await api.tryOnPhotos()).first.id, first.id);

    await api.deleteTryOnPhoto(first.id);
    expect((await api.tryOnPhotos()).single.id, second.id);
  });

  test('searches and recommendations', () async {
    final demo = await ready();
    final api = demo.sense.api;
    final haldi = await api.describeTheLook('something for a haldi');
    expect(haldi.items.map((item) => item.title), contains('Marigold Cotton Kurta'));
    expect(haldi.prompt, 'something for a haldi');
    expect((await api.describeTheLook('spacesuit')).isEmpty, isTrue);

    final photo = (await demo.sense.photos.pick(StylzPhotoSource.gallery, StylzPhotoUse.search))!;
    expect((await api.shopTheLook(photo)).items, isNotEmpty);
    final detected = await api.completeLookFromPhoto(photo);
    final looks = await api.completeLookForGarment(detected.garments.first);
    expect(looks.grouped, isTrue);

    final forYou = await api.forYou();
    final scores = <int>[for (final item in forYou.items) item.overallScore!];
    expect(scores, [...scores]..sort((int a, int b) => b.compareTo(a)));
  });

  test('every product has looks, and similar items never include it', () async {
    final demo = await ready();
    for (final product in StylzDemoServer.products) {
      final looks = await demo.sense.api.completeLook(product, maxCombinations: 2);
      expect(looks.categories, isNotEmpty, reason: product.title);
      expect(looks.categories.length, lessThanOrEqualTo(2));
      expect(looks.categories.every((look) => look.items.length >= 2), isTrue);
      final similar = await demo.sense.api.similar(product.productUrl, maxItems: 4);
      expect(similar.items, hasLength(4));
      expect(similar.items.map((item) => item.productUrl), isNot(contains(product.productUrl)));
    }
  });

  test('signed-out shoppers get recommendations without scores', () async {
    final demo = DemoSense();
    await demo.sense.start();
    final similar = await demo.sense.api.similar(StylzDemoServer.products.first.productUrl);
    expect(similar.items.every((item) => item.overallScore == null), isTrue);
  });

  test('scores and Just for you need a complete profile', () async {
    final demo = DemoSense();
    await demo.signIn();
    await expectLater(demo.sense.api.forYou(), failsWith(StylzErrorKind.invalid));
    await expectLater(
      demo.sense.scores.load(StylzDemoServer.products.first),
      failsWith(StylzErrorKind.invalid),
    );
  });

  test('a returning shopper finds their profile again', () async {
    final demo = await ready();
    await demo.sense.session.signOut();
    await demo.signIn();
    expect((await demo.sense.session.loadProfile()).bodyShapeId, isNotNull);
    expect(demo.sense.session.isProfileComplete, isTrue);

    await demo.sense.session.deleteAccount();
    await demo.signIn();
    expect((await demo.sense.session.loadProfile()).bodyShapeId, isNull);
  });

  test('expired tokens are refreshed, and signing in again is needed when that fails too',
      () async {
    final demo = await ready();
    demo.server.expireTokens();
    await demo.sense.api.forYou();
    demo.server.expireTokens(refreshToo: true);
    await expectLater(demo.sense.api.forYou(), failsWith(StylzErrorKind.signInNeeded));
    expect(demo.sense.session.isSignedIn, isFalse);
  });

  test('answers take a realistic time unless delays are off', () async {
    final server = StylzDemoServer();
    final sense = StylzSense.demo(host: HostCalls().host, server: server);
    final watch = Stopwatch()..start();
    await sense.start();
    expect(sense.isOn, isTrue);
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(200));
  });
}
