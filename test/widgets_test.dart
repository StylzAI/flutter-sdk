import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/events/events.dart';
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/models.dart';
import 'package:stylz_sense/src/navigation.dart';
import 'package:stylz_sense/src/scope.dart';
import 'package:stylz_sense/src/screens/sign_in_screen.dart';
import 'package:stylz_sense/src/theme.dart';
import 'package:stylz_sense/src/widgets/body_shape_image.dart';
import 'package:stylz_sense/src/widgets/button.dart';
import 'package:stylz_sense/src/widgets/page_frame.dart';
import 'package:stylz_sense/src/widgets/product_card.dart';
import 'package:stylz_sense/src/widgets/states.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

const _recommendation = StylzRecommendation(id: 'rec-1', source: StylzEvent.similarSuccess);

const _scored = StylzProduct(
  productUrl: 'https://example-store.test/products/olive-wrap-top',
  title: 'Olive Wrap Top',
  brand: 'Tarini',
  price: 1799,
  currency: 'INR',
  overallScore: 88,
);

Widget _card({bool showAddToBag = false, VoidCallback? onScoreTap}) => Center(
      child: SizedBox(
        width: 160,
        child: StylzProductCard(
          product: _scored,
          recommendation: _recommendation,
          position: 3,
          page: StylzPage.product,
          showAddToBag: showAddToBag,
          onScoreTap: onScoreTap,
        ),
      ),
    );

