import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'api/api.dart';
import 'api/tokens.dart';
import 'api/transport.dart';
import 'config.dart';
import 'demo/demo_photos.dart';
import 'demo/demo_server.dart';
import 'events/events.dart';
import 'models.dart';
import 'photos.dart';
import 'scores.dart';
import 'session.dart';
import 'storage.dart';
import 'theme.dart';
import 'try_ons.dart';

/// Which server the SDK talks to.
class StylzEnvironment {
  /// Any other server, such as `http://localhost:3100/v1`. The partner key is added to the end.
  const StylzEnvironment.custom(this.baseUrl);

  static const production = StylzEnvironment.custom('https://sense.stylz.in/v1');
  static const staging = StylzEnvironment.custom('https://sense-staging.stylz.in/v1');

  final String baseUrl;
}

/// What the SDK asks the partner app to do. The contexts it's given are above the SDK's own screens and theme, so
/// sheets and pages opened from them have the partner app's look.
class StylzHost {
  const StylzHost({
    required this.openProduct,
    required this.openLink,
    this.addToBag,
    this.openSupport,
    this.signIn,
    this.onError,
  });

  /// Opens the partner app's own page for a product.
  final void Function(BuildContext context, StylzProduct product) openProduct;

  /// Opens a web page, such as the terms or privacy policy.
  final void Function(BuildContext context, Uri link) openLink;

  /// Adds a product to the bag, asking for a size if needed, and returns true once it's added. Without it, the
  /// SDK shows no "Add to bag" buttons.
  final Future<bool> Function(BuildContext context, StylzProduct product)? addToBag;

  /// Opens the partner's support. Without it, the support link from the partner's settings is used.
  final void Function(BuildContext context)? openSupport;

  /// Returns a token from the partner's backend for the shopper, opening the partner app's own login first when
  /// needed, so they skip the SDK's phone step. Called only when they open something that needs an account, and may
  /// take as long as the login does.
  ///
  /// Return null when they choose not to log in. If it throws, or the token isn't accepted, the SDK asks for their
  /// phone number instead.
  final Future<String?> Function(BuildContext context)? signIn;

  /// Told about errors the SDK caught, for the partner app's own crash reporting.
  final void Function(Object error, StackTrace stackTrace)? onError;

  StylzHost get _outsideSdkTheme {
    BuildContext outside(BuildContext context) => Navigator.maybeOf(context)?.context ?? context;
    final addToBag = this.addToBag;
    final openSupport = this.openSupport;
    final signIn = this.signIn;
    return StylzHost(
      openProduct: (context, product) => openProduct(outside(context), product),
      openLink: (context, link) => openLink(outside(context), link),
      addToBag: addToBag == null ? null : (context, product) => addToBag(outside(context), product),
      openSupport: openSupport == null ? null : (context) => openSupport(outside(context)),
      signIn: signIn == null ? null : (context) => signIn(outside(context)),
      onError: onError,
    );
  }
}

/// The SDK. Create one when the app starts and put it in a `StylzSenseScope` above the app's screens.
///
/// It notifies its listeners when it turns on.
class StylzSense extends ChangeNotifier {
  StylzSense({
    required String partnerKey,
    required String appId,
    required StylzHost host,
    StylzEnvironment environment = StylzEnvironment.production,
    this.previewCode,
    this.theme = const StylzThemeOverrides(),
    StylzPhotoPicker? photoPicker,
    StylzStorage? storage,
    http.Client? httpClient,
  })  : host = host._outsideSdkTheme,
        photos = photoPicker ?? StylzDevicePhotoPicker(),
        _storage = storage ?? StylzDeviceStorage() {
    _connect(
      baseUrl: Uri.parse('${environment.baseUrl}/$partnerKey'),
      appId: appId,
      client: httpClient ?? http.Client(),
    );
  }

