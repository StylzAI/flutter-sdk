import 'api/api.dart';
import 'api/tokens.dart';
import 'models.dart';

/// A try-on being made. [picture] is its address, or null when the shopper signed out before it was ready.
class StylzTryOnRun {
  const StylzTryOnRun(this.photo, this.picture);

  final StylzTryOnPhoto photo;
  final Future<String?> picture;
}

/// Makes try-ons, and keeps one going after the shopper leaves its screen, so opening the product again shows the
/// same one instead of starting another.
class StylzTryOns {
  StylzTryOns(this._api, this._tokens);

  final StylzApi _api;
  final StylzTokens _tokens;
  final Map<(int, String?), StylzTryOnRun> _running = {};
  bool _disposed = false;

  StylzTryOnRun? running(StylzProduct product) => _running[_key(product)];

  StylzTryOnRun start(StylzTryOnPhoto photo, StylzProduct product) {
    final key = _key(product);
    final shopper = _tokens.generation;
    final run = StylzTryOnRun(
      photo,
      _api.tryOn(
        photoId: photo.id,
        product: product,
        keepWaiting: () => !_disposed && shopper == _tokens.generation,
      ),
    );
    _running[key] = run;
    run.picture.whenComplete(() => _running.remove(key)).ignore();
    return run;
  }

  (int, String?) _key(StylzProduct product) => (_tokens.generation, product.imageUrl);

  void dispose() => _disposed = true;
}
