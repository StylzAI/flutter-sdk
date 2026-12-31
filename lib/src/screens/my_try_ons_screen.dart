import 'dart:async';

import '../errors.dart';
import '../events/event_names.dart';
import '../material.dart';
import '../models.dart';
import '../navigation.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/image.dart';
import '../widgets/page_frame.dart';
import '../widgets/picture_view.dart';
import '../widgets/states.dart';
import '../widgets/step_parts.dart';

/// The signed-in shopper's earlier try-ons. `StylzPages.openMyTryOns` opens it.
class StylzMyTryOnsScreen extends StatefulWidget {
  const StylzMyTryOnsScreen({super.key});

  @override
  State<StylzMyTryOnsScreen> createState() => _StylzMyTryOnsScreenState();
}

class _StylzMyTryOnsScreenState extends State<StylzMyTryOnsScreen> {
  static const _gap = 12.0;

  late final StylzSense _sense = StylzSenseScope.read(context)!;
  final _refresher = GlobalKey<RefreshIndicatorState>();
  List<StylzTryOnHistory> _pages = const [];
  StylzException? _refreshError;

  @override
  void initState() {
    super.initState();
    _sense.events.track(StylzEvent.myTryOnsView, page: StylzPage.myTryOns);
  }

  Future<List<StylzTryOnHistory>> _load() async => _pages = [await _sense.api.tryOnHistory()];

  /// Also gives every picture a new address, for a screen left open until they expired.
  Future<void> _refresh() async {
    setState(() => _refreshError = null);
    try {
      await _load();
    } on StylzException catch (error) {
      _refreshError = error;
    }
    if (mounted) setState(() {});
  }

  Future<void> _loadMore() async {
    final before = _pages;
    final next = await _sense.api.tryOnHistory(pageNumber: before.last.pageNumber + 1);
    if (mounted && _pages == before) setState(() => _pages = [...before, next]);
  }

  void _openProduct(BuildContext context, StylzPastTryOn tryOn) => _sense.guard(
        () => _sense.host.openProduct(
          context,
          StylzProduct(productUrl: tryOn.productUrl!, imageUrl: tryOn.garmentImageUrl),
        ),
      );

  Future<void> _openPicture(StylzPastTryOn tryOn) => openStylzPage<void>(
        context,
        page: StylzPage.myTryOns,
        builder: (context) => StylzPageFrame(
          title: 'Your try-on',
          scrolls: false,
          child: StylzPictureView(
            url: tryOn.imageUrl,
            label: 'Your try-on',
            actions: [
              if (tryOn.productUrl != null)
                StylzButton('View product', onPressed: () => _openProduct(context, tryOn)),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        title: 'My previous try-ons',
        scrolls: false,
        child: StylzLoader<List<StylzTryOnHistory>>(
          load: _load,
          isEmpty: (pages) => pages.first.items.isEmpty,
          empty: const StylzEmpty(
            icon: Icons.checkroom,
            title: 'No try-ons yet',
            message: 'Your first saved preview will appear here.',
          ),
          builder: (context, _, __) => LayoutBuilder(builder: _grid),
        ),
      );

  Widget _grid(BuildContext context, BoxConstraints constraints) {
    final textScaler = MediaQuery.textScalerOf(context);
    final width = constraints.maxWidth - 40;
    final columns = ((width + _gap) / (textScaler.scale(130) + _gap)).floor().clamp(1, 4);
    final tileWidth = (width - _gap * (columns - 1)) / columns;
    final items = [for (final page in _pages) ...page.items];
    return RefreshIndicator(
      key: _refresher,
      onRefresh: _refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (_refreshError case final error?)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: StylzErrorText(error, onSignedIn: _refresh),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverGrid.builder(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                crossAxisSpacing: _gap,
                mainAxisSpacing: 16,
                mainAxisExtent: tileWidth * 4 / 3 + _Tile.textHeight(textScaler),
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final tryOn = items[index];
                return _Tile(
                  key: ObjectKey(tryOn),
                  tryOn: tryOn,
                  onOpen: () => _openPicture(tryOn),
                  onExpired: () => _refresher.currentState?.show(),
                  onViewProduct:
                      tryOn.productUrl == null ? null : () => _openProduct(context, tryOn),
                );
              },
            ),
          ),
          if (_pages.last.hasMore)
            SliverLayoutBuilder(
              builder: (context, constraints) => SliverToBoxAdapter(
                child: constraints.remainingCacheExtent > 0
                    ? _More(key: ObjectKey(_pages), load: _loadMore)
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    super.key,
    required this.tryOn,
    required this.onOpen,
    required this.onExpired,
    required this.onViewProduct,
  });

  final StylzPastTryOn tryOn;
  final VoidCallback onOpen;
  final VoidCallback onExpired;
  final VoidCallback? onViewProduct;

  static double textHeight(TextScaler scaler) =>
      scaler.scale(13) * 1.4 + scaler.scale(15) * 1.3 + 40;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final date = switch (tryOn.updatedOn) {
      final updated? => MaterialLocalizations.of(context).formatShortDate(updated.toLocal()),
      null => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: theme.corners,
            child: Semantics(
              container: true,
              button: true,
              label: ['Your try-on', if (date != null) date].join(', '),
              onTap: onOpen,
              child: GestureDetector(
                onTap: onOpen,
                excludeFromSemantics: true,
                child: StylzImage(tryOn.imageUrl, unavailable: _Expired(onTap: onExpired)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        if (date != null)
          ExcludeSemantics(
            child: Text(
              date,
              style: theme.smallMuted,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        if (onViewProduct != null)
          TextButton(
            onPressed: onViewProduct,
            style: TextButton.styleFrom(
              alignment: AlignmentDirectional.centerStart,
              foregroundColor: theme.text,
              minimumSize: const Size(48, 48),
              padding: EdgeInsets.zero,
              textStyle: theme.label,
            ),
            child: const Text('View product', maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
    );
  }
}

class _Expired extends StatelessWidget {
  const _Expired({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Semantics(
      container: true,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ColoredBox(
          color: theme.surfaceMuted,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.refresh, color: theme.textMuted),
                const SizedBox(height: 6),
                Text(
                  "Couldn't load.\nTap to try again.",
                  style: theme.smallMuted,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _More extends StatelessWidget {
  const _More({super.key, required this.load});

  final Future<void> Function() load;

  @override
  Widget build(BuildContext context) => StylzLoader<void>(
        load: load,
        loading: const Padding(
          padding: EdgeInsets.only(bottom: 24),
          child: StylzLoading(message: 'Loading more'),
        ),
        builder: (context, _, __) => const SizedBox.shrink(),
      );
}
