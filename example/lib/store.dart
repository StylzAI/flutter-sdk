import 'package:flutter/widgets.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'catalogue.dart';

class BagItem {
  BagItem(this.product, this.size);

  final Product product;
  final String size;
  int quantity = 1;

  num get total => (product.price ?? 0) * quantity;
}

/// The shopper, their bag and their orders. A real store would keep these on its server.
class Store extends ChangeNotifier {
  static const sampleShopper = 'Asha Menon';

  String? shopperName;
  final List<BagItem> bag = [];
  bool stylingOn = true;
  bool tokensWork = true;

  bool get isSignedIn => shopperName != null;
  int get bagCount => bag.fold(0, (count, item) => count + item.quantity);
  num get bagTotal => bag.fold(0, (total, item) => total + item.total);

  /// The store's own record of a product the SDK found.
  Product productFor(StylzProduct product) {
    final path = Uri.parse(product.productUrl).path;
    for (final own in catalogue) {
      if (Uri.parse(own.url).path == path) return own;
    }
    return Product.fromStylz(product);
  }

  void addToBag(Product product, String size) {
    for (final item in bag) {
      if (item.product.url == product.url && item.size == size) {
        return changeQuantity(item, item.quantity + 1);
      }
    }
    bag.add(BagItem(product, size));
    notifyListeners();
  }

  void changeQuantity(BagItem item, int quantity) {
    item.quantity = quantity;
    if (quantity == 0) bag.remove(item);
    notifyListeners();
  }

  /// Returns the order number.
  String placeOrder() {
    bag.clear();
    notifyListeners();
    return 'JL-${DateTime.now().millisecondsSinceEpoch ~/ 1000}';
  }

  void signIn() {
    shopperName = sampleShopper;
    notifyListeners();
  }

  void signOut() {
    shopperName = null;
    notifyListeners();
  }

  /// Tells the SDK who is signed in. A real store gets this from its own backend, which signs it for the shopper.
  Future<String> stylingToken() async {
    if (!tokensWork) throw StateError('Sign-in tokens are turned off in SDK settings');
    return 'sample-token';
  }

  void switchTokens(bool work) {
    tokensWork = work;
    notifyListeners();
  }

  void switchStyling(bool on) {
    stylingOn = on;
    notifyListeners();
  }
}

class StoreScope extends InheritedNotifier<Store> {
  const StoreScope({super.key, required Store store, required super.child})
      : super(notifier: store);

  static Store of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  static Store read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
