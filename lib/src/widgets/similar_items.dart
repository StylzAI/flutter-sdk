import '../config.dart';
import '../events/event_names.dart';
import '../events/product_path.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import 'product_grid.dart';
import 'product_section.dart';
import 'states.dart';

/// Items like [product]. For the product page, as wide as the screen.
class StylzSimilarItems extends StatelessWidget {
  const StylzSimilarItems({super.key, required this.product});

  final StylzProduct product;

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.similar,
        builder: (context, sense) {
          if (product.imageUrl == null) return const SizedBox.shrink();
          return StylzProductSection(
            key: ValueKey(productPathFrom(product.productUrl) ?? product.productUrl),
            product: product,
            prompt: 'See what your stylist picked for you',
            kicker: 'Picked for you',
            title: 'Similar items',
            empty: const StylzEmpty(
              title: 'Nothing similar yet.',
              message: "We couldn't find similar pieces for you in this store yet.",
            ),
            source: 'similar',
            clicked: StylzEvent.similarClick,
            failed: StylzEvent.similarFailure,
            load: (sense) => sense.api.similar(
              product.productUrl,
              maxItems: sense.config?.similarMaxItems,
            ),
            shown: (sense, results) => sense.events.resultsShown(
              StylzEvent.similarSuccess,
              results,
              page: StylzPage.product,
              anchorProductUrl: product.productUrl,
            ),
            builder: (results, recommendation) => StylzProductGrid(
              items: results.items,
              recommendation: recommendation,
              page: StylzPage.product,
            ),
          );
        },
      );
}
