import 'dart:async';

import '../errors.dart';
import '../events/event_names.dart';
import '../events/events.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import 'button.dart';
import 'header.dart';
import 'product_grid.dart';
import 'states.dart';
import 'stylist_loading.dart';

/// A part of the product page that loads recommendations once the shopper asks for them.
///
/// Give it a [Key] that changes with the product.
class StylzProductSection extends StatefulWidget {
  const StylzProductSection({
    super.key,
    required this.product,
    required this.prompt,
    required this.kicker,
    required this.title,
    required this.empty,
    required this.source,
    required this.clicked,
    required this.failed,
    required this.load,
    required this.shown,
    required this.builder,
  });

  final StylzProduct product;

  final String prompt;
  final String kicker;
  final String title;
  final Widget empty;

  /// What sign-in and the style profile are opened for.
  final String source;
  final StylzEvent clicked;
  final StylzEvent failed;
  final Future<StylzResults> Function(StylzSense sense) load;

  final StylzRecommendation Function(StylzSense sense, StylzResults results) shown;
  final Widget Function(StylzResults results, StylzRecommendation recommendation) builder;

  @override
  State<StylzProductSection> createState() => _StylzProductSectionState();
}

class _StylzProductSectionState extends State<StylzProductSection>
    with AutomaticKeepAliveClientMixin {
  bool _open = false;

  /// Keeps what was loaded while the shopper scrolls the product page.
  @override
  bool get wantKeepAlive => _open;

  Future<void> _start() async {
    final sense = StylzSenseScope.read(context)!;
    final productUrl = widget.product.productUrl;
    sense.events.track(widget.clicked, page: StylzPage.product, productUrl: productUrl);
    final session = sense.session;
    if (session.isSignedIn &&
        !await ensureStyleProfile(context, source: widget.source, productUrl: productUrl) &&
        session.isSignedIn) {
      return;
    }
    if (!mounted) return;
    setState(() => _open = true);
    updateKeepAlive();
  }

  /// Null once the shopper has left, so nothing is recorded as shown.
  Future<(StylzResults, StylzRecommendation)?> _load() async {
    final sense = StylzSenseScope.read(context)!;
    try {
      final results = await widget.load(sense);
      return mounted ? (results, widget.shown(sense, results)) : null;
    } on StylzException {
      if (mounted) {
        sense.events.track(
          widget.failed,
          page: StylzPage.product,
          productUrl: widget.product.productUrl,
        );
      }
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (!_open) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        child: StylzButton(widget.prompt, kind: StylzButtonKind.secondary, onPressed: _start),
      );
    }
    return ColoredBox(
      color: StylzTheme.of(context).surfaceMuted,
      child: StylzLoader<(StylzResults, StylzRecommendation)?>(
        load: _load,
        loading: _framed('Your stylist is picking your matches', const StylzStylistLoading()),
        isEmpty: (shown) => shown!.$1.isEmpty,
        empty: widget.empty,
        builder: (context, shown, _) {
          final (results, recommendation) = shown!;
          return ListenableBuilder(
            listenable: StylzSenseScope.read(context)!.session,
            builder: (context, _) => _framed(
              widget.title,
              widget.builder(results, recommendation),
              message: _isPersonal(context, results) ? 'Personalised using your profile.' : null,
              announcement: results.grouped
                  ? countOf(results.categories.length, 'look', 'looks')
                  : countOf(results.items.length, 'piece', 'pieces'),
            ),
          );
        },
      ),
    );
  }

  static bool _isPersonal(BuildContext context, StylzResults results) =>
      StylzSenseScope.read(context)!.session.isSignedIn &&
      [
        ...results.items,
        for (final category in results.categories) ...category.items,
      ].any((item) => item.overallScore != null);

  Widget _framed(String title, Widget child, {String? message, String? announcement}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StylzHeader(
              kicker: widget.kicker,
              title: title,
              message: message,
              announcement: announcement,
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      );
}
