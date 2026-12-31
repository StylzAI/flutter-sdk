import 'dart:convert';

import '../config.dart';
import '../errors.dart';
import '../json.dart';
import '../models.dart';
import '../photos.dart';
import 'tokens.dart';
import 'transport.dart';

/// Every endpoint of the partner API. Each call throws [StylzException] and nothing else.
///
/// Prefer `StylzSession` for signing in and the style profile, and `StylzScores` for scores: they keep the
/// SDK's state in step.
class StylzApi {
  StylzApi(this._transport, this._tokens);

  final StylzTransport _transport;
  final StylzTokens _tokens;

  Future<StylzConfig> config({String? previewCode}) async =>
      StylzConfig.fromJson(await _transport.get(
        '/config',
        query: previewCode == null ? null : {'preview': previewCode},
      ));

  /// Texts a code to a 10-digit Indian mobile number. Returns the temporary token for [verifyOtp].
  Future<String> requestOtp(String mobileNumber) async {
    final json = await _transport.post('/auth/request-otp', {'mobileNumber': mobileNumber});
    final token = json.text('token');
    if (token == null) {
      throw const StylzException(
          StylzErrorKind.server, "We couldn't send the code. Please try again.");
    }
    return token;
  }

  Future<StylzSignIn> verifyOtp({required String token, required String otp}) async =>
      StylzSignIn.fromJson(await _transport.post('/auth/verify-otp', {'token': token, 'otp': otp}));

  /// Signs in with a token signed by the partner's own backend.
  Future<StylzSignIn> partnerSignIn(String token) async =>
      StylzSignIn.fromJson(await _transport.post('/auth/partner-login', {'token': token}));

  Future<void> deleteAccount() => _post('/auth/delete-account');

  Future<StylzProfile> profile() async => StylzProfile.fromJson(await _post('/onboarding/status'));

  Future<void> saveGender(StylzGender gender) =>
      _post('/onboarding/basic-profile', body: {'gender': gender.wireName});

  /// The body shapes for the shopper's saved gender.
  Future<List<StylzBodyShape>> bodyShapes() async =>
      (await _post('/onboarding/master-data')).list('bodyShapes', StylzBodyShape.fromJson);

  Future<void> saveBodyShape(StylzGender gender, String bodyShapeId) => _post(
        '/onboarding/user-info',
        body: {'gender': gender.wireName, 'bodyShape': bodyShapeId},
      );

  Future<void> saveFacePhoto(StylzPhoto photo) => _form('/onboarding/face-data', photo: photo);

  Future<StylzOutfitScore> scoreOutfit(StylzProduct product) async => StylzOutfitScore.fromJson(
        await _post('/auth/score-outfit', body: _product(product), timeout: StylzTransport.slow),
      );

  /// Outfits built around [product].
  Future<StylzResults> completeLook(StylzProduct product, {int? maxCombinations}) async =>
      StylzResults.fromJson(await _post(
        '/auth/complete-look',
        body: {
          ..._product(product),
          if (maxCombinations != null) 'maxCombinations': maxCombinations,
        },
        optional: true,
        timeout: StylzTransport.slow,
      ));

  Future<StylzResults> similar(String productUrl, {int? maxItems}) async =>
      StylzResults.fromJson(await _post(
        '/auth/similar',
        body: {'productUrl': productUrl, if (maxItems != null) 'maxItems': maxItems},
        optional: true,
        timeout: StylzTransport.slow,
      ));

  Future<StylzResults> forYou() async =>
      StylzResults.fromJson(await _post('/auth/for-you', timeout: StylzTransport.slow));

  /// Finds products from the shopper's own words.
  Future<StylzResults> describeTheLook(String searchText) async =>
      StylzResults.fromJson(await _form(
        '/auth/style-search',
        fields: {'mode': 'describe', 'searchText': searchText},
        optional: true,
      ));

  /// Finds products like the ones in a photo.
  Future<StylzResults> shopTheLook(StylzPhoto photo) async => StylzResults.fromJson(
        await _form('/auth/style-search', fields: {'mode': 'similar'}, photo: photo),
      );

  /// Finds the garments in a photo, for the shopper to choose the one to build on.
  Future<StylzLookSearch> completeLookFromPhoto(StylzPhoto photo) async => StylzLookSearch.fromJson(
        await _form('/auth/style-search', fields: {'mode': 'complete'}, photo: photo),
      );

