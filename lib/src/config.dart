import 'dart:ui' show Color;

import 'json.dart';

/// What a shopper can use. A feature the partner's configuration doesn't list is off.
enum StylzFeature {
  search,
  photoSearchSimilar,
  photoSearchComplete,
  voiceSearch,
  justForYou,
  outfitScoreProductPage,
  outfitScoreCatalog,
  completeTheLook,
  similar,
  tryOn,
  introBanner,

  /// Shows the brand above the title on product cards, for a store that sells many.
  productBrand,
}

enum StylzGender {
  female('FEMALE'),
  male('MALE');

  const StylzGender(this.wireName);

  final String wireName;

  static StylzGender? parse(String? value) {
    for (final gender in values) {
      if (gender.wireName == value?.toUpperCase()) return gender;
    }
    return null;
  }
}

/// The partner's settings from `/config`.
class StylzConfig {
  StylzConfig.fromJson(Json json)
      : partner = json.text('partner'),
        enabled = json.flag('enabled'),
        storeUrl = json.text('storeUrl'),
        assetBaseUrl = json.text('assetBaseUrl'),
        brand = StylzBrand.fromJson(json.object('brand')),
        termsUrl = json.object('links').text('terms'),
        privacyUrl = json.object('links').text('privacy'),
        supportUrl = json.object('links').text('support'),
        features = {
          for (final feature in StylzFeature.values)
            if (json.object('features').flag(feature.name)) feature,
        },
        completeTheLookMaxCombinations =
            json.object('features').whole('completeTheLookMaxCombinations'),
        similarMaxItems = json.object('features').whole('similarMaxItems'),
        entryPointLabel = json.object('entryPoint').text('label'),
        shopperGender = StylzGender.parse(json.text('shopperGender'));

  final String? partner;
  final bool enabled;
  final String? storeUrl;
  final String? assetBaseUrl;
  final StylzBrand brand;
  final String? termsUrl;
  final String? privacyUrl;
  final String? supportUrl;
  final Set<StylzFeature> features;
  final int? completeTheLookMaxCombinations;
  final int? similarMaxItems;

  /// Text for the search button, such as "Ask your stylist…".
  final String? entryPointLabel;

  /// Set when the partner sells to one gender only, so the shopper isn't asked.
  final StylzGender? shopperGender;

  bool has(StylzFeature feature) => enabled && features.contains(feature);
}

/// The partner's look, before any overrides made in code.
class StylzBrand {
  StylzBrand.fromJson(Json json)
      : name = json.text('name'),
        logoUrl = json.text('logoUrl'),
        colors = {
          for (final key in json.object('colors').keys)
            if (_color(json.object('colors').text(key)) case final color?) key: color,
        },
        headingFont = json.object('fonts').text('heading'),
        bodyFont = json.object('fonts').text('body'),
        cornerRadius = json.number('cornerRadius')?.toDouble();

  final String? name;
  final String? logoUrl;
  final Map<String, Color> colors;
  final String? headingFont;
  final String? bodyFont;
  final double? cornerRadius;

  static Color? _color(String? value) {
    var hex = value?.replaceFirst('#', '') ?? '';
    if (hex.length == 3) hex = hex.split('').map((digit) => '$digit$digit').join();
    if (hex.length != 6) return null;
    final rgb = int.tryParse(hex, radix: 16);
    return rgb == null ? null : Color(0xFF000000 | rgb);
  }
}
