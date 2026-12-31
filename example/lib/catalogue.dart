import 'package:stylz_sense/stylz_sense.dart';

/// A product as the store's own app knows it.
class Product {
  const Product({
    required this.url,
    required this.title,
    this.imageUrl,
    this.brand,
    this.price,
    this.category,
    this.sizes = const ['One size'],
  });

  /// From a product the SDK found.
  factory Product.fromStylz(StylzProduct product) {
    final title = product.title ?? 'Product';
    final category = _categoryOf(title);
    return Product(
      url: product.productUrl,
      imageUrl: product.imageUrl,
      title: title,
      brand: product.brand,
      price: product.price,
      category: category,
      sizes: switch (category) {
        'Shoes' => const ['UK 5', 'UK 6', 'UK 7', 'UK 8'],
        'Sarees' || 'Accessories' => const ['One size'],
        _ => const ['S', 'M', 'L', 'XL'],
      },
    );
  }

  /// The product's page on the store's website.
  final String url;
  final String? imageUrl;
  final String title;
  final String? brand;
  final num? price;
  final String? category;
  final List<String> sizes;

  /// What the SDK's widgets and events take.
  StylzProduct get forStylz => StylzProduct(
        productUrl: url,
        imageUrl: imageUrl,
        title: title,
        brand: brand,
        price: price,
        currency: 'INR',
      );
}

/// What the store sells. With a real server, put a few products from your own website here.
final List<Product> catalogue = [
  for (final product in StylzDemoServer.products) Product.fromStylz(product),
];

const _categoryWords = {
  'Kurtas': ['Kurta'],
  'Sarees': ['Saree'],
  'Dresses': ['Dress'],
  'Tops': ['Top', 'Shirt'],
  'Bottoms': ['Palazzo', 'Trousers', 'Skirt'],
  'Jackets': ['Jacket'],
  'Shoes': ['Jutti', 'Mojari'],
  'Accessories': ['Earrings', 'Bag'],
};

final List<String> categories = {
  for (final product in catalogue)
    if (product.category case final category?) category,
}.toList();

String? _categoryOf(String title) {
  for (final MapEntry(key: category, value: words) in _categoryWords.entries) {
    if (words.any(title.endsWith)) return category;
  }
  return null;
}

String rupees(num amount) {
  final digits = amount.round().toString();
  return '₹${digits.replaceAllMapped(RegExp(r'(\d)(?=(\d\d)*\d{3}$)'), (match) => '${match[1]},')}';
}
