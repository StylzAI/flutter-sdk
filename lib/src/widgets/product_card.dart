import 'dart:async';

import '../config.dart';
import '../events/event_names.dart';
import '../events/events.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import '../theme.dart';
import 'button.dart';
import 'image.dart';

/// How well a product suits the shopper, as a percentage, or a mark that offers to work it out.
class StylzScoreBadge extends StatefulWidget {
  const StylzScoreBadge({super.key, required this.score, this.onTap});

  /// Null while it isn't known.
  final int? score;

  /// Makes the badge a button of its own. While the future it returns runs, taps are ignored.
  final FutureOr<void> Function()? onTap;

  @override
  State<StylzScoreBadge> createState() => _StylzScoreBadgeState();
}

class _StylzScoreBadgeState extends State<StylzScoreBadge> {
  bool _running = false;

  Future<void> _tap() async {
    if (_running) return;
    final sense = StylzSenseScope.read(context);
    setState(() => _running = true);
    try {
      await widget.onTap!();
    } catch (error, stackTrace) {
      sense?.report(error, stackTrace);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final score = widget.score;
    final tappable = widget.onTap != null;
    final badge = DecoratedBox(
      decoration: BoxDecoration(
        color: theme.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: theme.border),
      ),
      child: Padding(
        padding: score == null
            ? const EdgeInsets.all(7)
            : const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_running)
              SizedBox.square(
                dimension: score == null ? 16 : 13,
                child: const CircularProgressIndicator(strokeWidth: 2),
              )
            else
              Icon(Icons.auto_awesome, size: score == null ? 16 : 13, color: theme.accent),
            if (score != null) ...[
              const SizedBox(width: 4),
              Text('$score%', style: theme.small.copyWith(fontWeight: FontWeight.w600)),
            ],
          ],
        ),
      ),
    );
    return Semantics(
      container: true,
      button: tappable,
      label: score == null ? 'See your outfit score' : '$score percent style match',
      excludeSemantics: true,
      onTap: tappable ? _tap : null,
      child: tappable
          ? GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _tap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Padding(padding: const EdgeInsets.all(8), child: badge),
                ),
              ),
            )
          : badge,
    );
  }
}

/// A recommended product. It sizes itself to its text, so give it a width and no height.
///
/// Tapping it opens the partner app's product page and records the tap.
class StylzProductCard extends StatelessWidget {
  const StylzProductCard({
    super.key,
    required this.product,
    required this.recommendation,
    required this.position,
    required this.page,
    this.lookId,
    this.onScoreTap,
    this.showAddToBag = false,
  });

  final StylzProduct product;

  /// From `StylzEvents.resultsShown` or `StylzEvents.looksShown`.
  final StylzRecommendation recommendation;

  /// The card's place in its list, from 1.
  final int position;
  final StylzPage page;

  /// From [StylzRecommendation.lookIdFor], for cards in an outfit.
  final String? lookId;

  /// Makes the score a button, and offers one where the score isn't known yet.
  final FutureOr<void> Function()? onScoreTap;

  /// Shows an "Add to bag" button when the partner app supports it.
  final bool showAddToBag;

  void _open(BuildContext context) {
    final sense = StylzSenseScope.read(context);
    if (sense == null) return;
    sense.events.recommendationOpened(
      product,
      recommendation,
      page: page,
      position: position,
      lookId: lookId,
    );
    sense.guard(() => sense.host.openProduct(context, product));
  }

  @override
  Widget build(BuildContext context) => StylzGate(builder: (context, sense) {
        final theme = StylzTheme.of(context);
        final addToBag = sense.host.addToBag;
        final brand = sense.has(StylzFeature.productBrand) ? product.brand : null;
        final label = [
          product.title ?? 'Product',
          if (brand != null) 'by $brand',
          if (product.priceLabel != null) product.priceLabel!,
        ].join(', ');
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                Semantics(
                  button: true,
                  label: label,
                  excludeSemantics: true,
                  onTap: () => _open(context),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _open(context),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ClipRRect(
                          borderRadius: theme.corners,
                          child:
                              AspectRatio(aspectRatio: 3 / 4, child: StylzImage(product.imageUrl)),
                        ),
                        const SizedBox(height: 8),
                        if (brand != null)
                          Text(
                            brand,
                            style: theme.smallMuted,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        if (product.title case final title?)
                          Text(title,
                              style: theme.body, maxLines: 2, overflow: TextOverflow.ellipsis),
                        if (product.priceLabel case final price?)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(price, style: theme.label),
                          ),
                      ],
                    ),
                  ),
                ),
                if (sense.has(StylzFeature.outfitScoreCatalog))
                  Positioned(
                    top: onScoreTap == null ? 8 : 0,
                    left: onScoreTap == null ? 8 : 0,
                    child: ListenableBuilder(
                      listenable: sense.scores,
                      builder: (context, _) {
                        final score = sense.scores.knownScore(product);
                        return score == null && onScoreTap == null
                            ? const SizedBox.shrink()
                            : StylzScoreBadge(score: score, onTap: onScoreTap);
                      },
                    ),
                  ),
              ],
            ),
            if (showAddToBag && addToBag != null) ...[
              const SizedBox(height: 8),
              StylzButton(
                'Add to bag',
                kind: StylzButtonKind.secondary,
                onPressed: () async {
                  if (await addToBag(context, product)) {
                    sense.events.addedToBag(product, page: page);
                  }
                },
              ),
            ],
          ],
        );
      });
}
