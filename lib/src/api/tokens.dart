import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../errors.dart';
import '../json.dart';
import '../storage.dart';
import 'transport.dart';

/// Holds the signed-in shopper's tokens and refreshes them. Notifies when a shopper signs in or out.
class StylzTokens extends ChangeNotifier {
  StylzTokens(this._transport, this._storage);

  static const _key = 'session';

  final StylzTransport _transport;
  final StylzStorage _storage;

  String? _token;
  String? _refreshToken;
  Future<void>? _refreshing;

  String? shopperName;
  bool profileComplete = false;

  /// Changes with every sign-in and sign-out, so work started for one shopper is never applied to the next.
  int generation = 0;

  bool get isSignedIn => _token != null;

  Future<void> restore() async {
    final stored = await _storage.readSecret(_key);
    if (stored == null || isSignedIn) return;
    try {
      final json = asJson(jsonDecode(stored));
      _token = json.text('token');
      _refreshToken = json.text('refreshToken');
      shopperName = json.text('name');
      profileComplete = json.flag('profileComplete');
    } on FormatException {
      await _storage.writeSecret(_key, null);
    }
    if (isSignedIn) notifyListeners();
  }

  Future<void> forget() => _storage.writeSecret(_key, null);

  Future<void> signIn({required String token, String? refreshToken, String? name}) {
    _token = token;
    _refreshToken = refreshToken;
    shopperName = name;
    profileComplete = false;
    _changed();
    return save();
  }

  Future<void> signOut() async {
    if (!isSignedIn) return;
    _token = null;
    _refreshToken = null;
    shopperName = null;
    profileComplete = false;
    _changed();
    await forget();
  }

  Future<void> save() => _storage.writeSecret(
        _key,
        jsonEncode({
          'token': _token,
          'refreshToken': _refreshToken,
          'name': shopperName,
          'profileComplete': profileComplete,
        }),
      );

  /// Runs [request] with the shopper's token. A 401 refreshes the token and tries once more; if that is refused
  /// too, the shopper is signed out.
  ///
  /// With [optional], a request that can't be made as the shopper is made without a token.
  Future<T> run<T>(Future<T> Function(String? token) request, {bool optional = false}) async {
    final shopper = generation;
    if (!isSignedIn) {
      if (optional) return request(null);
      throw StylzException.signInNeeded;
    }
    try {
      if (_expired(_token!)) await _refresh(_token!);
      final used = _currentFor(shopper);
      try {
        return await request(used);
      } on StylzException catch (error) {
        if (error.status != 401) rethrow;
        await _refresh(used);
        return await request(_currentFor(shopper));
      }
    } on StylzException catch (error) {
      if (error.kind != StylzErrorKind.signInNeeded) rethrow;
      if (generation == shopper) await signOut();
      if (optional) return request(null);
      throw StylzException.signInNeeded;
    }
  }

  String _currentFor(int shopper) {
    if (generation != shopper || _token == null) throw StylzException.signInNeeded;
    return _token!;
  }

  Future<void> _refresh(String used) async {
    if (used != _token) return;
    final refreshing = _refreshing ??= _requestRefresh().whenComplete(() => _refreshing = null);
    return refreshing;
  }

  Future<void> _requestRefresh() async {
    final shopper = generation;
    final refreshToken = _refreshToken;
    if (refreshToken == null) throw StylzException.signInNeeded;
    final Json json;
    try {
      json = await _transport.post('/auth/refresh-token', {'refreshToken': refreshToken});
    } on StylzException catch (error) {
      if (error.status == 400 || error.status == 401) throw StylzException.signInNeeded;
      rethrow;
    }
    final token = json.text('token');
    if (token == null) throw StylzException.signInNeeded;
    if (generation != shopper) return;
    _token = token;
    _refreshToken = json.text('refreshToken') ?? refreshToken;
    await save();
  }

  void _changed() {
    generation++;
    notifyListeners();
  }

  static bool _expired(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return false;
    try {
      final payload =
          asJson(jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))));
      final expires = payload.number('exp');
      if (expires == null) return false;
      final now = DateTime.now().add(const Duration(minutes: 1));
      return expires * 1000 <= now.millisecondsSinceEpoch;
    } on FormatException {
      return false;
    }
  }
}
