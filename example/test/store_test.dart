import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/stylz_sense.dart';
import 'package:stylz_sense_example/app.dart';
import 'package:stylz_sense_example/styling.dart';

void main() {
  late StylzDemoServer server;

  setUp(() => server = createDemoServer(delays: false));

  Future<void> openStore(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ExampleApp(demoServer: server));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    if (find.text(text).evaluate().isEmpty) {
      await tester.scrollUntilVisible(find.text(text), 200,
          scrollable: find.byType(Scrollable).first);
    }
    await tester.ensureVisible(find.text(text).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(text).last);
    await tester.pumpAndSettle();
  }

  List<Map<String, dynamic>> sent(String path) => [
        for (final request in server.requests)
          if (request.path == path) request.body,
      ];

  StylzSense senseIn(WidgetTester tester) =>
      StylzSenseScope.read(tester.element(find.byType(Scaffold).last))!;

  testWidgets('a shopper browses, buys, and the SDK hears about each step', (tester) async {
    await openStore(tester);
    await tap(tester, 'Shop');
    await tap(tester, 'Dresses');
    expect(find.text('Rust Block Print Kurta'), findsNothing);
    await tap(tester, 'Teal Tiered Dress');
    await tap(tester, 'M');
    await tap(tester, 'Add to bag');
    expect(find.text('Added to your bag'), findsOneWidget);
    await tester.tap(find.byTooltip('Bag'));
    await tester.pumpAndSettle();
    expect(find.text('M'), findsOneWidget);
    await tester.tap(find.byTooltip('One more'));
    await tester.pumpAndSettle();
    await tap(tester, 'Check out · ₹6,998');
    await tap(tester, 'Place order · ₹6,998');
    expect(find.text('Thank you'), findsOneWidget);

    final views = [
      for (final event in sent('/r'))
        if (event['eventName'] == 'page_view') (event['pagePath'], event['productPath']),
    ];
    expect(views, [
      ('/app/home', null),
      ('/app/collection', null),
      ('/app/product', '/products/teal-tiered-dress'),
      ('/app/bag', null),
    ]);
    final added = sent('/r').where((event) => event['eventName'] == 'cart_add');
    expect(added.single['productPath'], '/products/teal-tiered-dress');
    final orderNumber = sent('/orders').single['orderNumber'] as String;
    expect(find.textContaining(orderNumber), findsOneWidget);

    await tap(tester, 'Keep shopping');
    await tap(tester, 'Bag');
    expect(find.text('Your bag is empty.'), findsOneWidget);
  });

  testWidgets('adding without a size asks for one, and closing the sheet adds nothing',
      (tester) async {
    await openStore(tester);
    await tap(tester, 'Olive Wrap Top');
    await tap(tester, 'Add to bag');
    expect(find.text('Choose your size'), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(server.events, isNot(contains('cart_add')));
    await tap(tester, 'Add to bag');
    await tester.tap(find.widgetWithText(ListTile, 'L'));
    await tester.pumpAndSettle();
    expect(server.events, contains('cart_add'));
  });

  testWidgets('checkout needs an address', (tester) async {
    await openStore(tester);
    await tap(tester, 'Olive Wrap Top');
    await tap(tester, 'S');
    await tap(tester, 'Add to bag');
    await tester.tap(find.byTooltip('Bag'));
    await tester.pumpAndSettle();
    await tap(tester, 'Check out · ₹1,799');
    await tester.enterText(find.widgetWithText(TextFormField, 'Address'), '');
    await tap(tester, 'Place order · ₹1,799');
    expect(find.text('Enter your address'), findsOneWidget);
    expect(sent('/orders'), isEmpty);
  });

  testWidgets('removing the last item empties the bag', (tester) async {
    await openStore(tester);
    await tap(tester, 'Olive Wrap Top');
    await tap(tester, 'S');
    await tap(tester, 'Add to bag');
    await tester.tap(find.byTooltip('Bag'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Your bag is empty.'), findsOneWidget);
  });

  testWidgets('the SDK opens the store\'s pages and adds to its bag', (tester) async {
    await openStore(tester);
    final host = senseIn(tester).host;
    final context = tester.element(find.byType(StoreTabs));
    final jacket =
        StylzDemoServer.products.firstWhere((product) => product.title == 'Clay Quilted Jacket');

    final added = host.addToBag!(context, jacket);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'XL'));
    await tester.pumpAndSettle();
    expect(await added, isTrue);

    final cancelled = host.addToBag!(context, jacket);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(await cancelled, isFalse);

    host.openProduct(context, jacket);
    await tester.pumpAndSettle();
    expect(find.text('Clay Quilted Jacket'), findsOneWidget);
    expect(find.bySemanticsLabel('1'), findsWidgets);

    host.openSupport!(context);
    await tester.pumpAndSettle();
    expect(find.text('Returns'), findsOneWidget);
  });

  testWidgets('a product the store does not list still opens', (tester) async {
    await openStore(tester);
    senseIn(tester).host.openProduct(
          tester.element(find.byType(StoreTabs)),
          const StylzProduct(productUrl: 'https://store.test/products/new', title: 'New Coat'),
        );
    await tester.pumpAndSettle();
    expect(find.text('New Coat'), findsOneWidget);
  });

  Future<void> tapOutfitScore(WidgetTester tester) async {
    await tester.tap(find.text('Outfit score'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finishStyleProfile(WidgetTester tester) async {
    final sense = senseIn(tester);
    await sense.session.saveGender(StylzGender.female);
    await sense.session.saveBodyShape(StylzGender.female, 'OVAL');
    final photo = await sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.faceScan);
    await sense.session.saveFacePhoto(photo!);
  }

  testWidgets('an outfit score opens the store\'s login, then the score', (tester) async {
    await openStore(tester);
    await tap(tester, 'Olive Wrap Top');
    await tapOutfitScore(tester);
    expect(find.text('Sign in to Jamun Lane'), findsOneWidget);
    await tap(tester, 'Continue as Asha Menon');
    expect(senseIn(tester).session.isSignedIn, isTrue);
    await finishStyleProfile(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Your unique outfit score'), findsOneWidget);
    expect(sent('/auth/request-otp'), isEmpty);
  });

  testWidgets('going back from the store\'s login leaves the shopper on the product',
      (tester) async {
    await openStore(tester);
    await tap(tester, 'Olive Wrap Top');
    await tapOutfitScore(tester);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Outfit score'), findsOneWidget);
    expect(senseIn(tester).session.isSignedIn, isFalse);
    expect(sent('/auth/partner-login'), isEmpty);
  });

  testWidgets('a shopper signed in to the store is not asked again, until they sign out',
      (tester) async {
    await openStore(tester);
    await tap(tester, 'Account');
    await tap(tester, 'Sign in');
    await tap(tester, 'Continue as Asha Menon');
    expect(find.text('Asha Menon'), findsOneWidget);
    final session = senseIn(tester).session;
    expect(session.isSignedIn, isFalse);
    await tap(tester, 'Style profile');
    expect(session.isSignedIn, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, 'Sign out');
    expect(session.isSignedIn, isFalse);
    await tap(tester, 'Style profile');
    expect(find.text('Sign in to Jamun Lane'), findsOneWidget);
  });

  testWidgets('SDK settings can show the phone sign-in shoppers fall back to', (tester) async {
    await openStore(tester);
    await tap(tester, 'Account');
    await tap(tester, 'SDK settings');
    await tap(tester, 'Sign-in tokens work');
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Style profile');
    await tap(tester, 'Continue as Asha Menon');
    expect(find.text('Send verification code'), findsOneWidget);
  });

  testWidgets('the store works with the SDK switched off', (tester) async {
    await openStore(tester);
    await tap(tester, 'Account');
    expect(find.text('Just for you'), findsOneWidget);
    await tap(tester, 'SDK settings');
    expect(find.textContaining('Demo'), findsOneWidget);
    await tap(tester, 'Use the SDK');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Just for you'), findsNothing);
    server.requests.clear();
    await tap(tester, 'Shop');
    await tap(tester, 'Olive Wrap Top');
    await tap(tester, 'M');
    await tap(tester, 'Add to bag');
    expect(find.text('Added to your bag'), findsOneWidget);
    expect(server.requests, isEmpty);
  });
}
