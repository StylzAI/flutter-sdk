import 'dart:math';

import 'package:flutter/rendering.dart' show RenderSliver;

import '../events/event_names.dart';
import '../events/events.dart';
import '../material.dart';
import '../models.dart';
import '../theme.dart';
import 'chip.dart';
import 'header.dart';
import 'product_grid.dart';

/// A page of results that scrolls: [header], then tabs by category over the products, or one outfit after another.
///
/// Give it a [Key] that changes with the results, so it starts at the top again.
class StylzResultsView extends StatefulWidget {
  const StylzResultsView({
    super.key,
    required this.header,
    required this.results,
    required this.recommendation,
    required this.page,
    this.aside,
  });

  final Widget header;
  final StylzResults results;
  final StylzRecommendation recommendation;
  final StylzPage page;

  /// Shown among the products, after the first rows.
  final Widget? aside;

  @override
  State<StylzResultsView> createState() => _StylzResultsViewState();
}

class _StylzResultsViewState extends State<StylzResultsView> {
  static const _margin = EdgeInsets.symmetric(horizontal: 20);

  final _scroll = ScrollController();
  final _header = GlobalKey();

  StylzCategory? _category;

  List<StylzCategory> get _categories =>
      [...widget.results.categories.where((category) => category.items.isNotEmpty)];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _select(StylzCategory? category) {
    setState(() => _category = category);
    final header = _header.currentContext!.findRenderObject()! as RenderSliver;
    _scroll.jumpTo(min(_scroll.offset, header.geometry!.scrollExtent));
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
        controller: _scroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(
            key: _header,
            child: Padding(
              padding: _margin.copyWith(top: 8, bottom: 12),
              child: StylzReadable(alignment: Alignment.topLeft, child: widget.header),
            ),
          ),
          if (widget.results.grouped) ..._outfits() else ..._products(),
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      );

  List<Widget> _outfits() => [
        for (final (index, look) in _categories.indexed)
          SliverToBoxAdapter(
            child: Padding(
              padding: _margin.copyWith(top: 16, bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StylzHeader(title: look.title ?? 'Look ${index + 1}', message: look.description),
                  const SizedBox(height: 16),
                  StylzProductGrid(
                    items: look.items,
                    recommendation: widget.recommendation,
                    page: widget.page,
                    lookId: (_) => widget.recommendation.lookIdFor(look.items),
                  ),
                ],
              ),
            ),
          ),
      ];

  List<Widget> _products() {
    final categories = _categories;
    final results = widget.results;
    final all = results.items.isNotEmpty
        ? results.items
        : [for (final category in categories) ...category.items];
    final selected = _category;
    return [
      if (categories.length > 1)
        SliverPersistentHeader(
          pinned: true,
          delegate: _PinnedTabs(
            height: StylzChip.heightIn(context) + 12,
            colour: StylzTheme.of(context).surface,
            tabs: StylzTabs(
              padding: _margin,
              labels: [
                'All (${all.length})',
                for (final category in categories)
                  '${category.title ?? 'Other'} (${category.items.length})',
              ],
              selected: selected == null ? 0 : categories.indexOf(selected) + 1,
              onSelect: (index) => _select(index == 0 ? null : categories[index - 1]),
            ),
          ),
        ),
      SliverPadding(
        padding: _margin.copyWith(top: 8),
        sliver: StylzSliverProductGrid(
          key: ValueKey(selected),
          aside: widget.aside,
          grid: StylzProductGrid(
            items: selected?.items ?? all,
            recommendation: widget.recommendation,
            page: widget.page,
          ),
        ),
      ),
    ];
  }
}

class _PinnedTabs extends SliverPersistentHeaderDelegate {
  const _PinnedTabs({required this.height, required this.colour, required this.tabs});

  final double height;
  final Color colour;
  final Widget tabs;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      ColoredBox(color: colour, child: Align(alignment: Alignment.centerLeft, child: tabs));

  @override
  bool shouldRebuild(_PinnedTabs oldDelegate) => true;
}
