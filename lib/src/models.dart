import 'config.dart';
import 'json.dart';

/// A product, either one of the partner's own passed to a widget or one the SDK suggests.
class StylzProduct {
  const StylzProduct({
    required this.productUrl,
    this.imageUrl,
    this.id,
    this.title,
    this.brand,
    this.price,
    this.currency,
    this.overallScore,
  });

  static StylzProduct? fromJson(Json json) {
    final productUrl = json.text('productUrl');
    if (productUrl == null) return null;
    return StylzProduct(
      productUrl: productUrl,
      imageUrl: json.text('imageUrl'),
      id: json.text('id'),
      title: json.text('title'),
      brand: json.text('brand'),
      price: json.number('price'),
      currency: json.text('currency'),
      overallScore: json.whole('overallScore'),
    );
  }

  /// The product's page on the partner's website, such as `https://example.com/products/olive-wrap-top`.
  ///
  /// The product is found by this and [imageUrl], so don't pass a deep link or a short link.
  final String productUrl;

  /// The image's original address, as it is in the partner's catalogue: not resized, and not through an image proxy.
  final String? imageUrl;
  final String? id;
  final String? title;
  final String? brand;

  /// In whole currency units: 2499 is ₹2,499.
  final num? price;

  /// ISO code, such as `INR`.
  final String? currency;

  /// How well the product suits the signed-in shopper, from 0 to 100.
  final int? overallScore;

  /// The price as shown to the shopper, or null when there isn't one.
  String? get priceLabel {
    final price = this.price;
    if (price == null) return null;
    final whole = price == price.roundToDouble();
    final parts = price.toStringAsFixed(whole ? 0 : 2).split('.');
    final indian = currency == null || currency == 'INR';
    final grouped = parts.first.replaceAllMapped(
      RegExp(indian ? r'(\d)(?=(\d\d)*\d{3}$)' : r'(\d)(?=(\d{3})+$)'),
      (match) => '${match[1]},',
    );
    final amount = whole ? grouped : '$grouped.${parts.last}';
    return indian ? '₹$amount' : '$currency $amount';
  }
}

/// A tab of results, or one whole outfit when [StylzResults.grouped] is true.
class StylzCategory {
  StylzCategory.fromJson(Json json)
      : title = json.text('type'),
        description = json.text('description'),
        items = json.list('items', StylzProduct.fromJson);

  final String? title;
  final String? description;
  final List<StylzProduct> items;
}

/// Products from a search or recommendation.
class StylzResults {
  StylzResults.fromJson(Json json)
      : grouped = json.flag('grouped'),
        categories = json.list('categories', StylzCategory.fromJson),
        items = json.list('items', StylzProduct.fromJson),
        prompt = json.object('query').text('prompt'),
        queryImageUrl = json.object('query').text('imageUrl');

  /// Every product, best first.
  final List<StylzProduct> items;
  final List<StylzCategory> categories;

  /// True when each category is a complete outfit rather than a tab.
  final bool grouped;

  /// What the shopper typed, for a described search.
  final String? prompt;

  /// The shopper's photo, for a photo search.
  final String? queryImageUrl;

  bool get isEmpty => items.isEmpty && categories.every((category) => category.items.isEmpty);
}

/// The answer to a "complete the look" photo search: garments to choose from, or results straight away.
class StylzLookSearch {
  StylzLookSearch.fromJson(Json json)
      : photoUrl = json.text('providedImage'),
        garments =
            json['kind'] == 'detected' ? json.list('items', StylzGarment.fromJson) : const [],
        results = switch (json['kind']) {
          'detected' => null,
          'results' => StylzResults.fromJson(json.object('data')),
          _ => StylzResults.fromJson(json),
        };

  final String? photoUrl;
  final List<StylzGarment> garments;

  /// Null while the shopper still has to choose one of [garments].
  final StylzResults? results;
}

/// A garment found in the shopper's photo.
class StylzGarment {
  StylzGarment.fromJson(Json json)
      : segment = json.object('segment'),
        label = json.text('label') ??
            json.object('segment').text('itemName') ??
            json.object('segment').text('subCategory') ??
            'Item',
        imageUrl = json.object('segment').text('imageUrl');

  final String label;
  final String? imageUrl;

  /// Sent back unchanged when the shopper chooses this garment.
  final Json segment;
}

/// How well one product suits the shopper, and why.
class StylzOutfitScore {
  StylzOutfitScore.fromJson(Json json)
      : overallScore = json.whole('overallScore'),
        style = json.text('style'),
        idealFor = json.text('idealFor'),
        styleAdvice = json.text('styleAdvice'),
        feedback = json.text('feedback'),
        components = json.list('components', StylzScoreComponent.fromJson);