void main() {
  group('the partner look', () {
    testWidgets('applies inside SDK widgets and nowhere else', (tester) async {
      final scripted = ScriptedSense((_) => json({}));
      late StylzTheme sdk;
      late ThemeData inside;
      late ThemeData outside;
      await tester.pumpHost(
        scripted.sense,
        Column(
          children: [
            Builder(
              builder: (context) {
                outside = Theme.of(context);
                return const SizedBox();
              },
            ),
            StylzGate(
              builder: (context, sense) {
                sdk = StylzTheme.of(context);
                inside = Theme.of(context);
                return const SizedBox();
              },
            ),
          ],
        ),
      );
      expect(sdk.accent, const Color(0xFFB4552D));
      expect(sdk.cornerRadius, 8);
      expect(sdk.heading.fontFamily, 'Playfair Display');
      expect(sdk.body.fontFamily, 'Inter');
      expect(sdk.body.fontFamilyFallback, ['HostFont']);
      expect(inside.colorScheme.primary, const Color(0xFF1F1F1F));
      expect(outside.scaffoldBackgroundColor, Colors.pink);
    });

    test('can be overridden in code, and survives a bad colour in the settings', () {
      final brand = StylzConfig.fromJson({
        'brand': {
          'colors': {'primary': 'tomato', 'accent': '#abc'},
          'fonts': {'body': 'Inter'},
        },
      }).brand;
      final theme = StylzTheme.resolve(
        brand,
        const StylzThemeOverrides(
            surface: Color(0xFF000000), bodyFont: 'HostSans', cornerRadius: 0),
      );
      expect(theme.primary, const Color(0xFF1F1F1F));
      expect(theme.accent, const Color(0xFFAABBCC));
      expect(theme.surface, const Color(0xFF000000));
      expect(theme.body.fontFamily, 'HostSans');
      expect(theme.cornerRadius, 0);
    });
  });

  group('a product card', () {
    testWidgets('opens the product in the partner app and records it', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      demo.server.requests.clear();
      await tester.pumpHost(demo.sense, _card());
      expect(find.text('₹1,799'), findsOneWidget);
      expect(find.text('88%'), findsOneWidget);
      expect(find.text('Add to bag'), findsNothing);

      await tester.tap(find.text('Olive Wrap Top'));
      await tester.pumpAndSettle();
      expect(demo.calls.opened, [_scored.productUrl]);
      expect(demo.server.events, ['recommendation_click']);
    });

    testWidgets('says what it is to a screen reader', (tester) async {
      final handle = tester.ensureSemantics();
      final demo = DemoSense();
      await demo.signIn();
      demo.server.requests.clear();
      await tester.pumpHost(demo.sense, _card(onScoreTap: () {}));
      expect(find.bySemanticsLabel('Olive Wrap Top, by Tarini, ₹1,799'), findsOneWidget);
      expect(find.bySemanticsLabel('88 percent style match'), findsOneWidget);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      handle.dispose();
    });

    testWidgets('names the brand only for a partner that wants it', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(demo.sense, _card());
      expect(find.text('Tarini'), findsOneWidget);
      final oneBrand = ScriptedSense(
        (_) => json({}),
        config: () => json({
          ...sample('config'),
          'features': {'similar': true},
        }),
      );
      await tester.pumpHost(oneBrand.sense, _card());
      expect(find.text('Tarini'), findsNothing);
      expect(find.text('Olive Wrap Top'), findsOneWidget);
    });

    testWidgets('has a score that can be tapped on its own', (tester) async {
      var tapped = 0;
      final demo = DemoSense();
      await demo.signIn();
      demo.server.requests.clear();
      await tester.pumpHost(demo.sense, _card(onScoreTap: () => tapped++));
      await tester.tap(find.text('88%'));
      expect(tapped, 1);
      expect(demo.calls.opened, isEmpty);
    });

    testWidgets('records a bag add only when the partner app added it', (tester) async {
      final demo = DemoSense();
      demo.calls.addSucceeds = false;
      await tester.pumpHost(demo.sense, _card(showAddToBag: true));
      await tester.tap(find.text('Add to bag'));
      await tester.pumpAndSettle();
      expect(demo.calls.added, hasLength(1));
      expect(demo.server.events, isEmpty);

      demo.calls.addSucceeds = true;
      await tester.tap(find.text('Add to bag'));
      await tester.pumpAndSettle();
      expect(demo.server.events, ['cart_add']);
    });

    testWidgets("a sheet the partner app opens has the partner app's look", (tester) async {
      Color? background;
      final sense = StylzSense.demo(
        host: StylzHost(
          openProduct: (_, __) {},
          openLink: (_, __) {},
          addToBag: (context, _) async {
            final added = await showModalBottomSheet<bool>(
              context: context,
              builder: (context) {
                background = Theme.of(context).scaffoldBackgroundColor;
                return const SizedBox();
              },
            );
            return added ?? false;
          },
        ),
        server: StylzDemoServer(delays: false),
      );
      await tester.pumpHost(sense, _card(showAddToBag: true));
      await tester.tap(find.text('Add to bag'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(background, Colors.pink);
    });

    testWidgets('fits large text', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        SingleChildScrollView(child: _card(showAddToBag: true, onScoreTap: () {})),
        textScale: 2.5,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('survives a partner callback that throws', (tester) async {
      final sense = StylzSense.demo(
        host: StylzHost(
          openProduct: (_, __) => throw StateError('host bug'),
          openLink: (_, __) {},
          onError: (_, __) => throw StateError('and its reporter too'),
        ),
        server: StylzDemoServer(delays: false),
      );
      await tester.pumpHost(sense, _card());
      await tester.tap(find.text('Olive Wrap Top'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('states', () {
    Widget loader(Future<List<String>> Function() load) => StylzGate(
          builder: (context, sense) => StylzLoader<List<String>>(
            load: load,
            isEmpty: (items) => items.isEmpty,
            empty: const StylzEmpty(title: 'Nothing yet', message: 'Try another search.'),
            builder: (context, items, reload) => Text(items.join()),
          ),
        );

    testWidgets('loading, then an error with a retry, then the content', (tester) async {
      final demo = DemoSense();
      var tries = 0;
      final first = Completer<List<String>>();
      await demo.sense.start();
      await tester.pumpWidget(
        StylzSenseScope(
          sense: demo.sense,
          child: MaterialApp(
            home: Scaffold(body: loader(() => ++tries == 1 ? first.future : Future.value(['Hi']))),
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      first.completeError(const StylzException(StylzErrorKind.server, 'Our fault.'));
      await tester.pumpAndSettle();
      expect(find.text('Our fault.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Hi'), findsOneWidget);
    });

    testWidgets('empty', (tester) async {
      await tester.pumpHost(DemoSense().sense, loader(() async => []));
      expect(find.text('Nothing yet'), findsOneWidget);
    });

    testWidgets('an unexpected error is reported and shown kindly', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(demo.sense, loader(() async => throw StateError('bug')));
      expect(find.text('Something went wrong. Please try again.'), findsOneWidget);
      expect(demo.calls.errors.single, isStateError);
    });

    testWidgets('an expired session offers sign-in, then tries again', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        loader(() async =>
            demo.sense.session.isSignedIn ? ['Welcome back'] : throw StylzException.signInNeeded),
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      expect(demo.server.events, ['login_open']);

      await demo.signIn();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
    });
  });

  group('a button', () {
    testWidgets('shows progress and ignores taps while it works', (tester) async {
      final work = Completer<void>();
      var taps = 0;
      await tester.pumpHost(
        DemoSense().sense,
        StylzGate(
          builder: (context, sense) => StylzButton(
            'Save',
            onPressed: () {
              taps++;
              return work.future;
            },
          ),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.text('Save'), warnIfMissed: false);
      work.complete();
      await tester.pumpAndSettle();
      expect(taps, 1);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('reports an error its action did not handle', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        StylzGate(
          builder: (context, sense) =>
              StylzButton('Save', onPressed: () async => throw StateError('bug')),
        ),
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(demo.calls.errors.single, isStateError);
    });
  });

  group('pages and sheets', () {
    Widget opener(Future<void> Function(BuildContext context) open) => Builder(
          builder: (context) =>
              TextButton(onPressed: () => open(context), child: const Text('Open')),
        );

    Future<void> page(BuildContext context) => openStylzPage<void>(
          context,
          page: StylzPage.justForYou,
          builder: (context) => const StylzPageFrame(child: Text('Picked for you')),
        );

    Future<void> sheet(BuildContext context) => showStylzSheet<void>(
          context,
          title: 'Your score',
          builder: (context) => const Column(
            children: [
              Text('Lovely'),
              TextField(contextMenuBuilder: stylzContextMenu),
              SizedBox(height: 2000),
            ],
          ),
        );

    testWidgets('a page covers a nested navigator and closes back to it', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        Column(
          children: [
            Expanded(
              child: Navigator(
                onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => opener(page)),
              ),
            ),
            const Text('Tab bar'),
          ],
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Picked for you'), findsOneWidget);
      expect(find.text('Demo Store'), findsOneWidget);
      expect(find.text('Tab bar'), findsNothing);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
    });

    testWidgets('a sheet scrolls, and closes from its button and from outside', (tester) async {
      await tester.pumpHost(DemoSense().sense, opener(sheet));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('Lovely'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Lovely'), findsNothing);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(find.text('Lovely'), findsNothing);
    });

    testWidgets('work in an app that is not built with flutter/material', (tester) async {
      await tester.pumpWidget(
        StylzSenseScope(
          sense: DemoSense().sense,
          child: WidgetsApp(
            color: Colors.white,
            pageRouteBuilder: <T>(RouteSettings settings, WidgetBuilder builder) =>
                PageRouteBuilder<T>(
              settings: settings,
              pageBuilder: (context, _, __) => builder(context),
            ),
            home: _plainOpener(page, sheet),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Page'));
      await tester.pumpAndSettle();
      expect(find.text('Picked for you'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sheet'));
      await tester.pumpAndSettle();
      expect(find.text('Lovely'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'hello');
      await tester.longPress(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(find.byType(AdaptiveTextSelectionToolbar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('flows', () {
    Future<BuildContext> hostContext(WidgetTester tester, DemoSense demo) async {
      late BuildContext host;
      await tester.pumpHost(
        demo.sense,
        Builder(
          builder: (context) {
            host = context;
            return const SizedBox();
          },
        ),
      );
      return host;
    }

    testWidgets('sign-in is skipped for a signed-in shopper', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      final host = await hostContext(tester, demo);
      if (!host.mounted) return;
      expect(await ensureSignedIn(host, source: 'score_badge'), isTrue);
      expect(find.byType(StylzSignInScreen), findsNothing);
    });

    testWidgets('backing out of sign-in stops what needed it', (tester) async {
      final demo = DemoSense();
      final host = await hostContext(tester, demo);
      if (!host.mounted) return;
      final ready = ensureStyleProfile(host, source: 'score_badge', productUrl: kurta.productUrl);
      await tester.pumpAndSettle();
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await tester.pumpAndSettle();
      expect(await ready, isFalse);
      final event = demo.server.requests.singleWhere((request) => request.path == '/r').body;
      expect(event['productPath'], '/products/rust-block-print-kurta');
      expect(event['additionalData'], containsPair('source', 'score_badge'));
    });

    testWidgets('a complete profile needs no screen', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      await demo.completeProfile();
      final host = await hostContext(tester, demo);
      if (!host.mounted) return;
      expect(await ensureStyleProfile(host, source: 'score_badge'), isTrue);
    });

    testWidgets('a status that cannot be loaded does not block the shopper', (tester) async {
      final demo = DemoSense();
      await demo.signIn();
      final host = await hostContext(tester, demo);
      demo.server.failNext('/onboarding/status');
      if (!host.mounted) return;
      expect(await ensureStyleProfile(host, source: 'score_badge'), isTrue);
    });
  });

  group('pictures', () {
    testWidgets('have a placeholder when missing or broken', (tester) async {
      final demo = DemoSense();
      await tester.pumpHost(
        demo.sense,
        const Column(
          children: [
            SizedBox.square(dimension: 50, child: StylzImage(null)),
            SizedBox.square(dimension: 50, child: StylzImage('https://x.test/a.jpg', label: 'A')),
          ],
        ),
      );
      expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('from Shopify are asked for at the size they are shown', (tester) async {
      final demo = DemoSense();
      String shown() => '${tester.widget<Image>(find.byType(Image)).image}';
      Future<void> show(String url) => tester.pumpHost(
            demo.sense,
            Center(child: SizedBox(width: 100, height: 100, child: StylzImage(url))),
          );
      await show('https://cdn.shopify.com/s/files/a.jpg?v=1');
      expect(
        (tester.widget<Image>(find.byType(Image)).image as ResizeImage).imageProvider,
        const NetworkImage('https://cdn.shopify.com/s/files/a.jpg?v=1&width=400'),
        reason: shown(),
      );
      await show('https://x.test/a.jpg');
      expect(
        (tester.widget<Image>(find.byType(Image)).image as ResizeImage).imageProvider,
        const NetworkImage('https://x.test/a.jpg'),
      );
    });

    testWidgets('exist for every body shape the server names', (tester) async {
      for (final gender in StylzGender.values) {
        final demo = DemoSense();
        await demo.signIn('99999000${gender.index}0');
        await demo.sense.session.saveGender(gender);
        final shapes = [
          ...await demo.sense.session.bodyShapes(),
          if (gender == StylzGender.female) const StylzBodyShape(id: 'PEAR', shape: 'Pear'),
        ];
        for (final shape in shapes) {
          await tester.pumpWidget(
            MaterialApp(home: StylzBodyShapeImage(shape, gender: gender)),
          );
          final image = tester.widget<Image>(find.byType(Image)).image as AssetImage;
          await tester.runAsync(
            () async => expect(
              (await DefaultAssetBundle.of(tester.element(find.byType(StylzBodyShapeImage)))
                      .load(image.keyName))
                  .lengthInBytes,
              greaterThan(1000),
              reason: shape.id,
            ),
          );
        }
      }
    });

    testWidgets('a huge logo is loaded only as large as it is shown', (tester) async {
      final demo = DemoSense();
      demo.server.config['brand']['logoUrl'] = 'https://example-store.test/images/logo.png';
      await demo.sense.start();
      await tester.pumpHost(
        demo.sense,
        StylzGate(builder: (context, sense) => const StylzBrandMark()),
      );
      final logo = tester.widget<Image>(find.byType(Image)).image as ResizeImage;
      expect(logo.height, 28 * tester.view.devicePixelRatio);
      expect(logo.width, isNull);
    });

    testWidgets("an SVG logo gives way to the partner's name", (tester) async {
      final scripted = ScriptedSense((_) => http.Response('', 404));
      await tester.pumpHost(
        scripted.sense,
        StylzGate(builder: (context, sense) => const StylzBrandMark()),
      );
      expect(find.text('Example Store'), findsOneWidget);
    });
  });
}

Widget _plainOpener(
  Future<void> Function(BuildContext) page,
  Future<void> Function(BuildContext) sheet,
) =>
    Builder(
      builder: (context) => Column(
        children: [
          GestureDetector(onTap: () => page(context), child: const Text('Page')),
          GestureDetector(onTap: () => sheet(context), child: const Text('Sheet')),
        ],
      ),
    );
