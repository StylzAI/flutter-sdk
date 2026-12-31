import 'dart:math';

import '../events/event_names.dart';
import '../events/events.dart';
import '../material.dart';
import '../models.dart';
import 'product_card.dart';
import 'score_sheet.dart';

/// [count] as read out to the shopper once results appear.
String countOf(int count, String one, String many) => count == 1 ? '1 $one' : '$count $many';

/// Recommended products side by side. In a page of its own use [StylzSliverProductGrid], which builds only what is
/// on screen.
class StylzProductGrid extends StatelessWidget {
  const StylzProductGrid({
    super.key,
    required this.items,
    required this.recommendation,
    required this.page,
    this.lookId,
  });

  final List<StylzProduct> items;
  final StylzRecommendation recommendation;
  final StylzPage page;

  /// The look a product belongs to, for outfits.
  final String? Function(StylzProduct product)? lookId;

  static const _gap = 14.0;

  /// How many columns fit in [width], with fewer for larger text.
  static int columnsFor(BuildContext context, double width) =>
      switch (width / MediaQuery.textScalerOf(context).scale(1)) {
        >= 900 => 4,
        >= 560 => 3,
        >= 200 => 2,
        _ => 1,
      };

  /// Cards are as tall as their text, so a row is laid out as a whole rather than in a grid of fixed heights.
  Widget _row(int row, int columns) => Padding(
        padding: EdgeInsets.only(top: row == 0 ? 0 : 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var column = 0; column < columns; column++) ...[
              if (column > 0) const SizedBox(width: _gap),
              Expanded(child: _card(row * columns + column)),
            ],
          ],
        ),
      );

  Widget _card(int index) {
    if (index >= items.length) return const SizedBox.shrink();
    final product = items[index];
    return Builder(
      builder: (context) => StylzProductCard(
        product: product,
        recommendation: recommendation,
        position: index + 1,
        page: page,
        lookId: lookId?.call(product),
        onScoreTap: () => openOutfitScore(
          context,
          product,
          page: page,
          surface: StylzScoreSurface.recommendation,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final columns = columnsFor(context, constraints.maxWidth);
          return Column(
            children: [
              for (var row = 0; row * columns < items.length; row++) _row(row, columns),
            ],
          );
        },
      );
}

/// [grid] as part of a `CustomScrollView`, building rows as they scroll into view.
class StylzSliverProductGrid extends StatelessWidget {
  const StylzSliverProductGrid({super.key, required this.grid, this.aside});

  final StylzProductGrid grid;

  /// Shown after the first rows.
  final Widget? aside;

  static const _rowsBeforeAside = 2;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
        builder: (context, constraints) {
          final columns = StylzProductGrid.columnsFor(context, constraints.crossAxisExtent);
          final rows = (grid.items.length / columns).ceil();
          final asideAt = aside == null ? rows : min(_rowsBeforeAside, rows);
          return SliverList.builder(
            itemCount: aside == null ? rows : rows + 1,
            itemBuilder: (context, index) => index == asideAt
                ? Padding(padding: const EdgeInsets.only(top: 24), child: aside)
                : grid._row(index < asideAt ? index : index - 1, columns),
          );
        },
      );
}
