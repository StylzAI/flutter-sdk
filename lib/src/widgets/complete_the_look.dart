import '../config.dart';
import '../events/event_names.dart';
import '../events/events.dart';
import '../events/product_path.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import 'chip.dart';
import 'product_grid.dart';
import 'product_section.dart';
import 'states.dart';

/// Outfits built around [product]. For the product page, as wide as the screen.
class StylzCompleteTheLook extends StatelessWidget {
  const StylzCompleteTheLook({super.key, required this.product});

  final StylzProduct product;

  @override
  Widget build(BuildContext context) => StylzGate(
        feature: StylzFeature.completeTheLook,
        builder: (context, sense) {
          final imageUrl = product.imageUrl;
          if (imageUrl == null) return const SizedBox.shrink();
          return StylzProductSection(
            key: ValueKey((productPathFrom(product.productUrl) ?? product.productUrl, imageUrl)),
            product: product,
            prompt: 'See what to pair this with',
            kicker: 'Styled with this piece',
            title: 'Complete the look',
            empty: const StylzEmpty(
              title: 'No looks for this piece yet.',
              message:
                  "We couldn't find available pieces to complete this look. Please try another.",
            ),
            source: 'complete_look',
            clicked: StylzEvent.completeLookClick,
            failed: StylzEvent.completeLookFailure,
            load: (sense) => sense.api.completeLook(
              product,
              maxCombinations: sense.config?.completeTheLookMaxCombinations,
            ),
            shown: (sense, results) => sense.events.looksShown(
              StylzEvent.completeLookSuccess,
              results,
              page: StylzPage.product,
              anchorProductUrl: product.productUrl,
            ),
            builder: (results, recommendation) => _Looks(
              viewed: product,
              results: results,
              recommendation: recommendation,
            ),
          );
        },
      );
}

class _Looks extends StatefulWidget {
  const _Looks({required this.viewed, required this.results, required this.recommendation});

  final StylzProduct viewed;
  final StylzResults results;
  final StylzRecommendation recommendation;

  @override
  State<_Looks> createState() => _LooksState();
}

class _LooksState extends State<_Looks> {
  int _selected = 0;

  /// The server knows the viewed product only by its addresses, so its brand and price come from the partner app.
  StylzProduct _withDetails(StylzProduct item) {
    final viewed = widget.viewed;
    if (productPathFrom(item.productUrl) != widget.recommendation.anchorPath) return item;
    return StylzProduct(
      productUrl: viewed.productUrl,
      imageUrl: item.imageUrl ?? viewed.imageUrl,
      id: item.id ?? viewed.id,
      title: item.title ?? viewed.title,
      brand: viewed.brand ?? item.brand,
      price: viewed.price ?? item.price,
      currency: viewed.price == null ? item.currency : viewed.currency,
      overallScore: item.overallScore,
    );
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.results;
    final looks = [
      for (final look in results.categories)
        if (results.grouped && look.items.isNotEmpty) look,
    ];
    final look = looks.isEmpty ? null : looks[_selected];
    final items = look?.items ?? results.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (looks.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: StylzTabs(
              labels: [for (var number = 1; number <= looks.length; number++) 'Look $number'],
              selected: _selected,
              onSelect: (index) => setState(() => _selected = index),
            ),
          ),
        if (look?.description case final description?)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(description, style: StylzTheme.of(context).body),
          ),
        StylzProductGrid(
          key: ValueKey(_selected),
          items: [for (final item in items) _withDetails(item)],
          recommendation: widget.recommendation,
          page: StylzPage.product,
          lookId: (product) => widget.recommendation.lookIdFor(look == null ? [product] : items),
        ),
      ],
    );
  }
}