  /// Runs on sample data inside the app, with no network and nothing kept between launches.
  StylzSense.demo({
    required StylzHost host,
    this.theme = const StylzThemeOverrides(),
    StylzDemoServer? server,
    StylzPhotoPicker? photoPicker,
    StylzStorage? storage,
  })  : host = host._outsideSdkTheme,
        previewCode = null,
        photos = photoPicker ?? StylzDemoPhotoPicker(),
        _storage = storage ?? StylzMemoryStorage() {
    final demo = server ?? StylzDemoServer();
    _demoImage = demo.imageFor;
    _connect(baseUrl: Uri.parse('https://demo.invalid/v1/demo'), appId: 'demo', client: demo);
  }

  final StylzHost host;
  final String? previewCode;
  final StylzThemeOverrides theme;

  /// Takes or chooses a photo.
  final StylzPhotoPicker photos;

  final StylzStorage _storage;
  ImageProvider? Function(String url)? _demoImage;
  late final StylzTokens _tokens;

  late final StylzApi api;
  late final StylzSession session;
  late final StylzScores scores;
  late final StylzEvents events;
  late final StylzTryOns tryOns;

  StylzConfig? _config;
  Future<void>? _starting;
  bool _disposed = false;

  /// The partner's settings, or null until they have loaded.
  StylzConfig? get config => _config;

  /// False until the partner's settings have loaded, and for good when they can't be or the SDK is switched off.
  bool get isOn => _config?.enabled ?? false;

  bool has(StylzFeature feature) => _config?.has(feature) ?? false;

  /// Loads the partner's settings and the signed-in shopper. `StylzSenseScope` calls this. It never throws, and
  /// calling it again does nothing unless loading failed.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    try {
      final firstLaunch = await events.restore();
      // iOS keeps the keychain when an app is deleted, so a new install would find the last shopper signed in.
      if (firstLaunch) await _tokens.forget();
      await _tokens.restore();
      await scores.restore();
      _config = await api.config(previewCode: previewCode);
    } catch (error, stackTrace) {
      _starting = null;
      report(error, stackTrace);
      return;
    }
    events.sendEarlyEvents();
    if (_disposed || !isOn) return;
    notifyListeners();
    unawaited(events.sendPendingOrders());
  }

  final Map<String?, StylzTheme> _themes = {};

  /// The partner's look, falling back to [appFont] where its fonts aren't bundled.
  StylzTheme themeWith({String? appFont}) =>
      _themes[appFont] ??= StylzTheme.resolve(_config?.brand, theme, appFont: appFont);

  /// Runs [action], keeping any error it throws away from the partner app.
  void guard(void Function() action) {
    try {
      action();
    } catch (error, stackTrace) {
      report(error, stackTrace);
    }
  }

  /// Passes a caught error to the partner app's [StylzHost.onError].
  void report(Object error, StackTrace stackTrace) {
    debugPrint('stylz_sense: $error');
    try {
      host.onError?.call(error, stackTrace);
    } catch (_) {
      debugPrint('stylz_sense: onError itself failed');
    }
  }

  /// The image at [url], including demo mode's drawn ones. `StylzImage` is usually the better choice.
  ImageProvider imageProvider(String url) => _demoImage?.call(url) ?? NetworkImage(url);

  void _connect({required Uri baseUrl, required String appId, required http.Client client}) {
    final transport = StylzTransport(baseUrl: baseUrl, appId: appId, client: client);
    _tokens = StylzTokens(transport, _storage);
    api = StylzApi(transport, _tokens);
    events = StylzEvents(
      api,
      _storage,
      isOn: () => isOn,
      isOff: () => _config?.enabled == false,
    );
    scores = StylzScores(api, _tokens, events, _storage);
    tryOns = StylzTryOns(api, _tokens);
    session = StylzSession(
      api,
      _tokens,
      events,
      onlyGender: () => _config?.shopperGender,
      onProfileSaved: scores.clear,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    tryOns.dispose();
    session.dispose();
    scores.dispose();
    _tokens.dispose();
    super.dispose();
  }
}