  final int? overallScore;
  final String? style;
  final String? idealFor;
  final String? styleAdvice;
  final String? feedback;
  final List<StylzScoreComponent> components;
}

class StylzScoreComponent {
  StylzScoreComponent.fromJson(Json json)
      : name = json.text('name'),
        suggestion = json.text('suggestion'),
        metrics = json.list('metrics', StylzScoreMetric.fromJson);

  final String? name;
  final String? suggestion;
  final List<StylzScoreMetric> metrics;
}

class StylzScoreMetric {
  StylzScoreMetric.fromJson(Json json)
      : name = json.text('name'),
        score = json.whole('score'),
        description = json.text('description');

  final String? name;
  final int? score;
  final String? description;
}

class StylzSignIn {
  StylzSignIn.fromJson(Json json)
      : token = json.text('token'),
        refreshToken = json.text('refreshToken'),
        name = json.text('name'),
        dateOfBirth = json.text('dob');

  final String? token;
  final String? refreshToken;
  final String? name;
  final String? dateOfBirth;
}

/// What a shopper still has to do before their style profile is complete.
enum StylzProfileStep {
  gender('userInfo'),
  bodyShape('bodyShape'),
  faceScan('faceScan'),
  complete('complete');

  const StylzProfileStep(this.wireName);

  final String wireName;

  /// A step added after this version shipped counts as complete: this version has no screen for it, so it
  /// would otherwise never let the shopper through.
  static StylzProfileStep parse(String? value) {
    if (value == null) return gender;
    return values.firstWhere((step) => step.wireName == value, orElse: () => complete);
  }
}

/// A shopper's saved style profile and the first step still to do.
class StylzProfile {
  StylzProfile.fromJson(Json json)
      : nextStep = StylzProfileStep.parse(json.text('step')),
        faceScanCompleted = json.flag('faceScanCompleted'),
        name = json.object('profile').text('name'),
        gender = StylzGender.parse(json.object('profile').text('gender')),
        bodyShapeId = json.object('profile').text('bodyShapeId');

  final StylzProfileStep nextStep;
  final bool faceScanCompleted;
  final String? name;
  final StylzGender? gender;
  final String? bodyShapeId;
}

class StylzBodyShape {
  const StylzBodyShape({
    required this.id,
    this.shape,
    this.name,
    this.title,
    this.description = const [],
    this.gender,
  });

  static StylzBodyShape? fromJson(Json json) {
    final id = json.text('id');
    if (id == null) return null;
    return StylzBodyShape(
      id: id,
      shape: json.text('shape'),
      name: json.text('name'),
      title: json.text('title'),
      description: json.texts('description'),
      gender: StylzGender.parse(json.text('gender')),
    );
  }

  final String id;
  final String? shape;
  final String? name;
  final String? title;
  final List<String> description;
  final StylzGender? gender;
}

/// A photo of themselves the shopper has uploaded for try-on.
class StylzTryOnPhoto {
  const StylzTryOnPhoto({required this.id, this.imageUrl});

  static StylzTryOnPhoto? fromJson(Json json) {
    final id = json.text('imageId');
    return id == null ? null : StylzTryOnPhoto(id: id, imageUrl: json.text('imageUrl'));
  }

  final String id;
  final String? imageUrl;
}

/// A try-on that has been started. [imageUrl] is set once it's ready, and works for about 24 hours.
class StylzTryOn {
  StylzTryOn.fromJson(Json json, {String? requestId})
      : requestId = json.text('requestId') ?? requestId,
        imageUrl = json.text('imageUrl'),
        running = json.text('status') == 'running';

  final String? requestId;
  final String? imageUrl;
  final bool running;
}

class StylzPastTryOn {
  const StylzPastTryOn({
    required this.imageUrl,
    this.productUrl,
    this.garmentImageUrl,
    this.updatedOn,
  });

  static StylzPastTryOn? fromJson(Json json) {
    final imageUrl = json.text('imageUrl');
    if (imageUrl == null) return null;
    return StylzPastTryOn(
      imageUrl: imageUrl,
      productUrl: json.text('productUrl'),
      garmentImageUrl: json.text('garmentImageUrl'),
      updatedOn: DateTime.tryParse(json.text('updatedOn') ?? ''),
    );
  }

  final String imageUrl;
  final String? productUrl;
  final String? garmentImageUrl;
  final DateTime? updatedOn;
}

class StylzTryOnHistory {
  StylzTryOnHistory.fromJson(Json json)
      : items = json.list('items', StylzPastTryOn.fromJson),
        pageNumber = json.whole('pageNumber') ?? 1,
        totalPages = json.whole('totalPages') ?? 1;

  final List<StylzPastTryOn> items;
  final int pageNumber;
  final int totalPages;

  bool get hasMore => pageNumber < totalPages;
}
