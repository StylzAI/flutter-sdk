import 'package:flutter/widgets.dart';

import '../config.dart';
import '../models.dart';

/// The drawing of a body shape. Draws nothing for a shape this version has no drawing of.
class StylzBodyShapeImage extends StatelessWidget {
  const StylzBodyShapeImage(this.shape, {super.key, required this.gender, this.height = 160});

  final StylzBodyShape shape;

  /// Used when the shape doesn't say which gender it's for.
  final StylzGender gender;
  final double height;

  static const _otherNames = {
    'pear': 'triangle',
    'invertedtriangle': 'invtriangle',
    'inverted': 'invtriangle',
    'vshape': 'trapezoid',
    'classicvshape': 'trapezoid',
    'classicv': 'trapezoid',
    'apple': 'oval',
  };

  @override
  Widget build(BuildContext context) {
    final name =
        (shape.shape ?? shape.name ?? shape.id).toLowerCase().replaceAll(RegExp('[^a-z]'), '');
    return Image.asset(
      'assets/body_shapes/${(shape.gender ?? gender).name}-${_otherNames[name] ?? name}.webp',
      package: 'stylz_sense',
      height: height,
      excludeFromSemantics: true,
      errorBuilder: (context, error, stackTrace) => const SizedBox.shrink(),
    );
  }
}
