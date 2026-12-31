import '../config.dart';
import '../events/event_names.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import 'product_card.dart';
import 'score_sheet.dart';

/// A small outfit score for the partner app's own product cards, over a corner of the picture.
///
/// It leaves its own margin around the mark, so put it right in the corner. It never asks the server for a score by
/// itself, so a long list can have one on every card.
class StylzOutfitScoreBadge extends StatelessWidget {
  const StylzOutfitScoreBadge({super.key, required this.product});

  final StylzProduct product;

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.outfitScoreCatalog,
        builder: (context, sense) {
          if (product.imageUrl == null) return const SizedBox.shrink();
          return ListenableBuilder(
            listenable: sense.scores,
            builder: (context, _) => StylzScoreBadge(
              score: sense.scores.knownScore(product),
              onTap: () => openOutfitScore(
                context,
                product,
                page: StylzPage.collection,
                surface: StylzScoreSurface.catalogue,
              ),
            ),
          );
        },
      );
}
