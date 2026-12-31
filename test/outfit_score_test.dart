import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/screens/sign_in_screen.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

final _product = StylzDemoServer.products.first;

void main() {
  group('the score button', () {
    testWidgets('opens the score, keeps it and leads on to the bag', (tester) async {
      final demo = await DemoSense.ready();
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');

      final asked = demo.sentTo('/auth/score-outfit').single.body;
      expect(asked['productUrl'], _product.productUrl);
      final overall = demo.sense.scores.knownScore(_product)!;
      expect(find.text('$overall%'), findsOneWidget);
      expect(find.text('Fit'), findsOneWidget);
      expect(find.text('The cut balances your shoulders and hips.'), findsOneWidget);
      expect(find.text('Color'), findsOneWidget);
      expect(find.text('Define the waist with a slim belt.'), findsOneWidget);
      expect(find.text('Outfit score $overall%'), findsOneWidget);
      expect(demo.server.events, ['score_badge_click', 'score_success']);
      expect(demo.eventData(StylzEvent.scoreBadgeClick), containsPair('surface', 'product'));

      await tester.tapText('Choose size & shop');
      expect(find.text('Your unique outfit score'), findsNothing);
      expect(demo.calls.added, [_product.productUrl]);
      expect(demo.server.events.last, 'cart_add');

      await tester.tapText('Outfit score');
      expect(demo.sentTo('/auth/score-outfit'), hasLength(1));
    });

    testWidgets('records no bag add when the partner app did not add it', (tester) async {
      final demo = await DemoSense.ready();
      demo.calls.addSucceeds = false;
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      await tester.tapText('Choose size & shop');
      expect(demo.calls.added, hasLength(1));
      expect(demo.server.events, isNot(contains('cart_add')));
    });

    testWidgets('a partner app that fails to add it is reported, not shown', (tester) async {
      final demo = await DemoSense.ready();
      final errors = <Object>[];
      final sense = StylzSense.demo(
        host: StylzHost(
          openProduct: (_, __) {},
          openLink: (_, __) {},
          addToBag: (_, __) => throw StateError('bag'),
          onError: (error, _) => errors.add(error),
        ),
        server: demo.server,
      );
      await sense.start();
      await sense.session.requestOtp('9999900000');
      await sense.session.verifyOtp(StylzDemoServer.otp);
      await tester.pumpHost(sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      await tester.tapText('Choose size & shop');
      expect(errors.single, isStateError);
      expect(demo.server.events, isNot(contains('cart_add')));
      expect(tester.takeException(), isNull);
    });

    testWidgets('offers no way to the bag when the partner app has none', (tester) async {
      final server = StylzDemoServer(delays: false);
      final sense = StylzSense.demo(
        host: StylzHost(openProduct: (_, __) {}, openLink: (_, __) {}),
        server: server,
      );
      await sense.start();
      await sense.session.requestOtp('9999900000');
      await sense.session.verifyOtp(StylzDemoServer.otp);
      await sense.session.saveGender(StylzGender.female);
      await sense.session.saveBodyShape(StylzGender.female, 'OVAL');
      final photo = await sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.faceScan);
      await sense.session.saveFacePhoto(photo!);
      await tester.pumpHost(sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      expect(find.text('Fit'), findsOneWidget);
      expect(find.text('Choose size & shop'), findsNothing);
    });

    testWidgets('asks for sign-in first, and stops when the shopper backs out', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      expect(demo.eventData(StylzEvent.loginOpen), containsPair('source', 'score_badge'));
      await tester.goBack();
      expect(find.text('Your unique outfit score'), findsNothing);
      expect(demo.sentTo('/auth/score-outfit'), isEmpty);
    });

    testWidgets('goes on to the score once the shopper has signed in', (tester) async {
      final returning = DemoSense();
      await returning.signIn();
      await returning.completeProfile();
      await returning.sense.session.signOut();
      await tester.pumpHost(returning.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      await returning.signIn();
      await tester.goBack();
      expect(find.text('Your unique outfit score'), findsOneWidget);
      expect(find.text('Fit'), findsOneWidget);
    });

    testWidgets('a failure can be tried again', (tester) async {
      final demo = await DemoSense.ready();
      demo.server.failNext('/auth/score-outfit', error: 'The stylist is busy.');
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      expect(find.text('The stylist is busy.'), findsOneWidget);
      expect(demo.server.events.last, 'score_failure');
      await tester.tapText('Try again');
      expect(find.text('Fit'), findsOneWidget);
    });

    testWidgets('too many tries has the shopper wait as long as the server says', (tester) async {
      final demo = await DemoSense.ready();
      demo.server.failNext(
        '/auth/score-outfit',
        status: 429,
        error: "That's a lot of tries.",
        headers: {'retry-after': '3'},
      );
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      await tester.tapText('Outfit score');
      await tester.tapText('Try again in');
      expect(demo.sentTo('/auth/score-outfit'), hasLength(1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Fit'), findsOneWidget);
    });

    testWidgets('a sign-in that expires offers to sign in again', (tester) async {
      final demo = await DemoSense.ready();
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: _product));
      demo.server.expireTokens(refreshToo: true);
      await tester.tapText('Outfit score');
      await tester.tapText('Sign in');
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      await demo.signIn();
      await tester.goBack();
      expect(find.text('Fit'), findsOneWidget);
      expect(demo.server.events, isNot(contains('score_failure')));
    });

    testWidgets('a piece without a score says so', (tester) async {
      final scripted = ScriptedSense((request) => json(switch (request.path) {
            '/onboarding/status' => {'step': 'complete'},
            _ => {'overallScore': null, 'components': <Object>[]},
          }));
      await scripted.startSignedIn();
      await tester.pumpHost(scripted.sense, const StylzOutfitScoreButton(product: kurta));
      await tester.tapText('Outfit score');
      expect(find.text("We couldn't score this piece just yet."), findsOneWidget);
      expect(find.text('Outfit score'), findsOneWidget);
    });

    testWidgets('closing the sheet while it loads is safe, and the score is kept', (tester) async {
      final scripted = ScriptedSense((request) async {
        if (request.path == '/onboarding/status') return json({'step': 'complete'});
        if (request.path == '/auth/score-outfit') {
          await Future<void>.delayed(const Duration(seconds: 3));
        }
        return json(sample('score-outfit'));
      });
      await scripted.startSignedIn();
      await tester.pumpHost(scripted.sense, const StylzOutfitScoreButton(product: kurta));
      await tester.tap(find.text('Outfit score'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Your unique outfit score'), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Your unique outfit score'), findsNothing);
      expect(find.text('Outfit score'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.textContaining(RegExp(r'Outfit score \d+%')), findsOneWidget);
    });

    testWidgets('is not offered without a picture', (tester) async {
      final demo = await DemoSense.ready();
      await tester.pumpHost(
        demo.sense,
        const StylzOutfitScoreButton(product: StylzProduct(productUrl: 'https://x.test/p/a')),
      );
      expect(find.text('Outfit score'), findsNothing);
    });

    testWidgets('fits a small phone with large text', (tester) async {
      tester.useScreen(const Size(320, 568));
      final demo = await DemoSense.ready();
      await tester.pumpHost(
        demo.sense,
        StylzOutfitScoreButton(product: _product),
        textScale: 2,
      );
      await tester.tapText('Outfit score');
      expect(tester.takeException(), isNull);
      await tester.tapText('Choose size & shop');
      expect(demo.calls.added, hasLength(1));
    });
  });

  group('the badge on the partner app’s cards', () {
    Widget list(HostCalls calls) => ListView.builder(
          itemCount: 200,
          itemBuilder: (context, index) {
            final product = StylzProduct(
              productUrl: 'https://demo-store.example/products/item-$index',
              imageUrl: 'https://demo-store.example/item-$index.jpg',
            );
            return InkWell(
              onTap: () => calls.opened.add(product.productUrl),
              child: SizedBox(
                height: 200,
                child: Stack(
                  children: [
                    Positioned(top: 0, right: 0, child: StylzOutfitScoreBadge(product: product)),
                  ],
                ),
              ),
            );
          },
        );

    testWidgets('asks the server for nothing while scrolling', (tester) async {
      final demo = await DemoSense.ready();
      await tester.pumpHost(demo.sense, list(demo.calls));
      demo.server.requests.clear();
      await tester.fling(find.byType(ListView), const Offset(0, -6000), 5000);
      await tester.pumpAndSettle();
      expect(find.byType(StylzOutfitScoreBadge), findsWidgets);
      expect(demo.server.requests, isEmpty);
    });

    testWidgets('opens the score and not the card under it', (tester) async {
      final handle = tester.ensureSemantics();
      final demo = await DemoSense.ready();
      await tester.pumpHost(demo.sense, list(demo.calls));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.bySemanticsLabel('See your outfit score').first);
      await tester.pumpAndSettle();
      expect(find.text('Fit'), findsOneWidget);
      expect(demo.calls.opened, isEmpty);
      expect(demo.eventData(StylzEvent.scoreBadgeClick), containsPair('surface', 'catalog'));

      await tester.tapText('Choose size & shop');
      expect(demo.calls.opened, ['https://demo-store.example/products/item-0']);
      expect(demo.calls.added, isEmpty);
      expect(find.bySemanticsLabel('78 percent style match'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a double tap opens one score', (tester) async {
      final scripted = ScriptedSense((request) async {
        if (request.path != '/r') {
          await Future<void>.delayed(const Duration(milliseconds: 300));
        }
        return json(
            request.path == '/onboarding/status' ? {'step': 'complete'} : sample('score-outfit'));
      });
      await scripted.startSignedIn();
      await tester.pumpHost(scripted.sense, const StylzOutfitScoreBadge(product: kurta));
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      await tester.pumpAndSettle();
      expect(find.text('Your unique outfit score'), findsOneWidget);
      expect(scripted.sentTo('/onboarding/status'), hasLength(1));
    });

    testWidgets('forgets the score when the shopper signs out', (tester) async {
      final demo = await DemoSense.ready();
      await demo.sense.scores.load(_product);
      await tester.pumpHost(demo.sense, StylzOutfitScoreBadge(product: _product));
      expect(find.textContaining('%'), findsOneWidget);
      await demo.sense.session.signOut();
      await tester.pumpAndSettle();
      expect(find.textContaining('%'), findsNothing);
    });
  });
}
