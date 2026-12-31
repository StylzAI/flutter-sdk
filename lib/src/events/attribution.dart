import 'dart:convert';

import '../json.dart';
import '../models.dart';
import '../storage.dart';
import 'product_path.dart';

const _maxResultPaths = 100;
const _maxLookPaths = 12;

({List<String> paths, List<String> ids}) productPathsAndIds(
  Iterable<StylzProduct> items, {
  int limit = _maxResultPaths,
  String? exclude,
}) {
  final paths = <String>[];
  final ids = <String>[];
  for (final item in items) {
    final path = productPathFrom(item.productUrl);
    if (path == null || path == exclude || paths.contains(path)) continue;
    paths.add(path);
    if (item.id case final id?) ids.add(id);
    if (paths.length >= limit) break;
  }
  return (paths: paths, ids: ids);
}

/// An outfit the shopper was shown, so an order for two or more of its products can be credited to it.
class StylzLook {
  StylzLook._(this.paths, this.ids, this.title) : id = _hash(paths);

  /// Null when the outfit has fewer than two products.
  static StylzLook? of(Iterable<StylzProduct> items, {String? anchorPath, String? title}) {
    final found = productPathsAndIds(items, limit: _maxLookPaths);
    final paths = [
      if (anchorPath != null && !found.paths.contains(anchorPath)) anchorPath,
      ...found.paths,
    ].take(_maxLookPaths).toList();
    return paths.length < 2 ? null : StylzLook._(paths, found.ids, title);
  }

  /// Every outfit in [results]: one per category when grouped, otherwise each item with the anchor product.
  static List<StylzLook> allIn(StylzResults results, {String? anchorPath}) {
    final looks = results.grouped
        ? [
            for (final category in results.categories)
              if (category.items.isNotEmpty)
                of(category.items, anchorPath: anchorPath, title: category.title),
          ]
        : anchorPath == null
            ? [of(results.items)]
            : [
                for (final item in results.items) of([item], anchorPath: anchorPath)
              ];
    return looks.whereType<StylzLook>().toList();
  }

  final String id;
  final List<String> paths;
  final List<String> ids;
  final String? title;

  Json toEventJson() => {
        'lookId': id,
        'productPaths': paths,
        'productIds': ids,
        'itemCount': paths.length,
        'type': title,
      };

  static String _hash(List<String> paths) {
    var hash = 5381;
    for (final unit in ([...paths]..sort()).join('\n').codeUnits) {
      hash = (((hash << 5) + hash) ^ unit).toSigned(32);
    }
    return hash.toUnsigned(32).toRadixString(16);
  }
}

/// Why a product counts as recommended, in the web script's stored shape.
class StylzTouch {
  const StylzTouch.click({
    required this.feature,
    this.recommendationId,
    this.anchorPath,
    this.lookId,
    this.position,
  })  : type = 'direct',
        reason = 'recommendation_click';

  const StylzTouch.impression({
    required this.feature,
    this.recommendationId,
    this.anchorPath,
    this.lookId,
  })  : type = 'influenced',
        reason = 'recommendation_impression',
        position = null;

  const StylzTouch.featureUsed(this.feature)
      : type = 'direct',
        reason = 'feature_used',
        recommendationId = null,
        anchorPath = null,
        lookId = null,
        position = null;

  final String type;
  final String reason;
  final String feature;
  final String? recommendationId;
  final String? anchorPath;
  final String? lookId;
  final int? position;

  Json toJson(int at) => {
        't': type,
        'r': reason,
        'f': feature,
        'at': at,
        if (recommendationId != null) 'rid': recommendationId,
        if (anchorPath != null) 'a': anchorPath,
        if (lookId != null) 'l': lookId,
        if (position != null) 'p': position,
      };
}

/// What led the shopper to each product, kept for a week, plus the looks shown and where they came from.
class StylzAttribution {
  StylzAttribution(this._storage);

  static const _touchLifetime = Duration(days: 7);
  static const _maxTouchedProducts = 50;
  static const _maxTouchesPerProduct = 5;
  static const _maxLooks = 8;
  static const _maxLooksLength = 2000;
  static const _utmKeys = ['utm_source', 'utm_medium', 'utm_campaign', 'utm_content', 'utm_term'];
  static const _sourceKeys = [..._utmKeys, 'click_id_type', 'referrer', 'landing_path'];
  static const _clickIds = ['gclid', 'fbclid', 'ttclid', 'msclkid'];
  static const _partnerKeys = ['stylz_click_id', 'stylz_session_id', 'stylz_user_id'];

  final StylzStorage _storage;
  Json _touches = {};
  List<Json> _looks = [];
  Json _source = {};

  /// The campaign that last brought the shopper to the app.
  Json get source => {..._source};

  Future<void> restore() async {
    _touches = {...await _readMap('touches'), ..._touches};
    _source = {...await _readMap('source'), ..._source};
    _looks = [
      ..._looks,
      ...asJson({'looks': await _read('looks')}).list('looks', (look) => look)
    ];
  }

