import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/widgets/button.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _firstPhoto = 'Choose your try-on photo';
const _generate = 'Generate my try-on';
const _making = 'Making your try-on';
const _result = 'Your look, visualised.';

final _product = StylzDemoServer.products.first;

void main() {
  Future<DemoSense> signedIn({int photos = 0, StylzPhotoPicker? photoPicker}) async {
    final demo = DemoSense(photoPicker: photoPicker);
    await demo.signIn();
    for (var i = 0; i < photos; i++) {
      final photo =
          await StylzDemoPhotoPicker().pick(StylzPhotoSource.gallery, StylzPhotoUse.tryOn);
      await demo.sense.api.uploadTryOnPhoto(photo!);
    }
    return demo;
  }

  Future<void> open(
    WidgetTester tester,
    StylzSense sense, {
    StylzProduct? product,
    double textScale = 1,
  }) =>
      tester.openFrom(
        sense,
        (context) => openTryOn(context, product ?? _product),
        textScale: textScale,
      );

  Iterable<StylzDemoRequest> sent(DemoSense demo, String path) =>
      demo.server.requests.where((request) => request.path == path);

  Future<void> leave(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  group('the product page button', () {
    testWidgets('signs the shopper in, then opens try-on', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(demo.sense, Center(child: StylzTryOnButton(product: _product)));
      await tester.tapText('Try it on');
      expect(find.text('One code before your preview.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '9999900000');
      await tester.pump();
      await tester.tapText('Send verification code');
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pumpAndSettle();
      expect(find.text('See the look on you.'), findsOneWidget);
      expect(find.text(_product.title!), findsOneWidget);
      expect(demo.server.events.first, 'try_on_click');
    });

    testWidgets('is not there without a picture, or with try-on off', (tester) async {
      await tester.pumpHost(
        DemoSense().sense,
        const StylzTryOnButton(product: StylzProduct(productUrl: 'https://x.test/products/a')),
      );
      expect(find.byType(StylzButton), findsNothing);
      final off = DemoSense();
      off.server.config['features'] = <String, dynamic>{};
      await tester.pumpHost(off.sense, StylzTryOnButton(product: _product));
      expect(find.byType(StylzButton), findsNothing);
    });
  });

  group('whether it can be used', () {
    testWidgets('says when try-on is unavailable', (tester) async {
      final scripted = ScriptedSense((request) => json({'available': false}));
      await scripted.startSignedIn();
      await open(tester, scripted.sense, product: kurta);
      expect(find.text("Try-on isn't available right now."), findsOneWidget);
      expect(scripted.sentTo('/auth/try-on-images'), isEmpty);
    });

    testWidgets('says when the product has no picture', (tester) async {
      final demo = await signedIn();
      await open(
        tester,
        demo.sense,
        product: const StylzProduct(productUrl: 'https://x.test/products/a'),
      );
      expect(find.text("There's no picture of this product to try on."), findsOneWidget);
    });

    testWidgets('a failed check can be tried again', (tester) async {
      final demo = await signedIn(photos: 1);
      demo.server.failNext('/try-on-available');
      await open(tester, demo.sense);
      expect(find.text(_generate), findsNothing);
      await tester.tapText('Try again');
      expect(find.text(_generate), findsOneWidget);
    });
  });

  group('photos', () {
    testWidgets('the first one is added after some guidance', (tester) async {
      final demo = await signedIn();
      await open(tester, demo.sense);
      expect(isEnabled(tester, _generate), isFalse);
      await tester.tapText(_firstPhoto);
      expect(find.textContaining('with your whole body in view'), findsOneWidget);
      await tester.tapText('Take a photo');
      expect(find.bySemanticsLabel('Your photo 1 of 1'), findsOneWidget);
      expect(isEnabled(tester, _generate), isTrue);
    });

    testWidgets('the last used is chosen, and another can be', (tester) async {
      final demo = await signedIn(photos: 2);
      final photos = await demo.sense.api.tryOnPhotos();
      await open(tester, demo.sense);
      await tester.tap(find.bySemanticsLabel('Your photo 2 of 2'));
      await tester.pump();
      await tester.tapText(_generate);
      expect(sent(demo, '/auth/try-on').single.body['imageId'], photos.last.id);

      await tester.tapText('Use another photo');
      await tester.tapText(_generate);
      expect(sent(demo, '/auth/try-on').last.body['imageId'], photos.last.id);
    });

    testWidgets('one the server refuses says why, and the others stay', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      const why = 'Use a photo with only you in it.';
      demo.server.failNext('/auth/try-on-upload', status: 422, error: why);
      await tester.tapText('Add a photo');
      await tester.tapText('Choose a photo');
      expect(find.text(why), findsOneWidget);
      expect(find.bySemanticsLabel('Your photo 1 of 1'), findsOneWidget);
      await tester.tapText('Add a photo');
      await tester.tapText('Choose a photo');
      expect(find.text(why), findsNothing);
      expect(find.bySemanticsLabel('Your photo 1 of 2'), findsOneWidget);
    });

    testWidgets('one is shown as uploading, and leaving meanwhile is safe', (tester) async {
      final answer = Completer<http.Response>();
      final scripted = ScriptedSense(
        (request) => switch (request.path) {
          '/try-on-available' => json({'available': true}),
          '/auth/try-on-images' => json(sample('try-on-images')),
          '/auth/try-on-upload' => answer.future,
          _ => json({}),
        },
        photoPicker: StylzDemoPhotoPicker(),
      );
      await scripted.startSignedIn();
      await open(tester, scripted.sense, product: kurta);
      await tester.tapText('Add a photo');
      await tester.tapOnce('Take a photo');
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Uploading…'), findsOneWidget);
      expect(isEnabled(tester, _generate), isFalse);
      await leave(tester);
      answer.complete(json({'imageId': 'photo-3', 'imageUrl': 'https://x.test/me.jpg'}));
      await tester.pumpAndSettle();
      expect(partnerPage, findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing the guidance or backing out of the picker adds nothing', (tester) async {
      final demo = await signedIn(photoPicker: ScriptedPicker([null]));
      await open(tester, demo.sense);
      await tester.tapText(_firstPhoto);
      await tester.tapTooltip('Close');
      await tester.tapText(_firstPhoto);
      await tester.tapText('Take a photo');
      expect(find.text(_firstPhoto), findsOneWidget);
      expect(sent(demo, '/auth/try-on-upload'), isEmpty);
    });

    testWidgets('one is removed only after a confirmation', (tester) async {
      final demo = await signedIn(photos: 2);
      await open(tester, demo.sense);
      await tester.tapTooltip('Remove photo 1');
      await tester.tapText('Keep');
      expect(sent(demo, '/auth/try-on-delete-image'), isEmpty);

      demo.server.failNext('/auth/try-on-delete-image', error: 'Something broke.');
      await tester.tapTooltip('Remove photo 1');
      await tester.tapText('Delete');
      expect(find.text('Something broke.'), findsOneWidget);
      expect(find.bySemanticsLabel('Your photo 1 of 2'), findsOneWidget);

      for (var left = 2; left > 0; left--) {
        await tester.tapTooltip('Remove photo 1');
        await tester.tapText('Delete');
      }
      expect(find.text(_firstPhoto), findsOneWidget);
      expect(isEnabled(tester, _generate), isFalse);
      expect(await demo.sense.api.tryOnPhotos(), isEmpty);
    });

    testWidgets('that fail to load can be tried again', (tester) async {
      final demo = await signedIn(photos: 1);
      demo.server.failNext('/auth/try-on-images');
      await open(tester, demo.sense);
      expect(isEnabled(tester, _generate), isFalse);
      await tester.tapText('Try again');
      expect(isEnabled(tester, _generate), isTrue);
    });
  });

  group('making one', () {
    testWidgets('shows the result, which goes in the bag through the partner app', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapOnce(_generate);
      expect(find.text(_making), findsOneWidget);
      expect(find.text('This usually takes 20 to 60 seconds.'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text(_result), findsOneWidget);
      expect(find.bySemanticsLabel('Your try-on of ${_product.title}'), findsOneWidget);
      expect(demo.server.events, contains('try_on_success'));

      demo.calls.addSucceeds = false;
      await tester.tapText('Add to bag');
      expect(demo.server.events, isNot(contains('cart_add')));
      demo.calls.addSucceeds = true;
      await tester.tapText('Add to bag');
      expect(demo.calls.added, hasLength(2));
      expect(demo.server.events, contains('cart_add'));
    });

    testWidgets('has no bag button when the partner app cannot add to a bag', (tester) async {
      final sense = StylzSense.demo(
        host: StylzHost(openProduct: (_, __) {}, openLink: (_, __) {}),
        server: StylzDemoServer(delays: false),
      );
      await sense.start();
      await sense.session.requestOtp('9999900000');
      await sense.session.verifyOtp(StylzDemoServer.otp);
      await open(tester, sense);
      await tester.tapText(_firstPhoto);
      await tester.tapText('Take a photo');
      await tester.tapText(_generate);
      expect(find.text(_result), findsOneWidget);
      expect(find.text('Add to bag'), findsNothing);
    });

    testWidgets('zooms on a double tap and back on another', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapText(_generate);
      final picture = find.bySemanticsLabel(RegExp('^Your try-on of'));
      final before = tester.getRect(picture);
      Future<void> doubleTap() async {
        final centre = tester.getCenter(find.byType(InteractiveViewer));
        await tester.tapAt(centre);
        await tester.pump(const Duration(milliseconds: 60));
        await tester.tapAt(centre);
        await tester.pumpAndSettle();
      }

      await doubleTap();
      expect(tester.getRect(picture).width, greaterThan(before.width * 2));
      await doubleTap();
      expect(tester.getRect(picture), before);
    });

    testWidgets('an earlier result for the product is offered straight away', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapText(_generate);
      await tester.tapBack();
      await tester.tapText('Partner page');
      expect(find.text(_result), findsOneWidget);
      expect(sent(demo, '/auth/try-on'), hasLength(1));
      await tester.tapText('Use another photo');
      expect(find.text(_generate), findsOneWidget);
    });

    testWidgets('an earlier result that fails to load does not get in the way', (tester) async {
      final demo = await signedIn(photos: 1);
      demo.server.failNext('/auth/try-on-last');
      await open(tester, demo.sense);
      expect(find.text(_generate), findsOneWidget);
    });

    testWidgets('says so when it takes longer than usual', (tester) async {
      final handle = tester.ensureSemantics();
      var ready = false;
      final scripted = ScriptedSense(
        (request) => switch (request.path) {
          '/try-on-available' => json({'available': true}),
          '/auth/try-on-images' => json(sample('try-on-images')),
          '/auth/try-on' => json({'requestId': 'run-1', 'status': 'running'}),
          '/auth/try-on-status' => ready
              ? json({'status': 'completed', 'imageUrl': 'https://x.test/done.jpg'})
              : json({'status': 'running'}),
          _ => json({}),
        },
      );
      await scripted.startSignedIn();
      await open(tester, scripted.sense, product: kurta);
      await tester.tapOnce(_generate);
      await tester.pump(const Duration(seconds: 59));
      expect(find.text('This usually takes 20 to 60 seconds.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      const slow = 'This is taking longer than usual. Still working on it.';
      expectAnnounced(slow);
      final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
      expect(bar.value, lessThan(1));
      ready = true;
      await tester.pumpAndSettle();
      expect(find.text(_result), findsOneWidget);
      handle.dispose();
    });

    testWidgets('one that fails can be made again or with another photo', (tester) async {
      final demo = await signedIn(photos: 1);
      demo.server
        ..failNext('/auth/try-on', error: 'Something broke.')
        ..failNext('/auth/try-on', error: 'Something broke.');
      await open(tester, demo.sense);
      await tester.tapText(_generate);
      expect(find.text("Let's try that again."), findsOneWidget);
      expect(find.text('Something broke.'), findsOneWidget);
      expect(demo.server.events, contains('try_on_failure'));
      await tester.tapText('Choose another photo');
      await tester.tapText(_generate);
      await tester.tapText('Try again');
      expect(find.text(_result), findsOneWidget);
    });

    testWidgets('a photo that cannot be used goes back to the photos and says why', (tester) async {
      final demo = await signedIn(photos: 1);
      const why = 'Stand so your whole body is in view.';
      demo.server.failNext('/auth/try-on', status: 422, error: why);
      await open(tester, demo.sense);
      await tester.tapText(_generate);
      expect(find.text(why), findsOneWidget);
      expect(find.text('Add a photo'), findsOneWidget);
    });

    testWidgets('at the limit it says when to come back, and offers no retry', (tester) async {
      final demo = await signedIn(photos: 1);
      demo.server.failNext('/auth/try-on', status: 429, headers: {'retry-after': '7200'});
      await open(tester, demo.sense);
      await tester.tapText(_generate);
      expect(find.text("That's all the try-ons for now."), findsOneWidget);
      expect(find.text("That's a lot of tries. You can try again in 2 hours."), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.tapText('Close');
      expect(partnerPage, findsOneWidget);
    });

    testWidgets('an expired sign-in is renewed and the try-on goes on', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      demo.server.expireTokens(refreshToo: true);
      await tester.tapText(_generate);
      await tester.tapText('Sign in');
      await tester.enterText(find.byType(TextField), '9999900000');
      await tester.pump();
      await tester.tapText('Send verification code');
      await tester.enterText(find.byType(TextField), '1234');
      await tester.pumpAndSettle();
      expect(find.text(_result), findsOneWidget);
      expect(demo.server.events, isNot(contains('try_on_failure')));
    });
  });

  group('leaving while one is made', () {
    testWidgets('and coming back shows the same one', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapOnce(_generate);
      await leave(tester);
      expect(partnerPage, findsOneWidget);
      await tester.tapOnce('Partner page');
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(_making), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text(_result), findsOneWidget);
      expect(sent(demo, '/auth/try-on'), hasLength(1));
    });

    testWidgets('saves it with the earlier try-ons', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapOnce(_generate);
      await leave(tester);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect((await demo.sense.api.tryOnHistory()).items, hasLength(1));
      expect(demo.server.events, isNot(contains('try_on_success')));
    });

    testWidgets('and signing out stops asking about it', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      await tester.tapOnce(_generate);
      await leave(tester);
      await demo.sense.session.signOut();
      await tester.pump(const Duration(seconds: 10));
      expect(sent(demo, '/auth/try-on-status').length, lessThan(2));
      expect(demo.calls.errors, isEmpty);
    });

    testWidgets('is safe when it then fails', (tester) async {
      final demo = await signedIn(photos: 1);
      await open(tester, demo.sense);
      demo.server.failNext('/auth/try-on-status', status: 500);
      await tester.tapOnce(_generate);
      await leave(tester);
      await tester.pump(const Duration(seconds: 10));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a result that no longer loads says so', (tester) async {
    final scripted = ScriptedSense(
      (request) => switch (request.path) {
        '/try-on-available' => json({'available': true}),
        '/auth/try-on-last' => json({'imageUrl': 'https://x.test/old.jpg'}),
        _ => http.Response('', 404),
      },
    );
    await scripted.startSignedIn();
    await open(tester, scripted.sense, product: kurta);
    expect(find.text("This picture can't be shown any more."), findsOneWidget);
    expect(find.text('Use another photo'), findsOneWidget);
  });

  for (final (size, textScale) in layouts) {
    testWidgets('fits $size at ${textScale}x text', (tester) async {
      final handle = tester.ensureSemantics();
      tester.useSize(size);
      final demo = await signedIn();
      await open(tester, demo.sense, textScale: textScale);
      await tester.expectAccessible();
      await tester.tapText(_firstPhoto);
      await tester.expectAccessible();
      await tester.tapText('Take a photo');
      await tester.expectAccessible();
      demo.server.failNext('/auth/try-on');
      await tester.tapText(_generate);
      await tester.expectAccessible();
      await tester.tapOnce('Try again');
      await tester.expectAccessible();
      await tester.pumpAndSettle();
      expect(find.text(_result), findsOneWidget);
      await tester.expectAccessible();
      handle.dispose();
    });
  }
}
