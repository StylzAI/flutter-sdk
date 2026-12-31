import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/json.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _history = '/auth/try-on-history';
const _tryAgain = "Couldn't load.\nTap to try again.";

void main() {
  Future<void> open(WidgetTester tester, StylzSense sense, {double textScale = 1}) =>
      tester.openFrom(sense, (context) => sense.openMyTryOns(context), textScale: textScale);

  Future<DemoSense> withTryOns(WidgetTester tester, int count) async {
    final demo = DemoSense();
    await demo.signIn();
    final photo = await StylzDemoPhotoPicker().pick(StylzPhotoSource.camera, StylzPhotoUse.tryOn);
    final saved = await demo.sense.api.uploadTryOnPhoto(photo!);
    for (final product in StylzDemoServer.products.take(count)) {
      final run = demo.sense.api.tryOn(photoId: saved.id, product: product);
      for (var poll = 0; poll <= StylzDemoServer.tryOnPolls; poll++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await run;
    }
    return demo;
  }

  Finder tiles() => find.bySemanticsLabel(RegExp('^Your try-on, '));

  int asked(DemoSense demo) =>
      demo.server.requests.where((request) => request.path == _history).length;

  testWidgets('opens the picture full size and the product in the partner app', (tester) async {
    final demo = await withTryOns(tester, 2);
    await open(tester, demo.sense);
    expect(tiles(), findsNWidgets(2));
    expect(demo.server.events.last, 'my_try_ons_view');
    await tester.tapAt(tester.getCenter(tiles().first));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tapText('View product');
    expect(demo.calls.opened, [StylzDemoServer.products[1].productUrl]);
    await tester.tapBack();
    await tester.tap(find.text('View product').last);
    expect(demo.calls.opened.last, StylzDemoServer.products[0].productUrl);
  });

  testWidgets('says when there are none', (tester) async {
    final demo = await withTryOns(tester, 0);
    await open(tester, demo.sense);
    expect(find.text('No try-ons yet'), findsOneWidget);
  });

  testWidgets('a failure can be tried again', (tester) async {
    final demo = await withTryOns(tester, 1);
    demo.server.failNext(_history);
    await open(tester, demo.sense);
    expect(tiles(), findsNothing);
    await tester.tapText('Try again');
    expect(tiles(), findsOneWidget);
  });

  testWidgets('more load on scrolling, and a page that fails can be tried again', (tester) async {
    tester.useSize(const Size(390, 844));
    final demo = await withTryOns(tester, 11);
    await open(tester, demo.sense);
    expect(asked(demo), 1);
    demo.server.failNext(_history);
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -4000), 4000);
    await tester.pumpAndSettle();
    expect(asked(demo), 2);
    await tester.tapText('Try again');
    expect(asked(demo), 3);
    expect(demo.server.requests.last.body['pageNumber'], 2);
    await tester.fling(find.byType(CustomScrollView), const Offset(0, -4000), 4000);
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsNothing);
    await tester.tap(find.text('View product').last);
    expect(demo.calls.opened, [StylzDemoServer.products.first.productUrl]);
    expect(asked(demo), 3);
  });

  testWidgets('pulling down brings in new ones, and a failure keeps the list', (tester) async {
    final demo = await withTryOns(tester, 1);
    await open(tester, demo.sense);
    Future<void> pull() async {
      await tester.fling(find.byType(CustomScrollView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
    }

    demo.server.failNext(_history, error: 'Something broke.');
    await pull();
    expect(find.text('Something broke.'), findsOneWidget);
    expect(tiles(), findsOneWidget);
    await pull();
    expect(find.text('Something broke.'), findsNothing);
    expect(asked(demo), 3);
  });

  testWidgets('a picture that no longer loads asks for a new address', (tester) async {
    final scripted = ScriptedSense((_) => json(sample('try-on-history')));
    await scripted.startSignedIn();
    await open(tester, scripted.sense);
    await tester.tapText(_tryAgain);
    expect(scripted.sentTo(_history), hasLength(2));
    await tester.tapText('View product');
    expect(scripted.calls.opened.single, contains('/products/rust-block-print-kurta'));
  });

  testWidgets('one without a product or date still shows', (tester) async {
    final item = {...asJson((sample('try-on-history')['items'] as List).first)}
      ..remove('productUrl')
      ..remove('updatedOn');
    final scripted = ScriptedSense(
      (_) => json({
        'items': [item],
        'pageNumber': 1,
        'totalPages': 1,
      }),
    );
    await scripted.startSignedIn();
    await open(tester, scripted.sense);
    expect(find.text(_tryAgain), findsOneWidget);
    expect(find.text('View product'), findsNothing);
  });

  testWidgets('leaving while they load is safe', (tester) async {
    final answer = Completer<http.Response>();
    final scripted = ScriptedSense((_) => answer.future);
    await scripted.startSignedIn();
    await tester.pumpHost(
      scripted.sense,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => scripted.sense.openMyTryOns(context),
          child: const Text('Partner page'),
        ),
      ),
    );
    await tester.tapOnce('Partner page');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    answer.complete(json(sample('try-on-history')));
    await tester.pumpAndSettle();
    expect(partnerPage, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (size, textScale) in layouts) {
    testWidgets('fits $size at ${textScale}x text', (tester) async {
      final handle = tester.ensureSemantics();
      tester.useSize(size);
      final demo = await withTryOns(tester, 5);
      await open(tester, demo.sense, textScale: textScale);
      await tester.expectAccessible();
      await tester.tapAt(tester.getCenter(tiles().first));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.expectAccessible();
      handle.dispose();
    });
  }
}
