import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/navigation.dart';
import 'package:stylz_sense/src/scope.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

Widget _hostPage() => Column(
      children: [
        const Text('Host content'),
        StylzGate(
          feature: StylzFeature.tryOn,
          builder: (context, sense) => const Text('SDK widget'),
        ),
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              await openStylzPage<void>(
                context,
                page: StylzPage.justForYou,
                builder: (context) => const Text('SDK page'),
              );
              if (!context.mounted) return;
              await showStylzSheet<void>(
                context,
                title: 'Sheet',
                builder: (context) => const Text('SDK sheet'),
              );
              if (!context.mounted) return;
              await openTryOn(context, kurta);
              if (!context.mounted) return;
              final sense = StylzSenseScope.read(context);
              await sense?.openProfile(context);
              if (!context.mounted) return;
              await sense?.openMyTryOns(context);
              if (!context.mounted) return;
              await sense?.openJustForYou(context);
              if (!context.mounted) return;
              await sense?.openSearch(context);
              if (!context.mounted) return;
              await ensureStyleProfile(context, source: 'test');
            },
            child: const Text('Open everything'),
          ),
        ),
      ],
    );

void main() {
  Future<void> expectNothingDrawn(WidgetTester tester, ScriptedSense scripted) async {
    await tester.pumpHost(scripted.sense, _hostPage());
    expect(find.text('Host content'), findsOneWidget);
    expect(find.text('SDK widget'), findsNothing);
    expect(tester.getSize(find.byType(StylzGate)), Size.zero);

    await tester.tap(find.text('Open everything'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SDK'), findsNothing);

    scripted.sense.events.track(StylzEvent.pageView);
    await tester.pumpAndSettle();
    expect(scripted.requests.map((request) => request.path), everyElement('/config'));
    expect(tester.takeException(), isNull);
  }

  testWidgets('switched off: draws, opens and records nothing', (tester) async {
    final scripted =
        ScriptedSense((_) => json({}), config: () => json({...sample('config'), 'enabled': false}));
    await expectNothingDrawn(tester, scripted);
    scripted.sense.events.orderPlaced('1001');
    await tester.pumpAndSettle();
    expect(await scripted.storage.read('orders'), isNull);
  });

  testWidgets('each widget follows its own setting', (tester) async {
    for (final (feature, widget) in const [
      ('outfitScoreProductPage', StylzOutfitScoreButton(product: kurta)),
      ('outfitScoreCatalog', StylzOutfitScoreBadge(product: kurta)),
      ('completeTheLook', StylzCompleteTheLook(product: kurta)),
      ('similar', StylzSimilarItems(product: kurta)),
      ('search', StylzSearchButton()),
    ]) {
      for (final on in [true, false]) {
        await tester.pumpWidget(const SizedBox());
        final demo = DemoSense();
        demo.server.config['features'] = {feature: on};
        await tester.pumpHost(demo.sense, Center(child: widget));
        expect(tester.getSize(find.byWidget(widget)) != Size.zero, on, reason: '$feature $on');
      }
    }
  });

  for (final (name, answer) in <(String, http.Response Function())>[
    ('an unknown partner key', () => json({'error': 'Unknown partner.'}, 404)),
    ('a server error', () => http.Response('<html>', 502)),
    ('no connection', () => throw http.ClientException('offline')),
    ('an answer that is not an object', () => json(['surprise'])),
    ('an empty answer', () => json({})),
  ]) {
    testWidgets('$name: draws, opens and records nothing', (tester) async {
      await expectNothingDrawn(tester, ScriptedSense((_) => json({}), config: answer));
    });
  }

  testWidgets('a config that never answers leaves the app as it was', (tester) async {
    final scripted =
        ScriptedSense((_) => json({}), config: () => Completer<http.Response>().future);
    await tester.pumpHost(scripted.sense, _hostPage());
    expect(find.text('Host content'), findsOneWidget);
    expect(find.text('SDK widget'), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    expect(scripted.sense.isOn, isFalse);
  });

  testWidgets('a feature the partner does not have draws nothing', (tester) async {
    final scripted = ScriptedSense(
      (_) => json({}),
      config: () => json({
        ...sample('config'),
        'features': {'search': true},
      }),
    );
    await tester.pumpHost(scripted.sense, _hostPage());
    expect(scripted.sense.isOn, isTrue);
    expect(find.text('SDK widget'), findsNothing);
  });

  testWidgets('an SDK widget outside the scope draws nothing', (tester) async {
    await tester.pumpWidget(MaterialApp(home: _hostPage()));
    await tester.tap(find.text('Open everything'));
    await tester.pumpAndSettle();
    expect(find.textContaining('SDK'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('starting again after a failure turns the SDK on', (tester) async {
    var online = false;
    final scripted = ScriptedSense(
      (_) => json({}),
      config: () => online ? json(sample('config')) : throw http.ClientException('offline'),
    );
    await tester.pumpHost(scripted.sense, _hostPage());
    expect(find.text('SDK widget'), findsNothing);

    online = true;
    await scripted.sense.start();
    await tester.pumpAndSettle();
    expect(find.text('SDK widget'), findsOneWidget);
    expect(scripted.calls.errors, hasLength(1));
  });

  testWidgets('an SDK widget that fails to build is left out and reported', (tester) async {
    final demo = DemoSense();
    await tester.pumpHost(
      demo.sense,
      Column(
        children: [
          const Text('Host content'),
          StylzGate(builder: (context, sense) => throw StateError('broken')),
        ],
      ),
    );
    expect(find.text('Host content'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(demo.calls.errors.single, isStateError);
  });
}
