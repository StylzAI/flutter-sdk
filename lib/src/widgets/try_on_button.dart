import '../config.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import 'button.dart';

/// Lets the shopper try [product] on. For the product page, near the buy buttons.
///
/// It draws nothing for a product without an image, which can't be tried on.
class StylzTryOnButton extends StatelessWidget {
  const StylzTryOnButton({super.key, required this.product});

  final StylzProduct product;

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.tryOn,
        builder: (context, sense) => product.imageUrl == null
            ? const SizedBox.shrink()
            : StylzButton(
                'Try it on',
                kind: StylzButtonKind.secondary,
                icon: Icons.checkroom,
                onPressed: () => openTryOn(context, product),
              ),
      );
}
