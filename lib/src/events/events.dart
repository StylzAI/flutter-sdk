import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../api/api.dart';
import '../errors.dart';
import '../json.dart';
import '../models.dart';
import '../storage.dart';
import 'attribution.dart';
import 'event_names.dart';
import 'product_path.dart';

/// One set of recommendations shown to the shopper. Give it to the product cards that show them, so taps and
/// orders are credited to it.
class StylzRecommendation {
  const StylzRecommendation({required this.id, required this.source, this.anchorPath});

  final String id;

  /// The event that brought these recommendations, such as [StylzEvent.similarSuccess].
  final StylzEvent source;

  /// The product they were recommended for.
  final String? anchorPath;

  /// The look a card belongs to: pass the whole outfit, or the single item when results aren't grouped.
  String? lookIdFor(List<StylzProduct> outfit) => StylzLook.of(outfit, anchorPath: anchorPath)?.id;
}

/// Records what shoppers do, for the partner's dashboard. Nothing here throws, waits or shows an error.
class StylzEvents {
  StylzEvents(this._api, this._storage,
      {required bool Function() isOn, required bool Function() isOff})
      : _isOn = isOn,
        _isOff = isOff,
        _attribution = StylzAttribution(_storage);

  static const _repeatWindow = Duration(milliseconds: 750);
  static const _maxPendingOrders = 20;
  static const _maxEarlyEvents = 20;
  static const _orderRetries = [
    Duration(seconds: 2),
    Duration(seconds: 10),
    Duration(seconds: 30),
  ];

  final StylzApi _api;
  final StylzStorage _storage;
  final bool Function() _isOn;
  final bool Function() _isOff;
  final StylzAttribution _attribution;

  String? _trackingId;
  bool _restored = false;
  final List<void Function()> _early = [];
  final List<void Function()> _earlyEvents = [];
  List<Json> _pendingOrders = [];
  bool _sendingOrders = false;
  String? _lastKey;
  DateTime _lastAt = DateTime(0);

  /// A random id made once per install and kept after signing out.
  String? get trackingId => _trackingId;

  /// Returns true the first time the app runs after being installed.
  Future<bool> restore() async {
    final stored = await _storage.read('tracking_id');
    _trackingId = stored ?? _randomId();
    if (stored == null) await _storage.write('tracking_id', _trackingId);
    await _attribution.restore();
    try {
      final orders = jsonDecode(await _storage.read('orders') ?? '[]');
      _pendingOrders = [
        ...asJson({'orders': orders}).list('orders', (order) => order),
        ..._pendingOrders,
      ];
    } on FormatException {
      await _storage.write('orders', null);
    }
    _restored = true;
    for (final action in _early) {
      action();
    }
    _early.clear();
    return stored == null;
  }

  /// Records [event]. The same event for the same page and product within 750 ms is counted once. Events from before
  /// the partner's settings have loaded, such as the first page view, are sent once they have.
  void track(
    StylzEvent event, {
    StylzPage page = StylzPage.other,
    String? productUrl,
    Map<String, Object?> data = const {},
  }) {
    if (!_isOn()) {
      if (!_isOff() && _earlyEvents.length < _maxEarlyEvents) {
        _earlyEvents.add(() => track(event, page: page, productUrl: productUrl, data: data));
      }
      return;
    }
    if (_trackingId == null) return;
    final productPath = productPathFrom(productUrl);
    final key =
        [event, page, productPath, data['surface'], data['option'], data['source']].join('|');
    final now = DateTime.now();
    if (key == _lastKey && now.difference(_lastAt) < _repeatWindow) return;
    _lastKey = key;
    _lastAt = now;
    unawaited(_send({
      'trackingId': _trackingId,
      'eventName': event.wireName,
      'pagePath': page.path,
      if (productPath != null) 'productPath': productPath,
      'additionalData': {
        ..._attribution.source,
        'platform': defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
        'pageType': page.type,
        if (event.feature != null) 'feature': event.feature,
        ...data,
      },
    }));
  }

  /// Sends what [track] was told before the partner's settings had loaded.
  void sendEarlyEvents() {
    for (final send in _earlyEvents) {
      send();
    }
    _earlyEvents.clear();
  }

  /// Records search, similar or Just for you results, and returns what their product cards need.
  StylzRecommendation resultsShown(
    StylzEvent event,
    StylzResults results, {
    StylzPage page = StylzPage.other,
    String? anchorProductUrl,
    Map<String, Object?> data = const {},
  }) {
    final anchor = productPathFrom(anchorProductUrl);
    final items = results.items.isNotEmpty
        ? results.items
        : [for (final category in results.categories) ...category.items];
    final found = productPathsAndIds(items, exclude: anchor);
    final recommendation = StylzRecommendation(id: _randomId(), source: event, anchorPath: anchor);
    if (anchor != null) _attribution.touch(anchor, StylzTouch.featureUsed(event.wireName));
    _attribution.touchAll({
      for (final path in found.paths)
        path: StylzTouch.impression(
          feature: event.wireName,
          recommendationId: recommendation.id,
          anchorPath: anchor,
        ),
    });
    track(event, page: page, productUrl: anchor, data: {
      ...data,
      'recommendationId': recommendation.id,
      'itemCount': items.length,
      'recommendedProductPaths': found.paths,
      'productPaths': found.paths,
      'productIds': found.ids,
      if (results.queryImageUrl != null) 'imageUrl': results.queryImageUrl,
      if (results.prompt != null) 'prompt': results.prompt,
    });
    return recommendation;
  }

