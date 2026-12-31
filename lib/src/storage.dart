import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the SDK keeps what it remembers between launches. Reads and writes never throw.
abstract class StylzStorage {
  Future<String?> read(String key);

  /// Saves [value], or removes the key when it's null.
  Future<void> write(String key, String? value);

  /// Like [read], from the platform's encrypted storage.
  Future<String?> readSecret(String key);

  /// Like [write], to the platform's encrypted storage.
  Future<void> writeSecret(String key, String? value);
}

/// Keeps everything in memory, for demo mode and tests.
class StylzMemoryStorage implements StylzStorage {
  final Map<String, String> values = {};
  final Map<String, String> secrets = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async =>
      value == null ? values.remove(key) : values[key] = value;

  @override
  Future<String?> readSecret(String key) async => secrets[key];

  @override
  Future<void> writeSecret(String key, String? value) async =>
      value == null ? secrets.remove(key) : secrets[key] = value;
}

class StylzDeviceStorage implements StylzStorage {
  static const _prefix = 'stylz_sense.';

  static const _secure = FlutterSecureStorage(
    aOptions: _AndroidOptions(),
    iOptions: IOSOptions(
      accountName: 'stylz_sense',
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) =>
      _quietly(() async => (await SharedPreferences.getInstance()).getString('$_prefix$key'));

  @override
  Future<void> write(String key, String? value) => _quietly(() async {
        final preferences = await SharedPreferences.getInstance();
        await (value == null
            ? preferences.remove('$_prefix$key')
            : preferences.setString('$_prefix$key', value));
      });

  @override
  Future<String?> readSecret(String key) => _quietly(() => _secure.read(key: '$_prefix$key'));

  @override
  Future<void> writeSecret(String key, String? value) =>
      _quietly(() => _secure.write(key: '$_prefix$key', value: value));

  static Future<T?> _quietly<T>(Future<T?> Function() action) async {
    try {
      return await action();
    } catch (error) {
      debugPrint('stylz_sense: device storage failed: $error');
      return null;
    }
  }
}

/// Keeps the SDK's tokens apart from the partner app's own secure storage.
///
/// `storageNamespace` exists only from flutter_secure_storage 10.1, so it's added here rather than through the
/// constructor. Version 9 ignores it. Its nearest option, `sharedPreferencesName`, must not be used: version 9
/// keeps applying it to every later call, so the partner app could no longer read its own values.
class _AndroidOptions extends AndroidOptions {
  const _AndroidOptions();

  @override
  Map<String, String> toMap() => {...super.toMap(), 'storageNamespace': 'stylz_sense'};
}
