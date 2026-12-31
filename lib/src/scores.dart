import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'api/api.dart';
import 'api/tokens.dart';
import 'errors.dart';
import 'events/event_names.dart';
import 'events/events.dart';
import 'events/product_path.dart';
import 'json.dart';
import 'models.dart';
import 'storage.dart';

/// The signed-in shopper's outfit scores. Badges listen to it; it empties when the shopper signs out or changes
/// their style profile.
class StylzScores extends ChangeNotifier {
  StylzScores(this._api, this._tokens, this._events, this._storage) {
    _tokens.addListener(_shopperChanged);
  }

  static const _maxScores = 300;

  final StylzApi _api;
  final StylzTokens _tokens;
  final StylzEvents _events;
  final StylzStorage _storage;

  Map<String, int> _overall = {};
  final Map<String, StylzOutfitScore> _full = {};
  final Map<String, Future<StylzOutfitScore>> _loading = {};
  int _version = 0;
  int _shopper = 0;

  Future<void> restore() async {
    try {
      final stored = asJson(jsonDecode(await _storage.read('scores') ?? '{}'));
      _overall = {
        for (final key in stored.keys)
          if (stored.whole(key) case final score?) key: score
      };
    } on FormatException {
      await _storage.write('scores', null);
    }
    notifyListeners();
  }

  /// The score to show on a badge without asking the server, or null when it isn't known yet.
  int? knownScore(StylzProduct product) =>
      _tokens.isSignedIn ? _overall[_key(product)] ?? product.overallScore : null;

  /// The full score, from memory when it has been loaded before.
  Future<StylzOutfitScore> load(StylzProduct product, {StylzPage page = StylzPage.product}) {
    final key = _key(product);
    if (_full[key] case final score?) return SynchronousFuture(score);
    return _loading[key] ??= _load(product, key, page);
  }

  void _shopperChanged() {
    if (_shopper == _tokens.generation) return;
    _shopper = _tokens.generation;
    clear();
  }

  void clear() {
    _version++;
    _overall = {};
    _full.clear();
    _loading.clear();
    _storage.write('scores', null);
    notifyListeners();
  }

  Future<StylzOutfitScore> _load(StylzProduct product, String key, StylzPage page) async {
    final version = _version;
    try {
      final score = await _api.scoreOutfit(product);
      _events.featureUsed(StylzEvent.scoreSuccess, product.productUrl);
      _events.track(
        StylzEvent.scoreSuccess,
        page: page,
        productUrl: product.productUrl,
        data: _metrics(score),
      );
      if (version != _version) return score;
      _full[key] = score;
      if (score.overallScore case final overall?) {
        _overall.remove(key);
        while (_overall.length >= _maxScores) {
          _overall.remove(_overall.keys.first);
        }
        _overall[key] = overall;
        await _storage.write('scores', jsonEncode(_overall));
        notifyListeners();
      }
      return score;
    } on StylzException catch (error) {
      if (error.kind != StylzErrorKind.signInNeeded) {
        _events.track(StylzEvent.scoreFailure, page: page, productUrl: product.productUrl);
      }
      rethrow;
    } finally {
      if (version == _version) _loading.remove(key)?.ignore();
    }
  }

  static String _key(StylzProduct product) =>
      productPathFrom(product.productUrl) ?? product.imageUrl ?? product.productUrl;

  static Json _metrics(StylzOutfitScore score) {
    int? named(RegExp name) {
      for (final component in score.components) {
        for (final metric in component.metrics) {
          if (name.hasMatch(metric.name ?? '')) return metric.score;
        }
      }
      return null;
    }

    final fit = named(RegExp(r'^fit$', caseSensitive: false));
    final colour = named(RegExp(r'^colou?r$', caseSensitive: false));
    return {
      if (score.overallScore != null) 'overallScore': score.overallScore,
      if (fit != null) 'fitScore': fit,
      if (colour != null) 'colorScore': colour,
    };
  }

  @override
  void dispose() {
    _tokens.removeListener(_shopperChanged);
    super.dispose();
  }
}
