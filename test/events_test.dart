import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/events/attribution.dart';
import 'package:stylz_sense/src/events/product_path.dart';
import 'package:stylz_sense/src/json.dart';
import 'package:stylz_sense/src/models.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

StylzProduct product(String handle) =>
    StylzProduct(productUrl: 'https://example-store.test/products/$handle', id: 'id-$handle');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ScriptedSense> started({StylzStorage? storage}) async {
    final scripted = ScriptedSense((_) => json({'ok': true}), storage: storage);
    await scripted.sense.start();
    return scripted;
  }

  Json lastEvent(ScriptedSense scripted) => scripted.sentTo('/r').last;
  Json lastData(ScriptedSense scripted) => asJson(lastEvent(scripted)['additionalData']);

  test('product paths are read as the web script reads them', () {
    expect(productPathFrom('https://x.test/products/a-b?variant=1#top'), '/products/a-b');
    expect(productPathFrom('https://x.test/collections/new/products/a/extra'), '/products/a');
    expect(productPathFrom('/products/a?x=1'), '/products/a');
    expect(productPathFrom('https://x.test/products/'), isNull);
    expect(productPathFrom('https://x.test/pages/about'), isNull);
    expect(productPathFrom(null), isNull);
  });

  test('look ids match the ones the web script computes', () {
    expect(StylzLook.of([product('b'), product('a')])!.id, '653222c');
    expect(
      StylzLook.of([
        product('tan-leather-jutti'),
        product('rust-block-print-kurta'),
        product('camel-linen-palazzo'),
      ])!
          .id,
      'c7c7da8a',
    );
  });

  test('an event says who, what, where and on which platform', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final scripted = await started();
    scripted.sense.events.track(
      StylzEvent.scoreBadgeClick,
      page: StylzPage.product,
      productUrl: kurta.productUrl,
      data: {'surface': 'product'},
    );
    await pumpEventQueue();
    expect(lastEvent(scripted), {
      'trackingId': scripted.sense.events.trackingId,
      'eventName': 'score_badge_click',
      'pagePath': '/app/product',
      'productPath': '/products/rust-block-print-kurta',
      'additionalData': {'platform': 'ios', 'pageType': 'product', 'surface': 'product'},
    });
    expect(scripted.sense.events.trackingId, matches(RegExp(r'^[a-zA-Z0-9._-]{1,128}$')));
    debugDefaultTargetPlatformOverride = null;
  });

  test('the same event twice in quick succession counts once', () async {
    final scripted = await started();
    for (final surface in ['product', 'product', 'catalog']) {
      scripted.sense.events.track(StylzEvent.scoreBadgeClick, data: {'surface': surface});
    }
    await pumpEventQueue();
    expect(scripted.sentTo('/r'), hasLength(2));
  });

  test('the tracking id survives a restart and signing out', () async {
    final storage = StylzMemoryStorage();
    final first = await started(storage: storage);
    final id = first.sense.events.trackingId;
    await storage.writeSecret('session', '{"token":"t"}');
    final second = await started(storage: storage);
    expect(second.sense.session.isSignedIn, isTrue);
    await second.sense.session.signOut();
    final third = await started(storage: storage);
    expect(third.sense.events.trackingId, id);
    expect(third.sense.session.isSignedIn, isFalse);
  });

  test('failures never reach the partner app', () async {
    final scripted = ScriptedSense((_) => throw http.ClientException('offline'));
    await scripted.sense.start();
    scripted.sense.events.track(StylzEvent.searchOpen);
    scripted.sense.events.orderPlaced('1001');
    await pumpEventQueue();
    expect(scripted.sentTo('/r'), hasLength(1));
    expect(scripted.calls.errors, isEmpty);
  });

  test('results shown, then opened, then added to the bag', () async {
    final scripted = await started();
    final events = scripted.sense.events;
    final results = StylzResults.fromJson(sample('similar'));
    final recommendation = events.resultsShown(
      StylzEvent.similarSuccess,
      results,
      page: StylzPage.product,
      anchorProductUrl: kurta.productUrl,
    );
    await pumpEventQueue();
    expect(lastEvent(scripted)['productPath'], '/products/rust-block-print-kurta');
    expect(lastData(scripted), {
      'platform': 'android',
      'pageType': 'product',
      'feature': 'similar',
      'recommendationId': recommendation.id,
      'itemCount': 2,
      'recommendedProductPaths': ['/products/olive-wrap-top', '/products/teal-tiered-dress'],
      'productPaths': ['/products/olive-wrap-top', '/products/teal-tiered-dress'],
      'productIds': ['66f0c0de0000000000000002', '66f0c0de0000000000000007'],
    });

    events.recommendationOpened(results.items.last, recommendation, position: 2);
    await pumpEventQueue();
    expect(lastEvent(scripted)['eventName'], 'recommendation_click');
    expect(lastData(scripted), {
      'platform': 'android',
      'pageType': 'other',
      'sourceFeature': 'similar_success',
      'recommendationId': recommendation.id,
      'anchorProductPath': '/products/rust-block-print-kurta',
      'position': 2,
      'productId': '66f0c0de0000000000000007',
    });

    events.addedToBag(results.items.last, quantity: 2, variantId: 'v1');
    await pumpEventQueue();
    final added = lastData(scripted);
    expect(added, containsPair('quantity', 2));
    expect(added, containsPair('priceCents', 349900));
    expect(added, containsPair('isRecommended', true));
    final attribution = asJson(added['attribution']);
    expect(attribution['attributionType'], 'direct');
    expect(attribution['attributionReason'], 'recommendation_click');
    expect(attribution['attributionSource'], 'live');
    expect(attribution['position'], 2);
    expect(
      attribution.list('touches', (touch) => touch['attributionReason'] as String),
      ['recommendation_click', 'recommendation_impression'],
    );
  });

  test('a feature used on a product is credited without calling it recommended', () async {
    final scripted = await started();
    scripted.sense.events
      ..featureUsed(StylzEvent.tryOnSuccess, kurta.productUrl)
      ..addedToBag(kurta);
    await pumpEventQueue();
    expect(lastData(scripted), containsPair('isRecommended', false));
    expect(asJson(lastData(scripted)['attribution'])['sourceFeature'], 'try_on_success');

    scripted.sense.events.addedToBag(product('never-touched'));
    await pumpEventQueue();
    expect(lastData(scripted).containsKey('attribution'), isFalse);
  });

  test('touches older than a week no longer count', () async {
    final storage = StylzMemoryStorage();
    final old = DateTime.now().subtract(const Duration(days: 8)).millisecondsSinceEpoch;
    await storage.write(
      'touches',
      '{"/products/a":{"at":$old,"touches":[{"t":"direct","r":"feature_used","f":"x","at":$old}]}}',
    );
    final scripted = await started(storage: storage);
    scripted.sense.events.addedToBag(product('a'));
    await pumpEventQueue();
    expect(lastData(scripted).containsKey('attribution'), isFalse);
  });

  test('looks shown are sent with the order, newest first, with the campaign', () async {
    final scripted = await started();
    final events = scripted.sense.events
      ..openedFromLink(
        Uri.parse('https://example-store.test/sale?utm_source=Insta&gclid=1&stylz_click_id=c1'),
      );
    final looks = StylzResults.fromJson(sample('complete-look'));
    final recommendation = events.looksShown(
      StylzEvent.completeLookSuccess,
      looks,
      anchorProductUrl: kurta.productUrl,
    );
    await pumpEventQueue();
    expect(lastData(scripted), containsPair('feature', 'complete_look'));
    expect(lastData(scripted), containsPair('lookCount', 2));
    expect(lastData(scripted), containsPair('utm_source', 'insta'));
    expect(recommendation.lookIdFor(looks.categories.first.items), 'c7c7da8a');

    events.orderPlaced(' LF-1001 ');
    await pumpEventQueue();
    final order = scripted.sentTo('/orders').single;
    expect(order['trackingId'], events.trackingId);
    expect(order['orderNumber'], 'LF-1001');
    expect(order['attribution'], {
      'utm_source': 'insta',
      'click_id_type': 'gclid',
      'landing_path': '/sale',
      'stylz_click_id': 'c1',
    });
    final sent = order.list('looks', (look) => look);
    expect(sent.map((look) => look['f']), ['complete_look', 'complete_look']);
    expect(sent.last, {
      'id': 'c7c7da8a',
      'f': 'complete_look',
      'p': [
        '/products/rust-block-print-kurta',
        '/products/camel-linen-palazzo',
        '/products/tan-leather-jutti',
      ],
    });
  });

  test('a link that opens the app replaces the stored campaign, even before the SDK has started',
      () async {
    final storage = StylzMemoryStorage();
    await storage.write(
      'source',
      '{"utm_source":"mail","utm_term":"old","stylz_click_id":"c1","landing_path":"/"}',
    );
    await storage.write('orders', '[{"orderNumber":"1000"}]');
    final scripted = ScriptedSense((_) => json({'ok': true}), storage: storage);
    scripted.sense.events
      ..openedFromLink(Uri.parse('https://example-store.test/sale?utm_source=insta'))
      ..orderPlaced('1001');
    await scripted.sense.start();
    await pumpEventQueue();
    final orders = scripted.sentTo('/orders');
    expect(orders.map((order) => order['orderNumber']), ['1000', '1001']);
    expect(orders.last['attribution'], {
      'utm_source': 'insta',
      'landing_path': '/sale',
      'stylz_click_id': 'c1',
    });
  });

  test('events from before the settings have loaded are sent once they have', () async {
    final scripted = ScriptedSense((_) => json({'ok': true}));
    scripted.sense.events.track(StylzEvent.pageView, page: StylzPage.home);
    await scripted.sense.start();
    await pumpEventQueue();
    expect(scripted.sentTo('/r').map((event) => event['pagePath']), ['/app/home']);
  });

  test('events from before the settings have loaded are dropped when the SDK is off', () async {
    final scripted = ScriptedSense(
      (_) => json({'ok': true}),
      config: () => json({...sample('config'), 'enabled': false}),
    );
    scripted.sense.events.track(StylzEvent.pageView, page: StylzPage.home);
    await scripted.sense.start();
    await pumpEventQueue();
    expect(scripted.sentTo('/r'), isEmpty);
  });

  test('each similar item forms a look with the product when results are not grouped', () {
    final results = StylzResults.fromJson(sample('similar'));
    final looks = StylzLook.allIn(results, anchorPath: '/products/a');
    expect(looks.map((look) => look.paths), [
      ['/products/a', '/products/olive-wrap-top'],
      ['/products/a', '/products/teal-tiered-dress'],
    ]);
  });

  test('an order that could not be sent is sent on the next start', () async {
    final storage = StylzMemoryStorage();
    final offline = ScriptedSense((_) => throw http.ClientException('offline'), storage: storage);
    await offline.sense.start();
    offline.sense.events
      ..orderPlaced('1001')
      ..orderPlaced('1001')
      ..orderPlaced('1002');
    await pumpEventQueue();

    final online = await started(storage: storage);
    await pumpEventQueue();
    expect(online.sentTo('/orders').map((order) => order['orderNumber']), ['1001', '1002']);
    expect(await storage.read('orders'), '[]');
  });

  testWidgets('an order is retried when the server fails, and only until it succeeds',
      (tester) async {
    var answers = [502, 429, 200];
    final scripted = ScriptedSense(
      (_) => json({}, answers.removeAt(0), const {'retry-after': '5'}),
    );
    await scripted.sense.start();
    scripted.sense.events.orderPlaced('1001');
    int sent() => scripted.sentTo('/orders').length;
    await tester.pump(const Duration(seconds: 1));
    expect(sent(), 1);
    await tester.pump(const Duration(seconds: 4));
    expect(sent(), 2);
    await tester.pump(const Duration(seconds: 5));
    expect(sent(), 3);
    expect(await scripted.storage.read('orders'), '[]');
    await tester.pump(const Duration(minutes: 5));
    expect(sent(), 3);
  });

  testWidgets('an order is kept for the next start once the retries run out', (tester) async {
    final scripted = ScriptedSense((_) => json({}, 502));
    await scripted.sense.start();
    scripted.sense.events.orderPlaced('1001');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 30));
    }
    expect(scripted.sentTo('/orders'), hasLength(4));
    expect(await scripted.storage.read('orders'), contains('1001'));
  });

  test('an order the server refuses is dropped', () async {
    final scripted = ScriptedSense((_) => json({'error': 'No.'}, 400));
    await scripted.sense.start();
    scripted.sense.events.orderPlaced('bad');
    await pumpEventQueue();
    expect(await scripted.storage.read('orders'), '[]');
  });
}
