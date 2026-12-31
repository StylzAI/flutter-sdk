import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/screens/just_for_you_screen.dart';
import 'package:stylz_sense/src/screens/search_screen.dart';
import 'package:stylz_sense/src/screens/sign_in_screen.dart';
import 'package:stylz_sense/src/screens/style_profile_screen.dart';
import 'package:stylz_sense/src/widgets/product_card.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

Widget _host() => Builder(
      builder: (context) => TextButton(
        onPressed: () => StylzSenseScope.read(context)!.openJustForYou(context),
        child: const Text('Open'),
      ),
    );

Future<void> _open(WidgetTester tester, StylzSense sense, {double textScale = 1}) async {
  await tester.pumpHost(sense, _host(), textScale: textScale);
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('picks have tabs by category and open in the partner app', (tester) async {
    final demo = await DemoSense.ready();
    await _open(tester, demo.sense);
    expect(find.text('Picked around you.'), findsOneWidget);
    expect(demo.server.events, ['just_for_you_view', 'just_for_you_results']);
    final all = find.textContaining('All (');
    expect(all, findsOneWidget);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tapText('Kurtas (2)');
    expect(find.text('Picked around you.').hitTestable(), findsNothing, reason: 'tabs stay on top');
    expect(find.byType(StylzProductCard), findsNWidgets(2));
    await tester.tap(find.byType(StylzProductCard).last);
    await tester.pumpAndSettle();
    expect(demo.calls.opened, hasLength(1));
    expect(demo.eventData(StylzEvent.recommendationClick), containsPair('position', 2));
  });

  testWidgets('hundreds of picks are built only as they are scrolled to', (tester) async {
    final items = [
      for (var i = 0; i < 600; i++)
        {
          'title': 'Item $i',
          'productUrl': 'https://example-store.test/products/item-$i',
          'imageUrl': 'https://example-store.test/item-$i.jpg',
        },
    ];
    final scripted = ScriptedSense((request) => json(request.path == '/onboarding/status'
        ? {'step': 'complete'}
        : {
            'items': items,
            'categories': [
              {'type': 'Tops', 'items': items.sublist(0, 300)},
              {'items': items.sublist(300)},
            ],
          }));
    await scripted.startSignedIn();
    await _open(tester, scripted.sense);
    expect(find.text('All (600)'), findsOneWidget);
    expect(find.byType(StylzProductCard).evaluate().length, lessThan(20));
    await tester.tapText('Other (300)');
    expect(find.text('Item 300'), findsOneWidget);
  });

  testWidgets('a signed-out shopper is invited, then sees their picks', (tester) async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    await demo.sense.session.signOut();
    demo.server.requests.clear();
    await _open(tester, demo.sense);
    expect(find.text('Your style deserves its own edit.'), findsOneWidget);
    expect(find.text('1 Mobile'), findsOneWidget);
    expect(demo.sentTo('/auth/for-you'), isEmpty);

    await tester.tapText('Make these picks personal');
    expect(find.byType(StylzSignInScreen), findsOneWidget);
    expect(demo.eventData(StylzEvent.loginOpen), containsPair('source', 'just_for_you'));
    await demo.signIn();
    await tester.goBack();
    expect(find.text('Picked around you.'), findsOneWidget);
    expect(demo.sentTo('/auth/for-you'), hasLength(1));
  });

  testWidgets("doesn't ask for a mobile when the partner app has its own login", (tester) async {
    final demo = DemoSense(signIn: (_) async => null);
    await _open(tester, demo.sense);
    expect(find.text('1 Sign in'), findsOneWidget);
    expect(find.textContaining('mobile'), findsNothing);
  });

  testWidgets('goes from sign-in to the style profile to the picks', (tester) async {
    final demo = DemoSense();
    await _open(tester, demo.sense);
    await tester.tapText('Make these picks personal');
    await demo.signIn();
    await tester.goBack();
    expect(find.byType(StylzStyleProfileScreen), findsOneWidget);
    await tester.goBack();
    expect(find.text('✓ Mobile'), findsOneWidget);
    expect(demo.sentTo('/auth/for-you'), isEmpty);

    await tester.tapText('Make these picks personal');
    expect(find.byType(StylzStyleProfileScreen), findsOneWidget);
    await demo.completeProfile();
    await tester.goBack();
    expect(find.text('Picked around you.'), findsOneWidget);
    expect(demo.sentTo('/auth/for-you'), hasLength(1));
  });

  testWidgets('the shopper can go on to search instead', (tester) async {
    final demo = DemoSense();
    await _open(tester, demo.sense);
    await tester.tapText('Keep exploring without a profile');
    expect(find.byType(StylzSearchScreen), findsOneWidget);
  });

  testWidgets('without search there is no way to it', (tester) async {
    final demo = DemoSense();
    (demo.server.config['features'] as Map)['search'] = false;
    await _open(tester, demo.sense);
    expect(find.text('Keep exploring without a profile'), findsNothing);
  });

  testWidgets('a failure can be tried again', (tester) async {
    final demo = await DemoSense.ready();
    demo.server.failNext('/auth/for-you', error: 'Our fault.');
    await _open(tester, demo.sense);
    expect(find.text('Our fault.'), findsOneWidget);
    await tester.tapText('Try again');
    expect(find.text('Picked around you.'), findsOneWidget);
  });

  testWidgets('no picks', (tester) async {
    final scripted = ScriptedSense(
      (request) => json(request.path == '/onboarding/status' ? {'step': 'complete'} : {}),
    );
    await scripted.startSignedIn();
    await _open(tester, scripted.sense);
    expect(find.text('No picks yet'), findsOneWidget);
  });

  testWidgets('an expired sign-in brings back the invitation', (tester) async {
    final demo = await DemoSense.ready();
    demo.server.expireTokens(refreshToo: true);
    await _open(tester, demo.sense);
    expect(find.text('Your style deserves its own edit.'), findsOneWidget);
  });

  testWidgets('leaving while it loads is safe', (tester) async {
    final scripted = ScriptedSense((request) async {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      return json(request.path == '/onboarding/status' ? {'step': 'complete'} : sample('for-you'));
    });
    await scripted.startSignedIn();
    await tester.pumpHost(scripted.sense, _host());
    await tester.tap(find.text('Open'));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.goBack();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(StylzJustForYouScreen), findsNothing);
    expect(
      scripted.sentTo('/r').map((event) => event['eventName']),
      isNot(contains('just_for_you_results')),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits every screen, and is labelled for screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    for (final (size, scale) in const [
      (Size(320, 568), 2.0),
      (Size(844, 390), 1.0),
      (Size(1024, 1366), 1.0),
    ]) {
      tester.useScreen(size);
      await _open(tester, DemoSense().sense, textScale: scale);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.goBack();
      await _open(tester, (await DemoSense.ready()).sense, textScale: scale);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await tester.goBack();
    }
    handle.dispose();
  });
}