  /// Outfits around the garment chosen from [completeLookFromPhoto].
  Future<StylzResults> completeLookForGarment(StylzGarment garment, {String? photoUrl}) async {
    final search = StylzLookSearch.fromJson(await _form('/auth/style-search', fields: {
      'mode': 'complete',
      'selectedItem': jsonEncode(garment.segment),
      if (photoUrl != null) 'queryImageUrl': photoUrl,
    }));
    return search.results ?? StylzResults.fromJson(const {});
  }

  Future<bool> tryOnAvailable() async =>
      (await _post('/try-on-available', optional: true)).flag('available');

  /// The shopper's own photos, last used first.
  Future<List<StylzTryOnPhoto>> tryOnPhotos() async =>
      (await _post('/auth/try-on-images')).list('images', StylzTryOnPhoto.fromJson);

  Future<StylzTryOnPhoto> uploadTryOnPhoto(StylzPhoto photo) async {
    final uploaded = StylzTryOnPhoto.fromJson(await _form('/auth/try-on-upload', photo: photo));
    if (uploaded == null) {
      throw const StylzException(
          StylzErrorKind.server, "We couldn't save that photo. Please try again.");
    }
    return uploaded;
  }

  Future<void> deleteTryOnPhoto(String photoId) =>
      _post('/auth/try-on-delete-image', body: {'imageId': photoId});

  Future<StylzTryOn> startTryOn({required String photoId, required StylzProduct product}) async =>
      StylzTryOn.fromJson(await _post(
        '/auth/try-on',
        body: {
          'imageId': photoId,
          'garmentImageUrl': product.imageUrl,
          'productUrl': product.productUrl,
        },
        timeout: StylzTransport.slow,
      ));

  Future<StylzTryOn> tryOnStatus(String requestId) async => StylzTryOn.fromJson(
        await _post('/auth/try-on-status', body: {'requestId': requestId}),
        requestId: requestId,
      );

  /// Starts a try-on and waits for the picture. Returns its address, or null once [keepWaiting] returns false.
  Future<String?> tryOn({
    required String photoId,
    required StylzProduct product,
    bool Function()? keepWaiting,
  }) async {
    const failed =
        StylzException(StylzErrorKind.server, "We couldn't finish your try-on. Please try again.");
    var tryOn = await startTryOn(photoId: photoId, product: product);
    var wait = const Duration(seconds: 2);
    for (var poll = 0; tryOn.running && poll < 60; poll++) {
      await Future<void>.delayed(wait);
      if (keepWaiting?.call() == false) return null;
      final requestId = tryOn.requestId;
      if (requestId == null) throw failed;
      wait = const Duration(seconds: 2);
      try {
        tryOn = await tryOnStatus(requestId);
      } on StylzException catch (error) {
        final temporary =
            error.kind == StylzErrorKind.connection || error.kind == StylzErrorKind.tooManyRequests;
        if (!temporary) rethrow;
        wait = error.retryAfter ?? wait;
      }
    }
    return tryOn.imageUrl ?? (throw failed);
  }

  /// The picture from the last time the shopper tried [product] on, or null.
  Future<String?> lastTryOn(StylzProduct product) async => (await _post('/auth/try-on-last', body: {
        'garmentImageUrl': product.imageUrl,
        'productUrl': product.productUrl,
      }))
          .text('imageUrl');

  Future<StylzTryOnHistory> tryOnHistory({int pageNumber = 1}) async => StylzTryOnHistory.fromJson(
        await _post('/auth/try-on-history', body: {'pageNumber': pageNumber}),
      );

  /// Use `StylzEvents` instead, which adds what the dashboard needs.
  Future<void> recordEvent(Json event) => _post('/r', body: event, optional: true);

  /// Use `StylzEvents.orderPlaced` instead, which adds what the dashboard needs.
  Future<void> recordOrder(Json order) => _post('/orders', body: order, optional: true);

  Future<Json> _post(
    String path, {
    Json body = const {},
    bool optional = false,
    Duration timeout = StylzTransport.quick,
  }) =>
      _tokens.run(
        (token) => _transport.post(
          path,
          {...body, if (token != null) 'token': token},
          timeout: timeout,
        ),
        optional: optional,
      );

  Future<Json> _form(
    String path, {
    Map<String, String> fields = const {},
    StylzPhoto? photo,
    bool optional = false,
  }) =>
      _tokens.run(
        (token) => _transport.postForm(
          path,
          {...fields, if (token != null) 'token': token},
          photo: photo,
        ),
        optional: optional,
      );

  static Json _product(StylzProduct product) => {
        'imageUrl': product.imageUrl,
        'productUrl': product.productUrl,
        if (product.title != null) 'title': product.title,
      };
}
