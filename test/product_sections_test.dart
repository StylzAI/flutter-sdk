import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/screens/style_profile_screen.dart';
import 'package:stylz_sense/src/widgets/product_card.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

final _products = StylzDemoServer.products;

Widget _page(StylzProduct product) => ListView(
      children: [
        StylzCompleteTheLook(product: product),
        StylzSimilarItems(product: product),
      ],
    );

void main() {
  testWidgets('nothing loads until the shopper asks', (tester) async {
    final demo = DemoSense();
    await tester.pumpHost(demo.sense, _page(_products.first));
    expect(find.text('See what to pair this with'), findsOneWidget);
    expect(find.text('See what your stylist picked for you'), findsOneWidget);
    expect(demo.server.requests.map((request) => request.path), ['/config']);
  });

  group('complete the look', () {
    testWidgets('shows a tab for each look, signed out', (tester) async {
      tester.useScreen(const Size(390, 2000));
      final demo = DemoSense();
      await tester.pumpHost(demo.sense, StylzCompleteTheLook(product: _products.first));
      await tester.tapText('See what to pair this with');

      final asked = demo.sentTo('/auth/complete-look').single.body;
      expect(asked['productUrl'], _products.first.productUrl);
      expect(asked['maxCombinations'], 4);
      expect(find.text('Complete the look'), findsOneWidget);
      expect(find.text('Personalised using your profile.'), findsNothing);
      expect(find.text('Look 1'), findsOneWidget);
      expect(find.text('Soft, earthy pieces that let the first one lead.'), findsOneWidget);
      expect(find.text('₹2,499'), findsOneWidget, reason: 'the viewed product keeps its price');
      expect(demo.server.events, ['complete_look_click', 'complete_look_success']);

      await tester.tap(find.text('Look 2'));
      await tester.pumpAndSettle();
      expect(find.text('A little shine and a sharper line for the evening.'), findsOneWidget);
      expect(demo.sentTo('/auth/complete-look'), hasLength(1));

      await tester.tap(find.byType(StylzProductCard).at(1));
      await tester.pumpAndSettle();
      expect(demo.calls.opened, hasLength(1));
      final click = demo.eventData(StylzEvent.recommendationClick);
      expect(click, containsPair('position', 2));
      expect(click, containsPair('sourceFeature', 'complete_look_success'));
      final looks = demo.eventData(StylzEvent.completeLookSuccess)['looks'] as List;
      expect(click['lookId'], (looks[1] as Map)['lookId']);
    });

    testWidgets('says when there is nothing to pair it with', (tester) async {
      final scripted = ScriptedSense((_) => json({'grouped': true, 'categories': <Object>[]}));
      await tester.pumpHost(scripted.sense, const StylzCompleteTheLook(product: kurta));
      await tester.tapText('See what to pair this with');
      expect(find.text('No looks for this piece yet.'), findsOneWidget);
    });

    testWidgets('a failure can be tried again', (tester) async {
      final demo = DemoSense();
      demo.server.failNext('/auth/complete-look', error: 'Our fault.');
      await tester.pumpHost(
        demo.sense,
        SingleChildScrollView(child: StylzCompleteTheLook(product: _products.first)),
      );
      await tester.tapText('See what to pair this with');
      expect(find.text('Our fault.'), findsOneWidget);
      expect(demo.server.events.last, 'complete_look_failure');
      await tester.tapText('Try again');
      expect(find.text('Look 1'), findsOneWidget);
    });

    testWidgets('starts again for another product, but not for another size', (tester) async {
      final demo = DemoSense();
      Future<void> show(StylzProduct product) => tester.pumpHost(
            demo.sense,
            SingleChildScrollView(child: StylzCompleteTheLook(product: product)),
          );
      final first = _products.first;
      await show(first);
      await tester.tapText('See what to pair this with');
      await show(StylzProduct(
        productUrl: '${first.productUrl}?variant=2',
        imageUrl: first.imageUrl,
        price: 2599,
        currency: 'INR',
      ));
      expect(find.text('Look 1'), findsOneWidget);
      expect(find.text('₹2,599'), findsOneWidget);

      await show(_products[1]);
      expect(find.text('Look 1'), findsNothing);
      await tester.tapText('See what to pair this with');
      expect(
        demo.sentTo('/auth/complete-look').last.body['productUrl'],
        _products[1].productUrl,
      );
    });
  });

  group('similar items', () {
    testWidgets('show personal scores to a shopper with a style profile', (tester) async {
      final demo = await DemoSense.ready();
      await tester.pumpHost(
        demo.sense,
        SingleChildScrollView(child: StylzSimilarItems(product: _products.first)),
      );
      await tester.tapText('See what your stylist picked');
      expect(demo.sentTo('/auth/similar').single.body['maxItems'], 4);
      expect(find.text('Similar items'), findsOneWidget);
      expect(find.text('Personalised using your profile.'), findsOneWidget);
      expect(find.byType(StylzProductCard), findsNWidgets(4));
      expect(find.textContaining('%'), findsNWidgets(4));
      expect(demo.server.events, ['similar_click', 'similar_success']);

      await tester.tap(find.textContaining('%').first);
      await tester.pumpAndSettle();
      expect(find.text('Your unique outfit score'), findsOneWidget);
      expect(
        demo.eventData(StylzEvent.scoreBadgeClick),
        containsPair('surface', 'recommendation_card'),
      );
      expect(demo.calls.opened, isEmpty);
      await tester.tapText('Choose size & shop');
      expect(demo.calls.opened, hasLength(1));
    });

    testWidgets('ask a signed-in shopper to finish their style profile first', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      await tester.pumpHost(demo.sense, StylzSimilarItems(product: _products.first));
      await tester.tapText('See what your stylist picked');
      expect(find.byType(StylzStyleProfileScreen), findsOneWidget);
      await tester.goBack();
      expect(demo.sentTo('/auth/similar'), isEmpty);
      expect(find.text('See what your stylist picked for you'), findsOneWidget);
    });

    testWidgets('still load when the sign-in has expired', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      demo.server.expireTokens(refreshToo: true);
      await tester.pumpHost(
        demo.sense,
        SingleChildScrollView(child: StylzSimilarItems(product: _products.first)),
      );
      await tester.tapText('See what your stylist picked');
      expect(find.text('Similar items'), findsOneWidget);
    });

    testWidgets('say when there is nothing similar, and when it failed', (tester) async {
      final demo = DemoSense();
      demo.server.failNext('/auth/similar', error: 'Our fault.');
      await tester.pumpHost(demo.sense, StylzSimilarItems(product: _products.first));
      await tester.tapText('See what your stylist picked');
      expect(find.text('Our fault.'), findsOneWidget);
      expect(demo.server.events.last, 'similar_failure');

      final scripted = ScriptedSense((_) => json({'items': <Object>[]}));
      await tester.pumpHost(scripted.sense, const StylzSimilarItems(product: kurta));
      await tester.tapText('See what your stylist picked');
      expect(find.text('Nothing similar yet.'), findsOneWidget);
    });

    testWidgets('are kept when the shopper scrolls away and back', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        ListView(
          children: [
            StylzSimilarItems(product: _products.first),
            for (var i = 0; i < 40; i++) const SizedBox(height: 200),
          ],
        ),
      );
      await tester.tapText('See what your stylist picked');
      await tester.drag(find.byType(ListView), const Offset(0, -6000));
      await tester.pumpAndSettle();
      expect(find.text('Similar items'), findsNothing);
      await tester.drag(find.byType(ListView), const Offset(0, 6000));
      await tester.pumpAndSettle();
      expect(find.text('Similar items'), findsOneWidget);
      expect(demo.sentTo('/auth/similar'), hasLength(1));
    });

    testWidgets('count for nothing when the shopper has already left', (tester) async {
      final scripted = ScriptedSense((request) async {
        if (request.path == '/auth/similar') {
          await Future<void>.delayed(const Duration(seconds: 1));
        }
        return json(sample('similar'));
      });
      await tester.pumpHost(scripted.sense, const StylzSimilarItems(product: kurta));
      await tester.tap(find.text('See what your stylist picked for you'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Your stylist is picking your matches'), findsOneWidget);
      await tester.pumpHost(scripted.sense, const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      expect(tester.takeException(), isNull);
      expect(scripted.sentTo('/r').map((event) => event['eventName']), ['similar_click']);
    });
  });

  testWidgets('both fit small phones with large text, and tablets', (tester) async {
    for (final (size, scale) in const [(Size(320, 568), 2.0), (Size(1024, 1366), 1.0)]) {
      tester.useScreen(size);
      final demo = await DemoSense.ready();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpHost(demo.sense, _page(_products.first), textScale: scale);
      await tester.tapText('See what to pair this with');
      await tester.scrollUntilVisible(
        find.textContaining('See what your stylist picked'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tapText('See what your stylist picked');
      expect(tester.takeException(), isNull);
    }
  });
}
