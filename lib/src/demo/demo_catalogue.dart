import '../config.dart';
import '../models.dart';

enum DemoGarment {
  top('Tops'),
  shirt('Tops'),
  kurta('Kurtas'),
  dress('Dresses'),
  saree('Sarees'),
  jacket('Jackets'),
  trousers('Bottoms'),
  palazzo('Bottoms'),
  skirt('Bottoms'),
  shoes('Shoes'),
  earrings('Accessories'),
  bag('Accessories');

  const DemoGarment(this.category);

  final String category;
}

enum DemoPattern { plain, stripes, dots, checks }

class DemoProduct {
  const DemoProduct(
    this.title,
    this.brand,
    this.price,
    this.garment,
    this.colour,
    this.score, {
    this.pattern = DemoPattern.plain,
    this.gender = StylzGender.female,
    this.words = '',
  });

  final String title;
  final String brand;
  final int price;
  final DemoGarment garment;
  final int colour;
  final int score;
  final DemoPattern pattern;
  final StylzGender gender;

  /// Occasions and colours a described search finds it by.
  final String words;

  String get handle => title.toLowerCase().replaceAll(RegExp('[^a-z]+'), '-');
  String get productUrl => 'https://demo-store.example/products/$handle';
  String get imageUrl => 'stylz-demo://product/$handle';

  /// Differs a little by body shape, so changing the style profile visibly changes the scores.
  int scoreFor(String? bodyShape) {
    final shift = '$handle$bodyShape'.codeUnits.fold(0, (sum, unit) => sum + unit) % 9 - 4;
    return (score + shift).clamp(0, 100);
  }

  StylzProduct get product => StylzProduct(
        id: 'demo-$handle',
        title: title,
        brand: brand,
        price: price,
        currency: 'INR',
        productUrl: productUrl,
        imageUrl: imageUrl,
      );

  static DemoProduct? find(String? urlOrHandle) {
    final handle = urlOrHandle?.split('/').last.split('?').first;
    for (final product in demoCatalogue) {
      if (product.handle == handle) return product;
    }
    return null;
  }
}

const _male = StylzGender.male;

const demoCatalogue = [
  DemoProduct('Rust Block Print Kurta', 'Neelkamal Studio', 2499, DemoGarment.kurta, 0xFFA4532B, 91,
      pattern: DemoPattern.dots, words: 'haldi festive wedding lunch red orange'),
  DemoProduct('Olive Wrap Top', 'Tarini', 1799, DemoGarment.top, 0xFF6F7340, 88,
      words: 'office work casual green'),
  DemoProduct('Camel Linen Palazzo', 'Tarini', 2199, DemoGarment.palazzo, 0xFFC29A6B, 84,
      words: 'office summer beige brown'),
  DemoProduct(
      'Straight Indigo Trousers', 'Common Thread', 2999, DemoGarment.trousers, 0xFF34466B, 79,
      words: 'casual denim blue'),
  DemoProduct('Tan Leather Jutti', 'Paayal', 1599, DemoGarment.shoes, 0xFFB07A48, 82,
      words: 'festive wedding brown'),
  DemoProduct('Brass Drop Earrings', 'Kesar & Co', 899, DemoGarment.earrings, 0xFFC79A3B, 86,
      words: 'festive party wedding gold'),
  DemoProduct('Teal Tiered Dress', 'Neelkamal Studio', 3499, DemoGarment.dress, 0xFF2F7A78, 76,
      words: 'holiday brunch party blue green'),
  DemoProduct('Marigold Cotton Kurta', 'Sutradhar', 1899, DemoGarment.kurta, 0xFFD9982F, 83,
      words: 'haldi festive yellow'),
  DemoProduct('Maroon Zari Saree', 'Sutradhar', 6499, DemoGarment.saree, 0xFF7A2436, 87,
      words: 'wedding party festive red'),
  DemoProduct('Sage Handloom Saree', 'Kesar & Co', 5299, DemoGarment.saree, 0xFF8DA07C, 85,
      pattern: DemoPattern.stripes, words: 'office festive green pastel'),
  DemoProduct('Mulberry Pleated Skirt', 'Tarini', 2399, DemoGarment.skirt, 0xFF7D4660, 74,
      pattern: DemoPattern.stripes, words: 'party brunch purple pink'),
  DemoProduct('Ivory Gauze Top', 'Common Thread', 1499, DemoGarment.top, 0xFFE9DFC9, 72,
      words: 'summer casual office white'),
  DemoProduct('Clay Quilted Jacket', 'Neelkamal Studio', 4299, DemoGarment.jacket, 0xFFB3694A, 89,
      pattern: DemoPattern.checks, words: 'winter travel orange'),
  DemoProduct('Ochre Slouch Bag', 'Paayal', 2799, DemoGarment.bag, 0xFFBF8A3A, 80,
      words: 'travel work yellow brown'),
  DemoProduct('Midnight Slip Dress', 'Tarini', 3899, DemoGarment.dress, 0xFF252A44, 64,
      words: 'party dinner date blue black'),
  DemoProduct('Olive Mandarin Shirt', 'Common Thread', 1999, DemoGarment.shirt, 0xFF69703F, 90,
      gender: _male, words: 'office casual green'),
  DemoProduct('Rust Festive Kurta', 'Sutradhar', 2699, DemoGarment.kurta, 0xFF9C4A29, 92,
      gender: _male, words: 'haldi festive wedding red orange'),
  DemoProduct('Camel Pleated Trousers', 'Common Thread', 2899, DemoGarment.trousers, 0xFFBE9463, 86,
      gender: _male, words: 'office summer beige brown'),
  DemoProduct('Checked Weekend Shirt', 'Neelkamal Studio', 1799, DemoGarment.shirt, 0xFF8C5A3C, 81,
      gender: _male, pattern: DemoPattern.checks, words: 'casual travel brown'),
  DemoProduct('Teal Bandhgala Jacket', 'Kesar & Co', 6999, DemoGarment.jacket, 0xFF2D6A6B, 84,
      gender: _male, words: 'wedding party festive blue green'),
  DemoProduct(
      'Charcoal Travel Trousers', 'Common Thread', 2599, DemoGarment.trousers, 0xFF46464A, 68,
      gender: _male, words: 'office travel grey black'),
  DemoProduct('Walnut Leather Mojari', 'Paayal', 1899, DemoGarment.shoes, 0xFF6E4526, 88,
      gender: _male, words: 'festive wedding brown'),
];