  /// Records complete-the-look outfits, remembers them for the order, and returns what their cards need.
  StylzRecommendation looksShown(
    StylzEvent event,
    StylzResults results, {
    StylzPage page = StylzPage.other,
    String? anchorProductUrl,
    Map<String, Object?> data = const {},
  }) {
    const feature = 'complete_look';
    final anchor = productPathFrom(anchorProductUrl);
    final looks = StylzLook.allIn(results, anchorPath: anchor);
    final recommendation = StylzRecommendation(id: _randomId(), source: event, anchorPath: anchor);
    final touches = <String, StylzTouch>{};
    for (final look in looks) {
      for (final path in look.paths) {
        if (path == anchor) continue;
        touches.putIfAbsent(
          path,
          () => StylzTouch.impression(
            feature: event.wireName,
            recommendationId: recommendation.id,
            anchorPath: anchor,
            lookId: look.id,
          ),
        );
      }
    }
    if (anchor != null) _attribution.touch(anchor, StylzTouch.featureUsed(event.wireName));
    _attribution.touchAll(touches);
    track(event, page: page, productUrl: anchor, data: {
      ...data,
      'feature': feature,
      'recommendationId': recommendation.id,
      'recommendedProductPaths': touches.keys.toList(),
      'lookCount': looks.length,
      'looks': [for (final look in looks) look.toEventJson()],
    });
    _attribution.rememberLooks(looks, feature);
    return recommendation;
  }

  /// Records that the shopper opened a recommended product. [position] counts from 1.
  void recommendationOpened(
    StylzProduct product,
    StylzRecommendation recommendation, {
    StylzPage page = StylzPage.other,
    int? position,
    String? lookId,
  }) {
    final path = productPathFrom(product.productUrl);
    if (path == null) return;
    _attribution.touch(
      path,
      StylzTouch.click(
        feature: recommendation.source.wireName,
        recommendationId: recommendation.id,
        anchorPath: recommendation.anchorPath,
        lookId: lookId,
        position: position,
      ),
    );
    track(StylzEvent.recommendationClick, page: page, productUrl: path, data: {
      'sourceFeature': recommendation.source.wireName,
      'recommendationId': recommendation.id,
      if (recommendation.anchorPath != null) 'anchorProductPath': recommendation.anchorPath,
      if (lookId != null) 'lookId': lookId,
      if (position != null) 'position': position,
      if (product.id != null) 'productId': product.id,
    });
  }

  /// Credits a feature that was used on a product, such as its score or a try-on, with a later order.
  void featureUsed(StylzEvent feature, String productUrl) {
    final path = productPathFrom(productUrl);
    if (path != null) _attribution.touch(path, StylzTouch.featureUsed(feature.wireName));
  }

  /// Call when the shopper adds a product to the bag with one of the partner app's own buttons. The SDK's
  /// buttons record it themselves.
  void addedToBag(
    StylzProduct product, {
    int quantity = 1,
    String? variantId,
    StylzPage page = StylzPage.product,
  }) {
    final path = productPathFrom(product.productUrl);
    track(StylzEvent.cartAdd, page: page, productUrl: path, data: {
      'quantity': quantity,
      'currency': product.currency ?? '',
      if (product.price case final price?) ...{
        'price': price,
        'priceCents': (price * 100).round(),
      },
      if (product.title != null) 'title': product.title,
      if (variantId != null) 'variantId': variantId,
      if (product.id != null) 'productId': product.id,
      if (path != null) ...?_attribution.forProduct(path),
    });
  }

  /// Call with the link that opened the app, so orders are credited to its campaign.
  void openedFromLink(Uri link) => _onceRestored(() => _attribution.openedFrom(link));

  /// Call once an order is confirmed, with the number the shopper sees. An order that can't be sent is tried a few
  /// more times, then again the next time the app starts. Reporting the same order twice counts once.
  void orderPlaced(String orderNumber) => _onceRestored(() => _queueOrder(orderNumber));

  void _onceRestored(void Function() action) => _restored ? action() : _early.add(action);

  void _queueOrder(String orderNumber) {
    if (_isOff() || orderNumber.trim().isEmpty) return;
    final looks = _attribution.looksForOrder();
    final source = _attribution.source;
    _pendingOrders = [
      ..._pendingOrders.where((order) => order['orderNumber'] != orderNumber.trim()),
      {
        'orderNumber': orderNumber.trim(),
        if (looks.isNotEmpty) 'looks': looks,
        if (source.isNotEmpty) 'attribution': source,
      },
    ];
    if (_pendingOrders.length > _maxPendingOrders) _pendingOrders.removeAt(0);
    _storage.write('orders', jsonEncode(_pendingOrders));
    sendPendingOrders();
  }

  Future<void> sendPendingOrders() async {
    if (_sendingOrders) return;
    _sendingOrders = true;
    var tries = 0;
    try {
      while (_isOn() && _trackingId != null && _pendingOrders.isNotEmpty) {
        final order = _pendingOrders.first;
        try {
          await _api.recordOrder({'trackingId': _trackingId, ...order});
        } on StylzException catch (error) {
          if (error.kind != StylzErrorKind.invalid) {
            if (tries == _orderRetries.length) return;
            await Future<void>.delayed(error.retryAfter ?? _orderRetries[tries++]);
            continue;
          }
        }
        tries = 0;
        _pendingOrders.remove(order);
        await _storage.write('orders', jsonEncode(_pendingOrders));
      }
    } finally {
      _sendingOrders = false;
    }
  }

  Future<void> _send(Json event) async {
    try {
      await _api.recordEvent(event);
    } catch (_) {
      return;
    }
  }

  static String _randomId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0F) | 0x40;
    bytes[8] = (bytes[8] & 0x3F) | 0x80;
    final hex = bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