  void touch(String productPath, StylzTouch touch) => touchAll({productPath: touch});

  void touchAll(Map<String, StylzTouch> touches) {
    if (touches.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    touches.forEach((path, touch) {
      final added = touch.toJson(now);
      final kept = _touchesFor(path).where((old) => _identity(old) != _identity(added));
      _touches[path] = {
        'at': now,
        'touches': ([added, ...kept]..sort(_byStrength)).take(_maxTouchesPerProduct).toList(),
      };
    });
    final oldest = now - _touchLifetime.inMilliseconds;
    final recent = _touches.entries
        .where((entry) => (asJson(entry.value).number('at') ?? 0) >= oldest)
        .toList()
      ..sort((a, b) => asJson(b.value).number('at')!.compareTo(asJson(a.value).number('at')!));
    _touches = Map.fromEntries(recent.take(_maxTouchedProducts));
    _write('touches', _touches);
  }

  /// What to record when [productPath] is added to the bag, or null when nothing here led to it.
  Json? forProduct(String productPath) {
    final oldest = DateTime.now().millisecondsSinceEpoch - _touchLifetime.inMilliseconds;
    final touches = _touchesFor(productPath)
        .where((touch) => (touch.number('at') ?? 0) >= oldest)
        .toList()
      ..sort(_byStrength);
    if (touches.isEmpty) return null;
    return {
      'isRecommended': touches.any((touch) => touch['r'] != 'feature_used'),
      'attribution': {
        ..._summary(touches.first),
        'attributionSource': 'live',
        'touches': [
          for (final touch in touches)
            {
              ..._summary(touch),
              'at': DateTime.fromMillisecondsSinceEpoch(touch.whole('at')!, isUtc: true)
                  .toIso8601String(),
            },
        ],
      },
    };
  }

  void rememberLooks(List<StylzLook> looks, String feature) {
    if (looks.isEmpty) return;
    for (final look in looks) {
      _looks.removeWhere((stored) => stored['id'] == look.id);
      _looks.insert(0, {
        'id': look.id,
        'f': feature,
        'p': look.paths,
        't': DateTime.now().millisecondsSinceEpoch,
      });
    }
    _looks = _looks.take(_maxLooks).toList();
    _write('looks', _looks);
  }

  /// The looks to send with an order, newest first and no longer than a Shopify cart allows on the web.
  List<Json> looksForOrder() {
    final looks = [
      for (final look in _looks) {'id': look['id'], 'f': look['f'], 'p': look['p']},
    ];
    while (looks.isNotEmpty && jsonEncode(looks).length > _maxLooksLength) {
      looks.removeLast();
    }
    return looks;
  }

  /// Remembers the campaign in a link that opened the app.
  void openedFrom(Uri link) {
    final query = link.queryParameters;
    final campaign = <String, dynamic>{
      for (final key in _utmKeys)
        if (query[key]?.trim().toLowerCase() case final value? when value.isNotEmpty)
          key: value.length > 100 ? value.substring(0, 100) : value,
    };
    for (final id in _clickIds) {
      if (query[id]?.isNotEmpty ?? false) {
        campaign['click_id_type'] = id;
        break;
      }
    }
    final partner = {
      for (final key in _partnerKeys)
        if (query[key]?.trim() case final value? when value.isNotEmpty) key: value,
    };
    if (campaign.isEmpty && partner.isEmpty) return;
    if (campaign.isNotEmpty) {
      _source.removeWhere((key, _) => _sourceKeys.contains(key));
      campaign['landing_path'] = link.path.isEmpty ? '/' : link.path;
    }
    _source = {..._source, ...partner, ...campaign};
    _write('source', _source);
  }

  List<Json> _touchesFor(String path) =>
      asJson(_touches[path]).list('touches', (touch) => touch).toList();

  static String _identity(Json touch) => '${touch['r']}|${touch['f']}|${touch['rid'] ?? ''}';

  static int _byStrength(Json a, Json b) {
    int rank(Json touch) => switch (touch['r']) {
          'recommendation_click' => 0,
          'feature_used' => 1,
          _ => 2,
        };
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : (b.number('at') ?? 0).compareTo(a.number('at') ?? 0);
  }

  static Json _summary(Json touch) => {
        'attributionType': touch['t'],
        'attributionReason': touch['r'],
        if (touch.text('f') case final feature?) 'sourceFeature': feature,
        if (touch.text('rid') case final id?) 'recommendationId': id,
        if (touch.text('a') case final path?) 'anchorProductPath': path,
        if (touch.text('l') case final id?) 'lookId': id,
        if (touch.whole('p') case final position?) 'position': position,
      };

  Future<Object?> _read(String key) async {
    final stored = await _storage.read(key);
    if (stored == null) return null;
    try {
      return jsonDecode(stored);
    } on FormatException {
      return null;
    }
  }

  Future<Json> _readMap(String key) async => asJson(await _read(key));

  void _write(String key, Object value) => _storage.write(key, jsonEncode(value));
}
