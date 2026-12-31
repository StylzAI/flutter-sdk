import '../config.dart';
import '../events/event_names.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import 'button.dart';
import 'score_sheet.dart';

/// Shows how well [product] suits the shopper, or offers to work it out. For the product page.
class StylzOutfitScoreButton extends StatelessWidget {
  const StylzOutfitScoreButton({super.key, required this.product});

  final StylzProduct product;

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.outfitScoreProductPage,
        builder: (context, sense) {
          if (product.imageUrl == null) return const SizedBox.shrink();
          return ListenableBuilder(
            listenable: sense.scores,
            builder: (context, _) {
              final score = sense.scores.knownScore(product);
              return StylzButton(
                score == null ? 'Outfit score' : 'Outfit score $score%',
                icon: Icons.auto_awesome,
                expand: false,
                onPressed: () => openOutfitScore(
                  context,
                  product,
                  page: StylzPage.product,
                  surface: StylzScoreSurface.productPage,
                ),
              );
            },
          );
        },
      );
}
