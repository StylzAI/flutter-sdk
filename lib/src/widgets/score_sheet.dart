import 'dart:async';

import '../errors.dart';
import '../events/event_names.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../navigation.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import 'button.dart';
import 'header.dart';
import 'image.dart';
import 'states.dart';
import 'stylist_loading.dart';

/// Where the shopper tapped a score, as the dashboard names it.
enum StylzScoreSurface {
  productPage('product'),
  catalogue('catalog'),
  recommendation('recommendation_card');

  const StylzScoreSurface(this.wireName);

  final String wireName;
}

/// Opens [product]'s outfit score, asking the shopper to sign in and finish their style profile first when needed.
///
/// Completes once the sheet is open or the shopper has backed out.
Future<void> openOutfitScore(
  BuildContext context,
  StylzProduct product, {
  required StylzPage page,
  required StylzScoreSurface surface,
}) async {
  final sense = StylzSenseScope.read(context);
  if (sense == null) return;
  sense.events.track(
    StylzEvent.scoreBadgeClick,
    page: page,
    productUrl: product.productUrl,
    data: {'surface': surface.wireName},
  );
  if (!await _profileReady(context, product)) return;
  if (!context.mounted) return;
  unawaited(_showScore(context, sense, product, page: page, surface: surface));
}

Future<bool> _profileReady(BuildContext context, StylzProduct product) =>
    ensureStyleProfile(context, source: 'score_badge', productUrl: product.productUrl);

Future<void> _showScore(
  BuildContext context,
  StylzSense sense,
  StylzProduct product, {
  required StylzPage page,
  required StylzScoreSurface surface,
}) async {
  final addToBag = surface == StylzScoreSurface.productPage ? sense.host.addToBag : null;
  final shop = await showStylzSheet<bool>(
    context,
    title: 'Your unique outfit score',
    builder: (context) => _ScoreSheet(
      product: product,
      page: page,
      canShop: surface != StylzScoreSurface.productPage || addToBag != null,
    ),
  );
  if (shop != true || !context.mounted) return;
  try {
    if (addToBag == null) {
      sense.host.openProduct(context, product);
    } else if (await addToBag(context, product)) {
      sense.events.addedToBag(product, page: page);
    }
  } catch (error, stackTrace) {
    sense.report(error, stackTrace);
  }
}

class _ScoreSheet extends StatelessWidget {
  const _ScoreSheet({required this.product, required this.page, required this.canShop});

  final StylzProduct product;
  final StylzPage page;
  final bool canShop;

  Future<StylzOutfitScore> _load(BuildContext context) async {
    final sense = StylzSenseScope.read(context)!;
    if (!sense.session.isSignedIn) throw StylzException.signInNeeded;
    if (!sense.session.isProfileComplete && !await _profileReady(context, product)) {
      throw sense.session.isSignedIn
          ? const StylzException(
              StylzErrorKind.invalid, 'Finish your style profile to see your score.')
          : StylzException.signInNeeded;
    }
    return sense.scores.load(product, page: page);
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Built around your fit, your colours, your style.',
            style: StylzTheme.of(context).bodyMuted,
          ),
          const SizedBox(height: 16),
          StylzLoader<StylzOutfitScore>(
            load: () => _load(context),
            loading: Column(
              children: [
                _Overall(product: product),
                const StylzStylistLoading(),
              ],
            ),
            isEmpty: (score) => score.overallScore == null,
            empty: Column(
              children: [
                _Overall(product: product),
                const StylzEmpty(
                  title: "We couldn't score this piece just yet.",
                  message: 'Please try another.',
                ),
              ],
            ),
            builder: (context, score, _) => _Result(
              product: product,
              score: score,
              canShop: canShop,
            ),
          ),
        ],
      );
}

class _Result extends StatelessWidget {
  const _Result({required this.product, required this.score, required this.canShop});

  final StylzProduct product;
  final StylzOutfitScore score;
  final bool canShop;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Overall(product: product, score: score.overallScore),
        const SizedBox(height: 16),
        if (score.feedback case final feedback?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(feedback, style: theme.label, textAlign: TextAlign.center),
          ),
        if (score.style case final style?)
          Text('Style · $style', style: theme.smallMuted, textAlign: TextAlign.center),
        if (score.idealFor case final idealFor?)
          Text('Ideal for · $idealFor', style: theme.smallMuted, textAlign: TextAlign.center),
        for (final component in score.components) ...[
          for (final metric in component.metrics) _MetricRow(metric),
          if (component.suggestion case final suggestion?)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: StylzPanel(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Suggestions', style: theme.small.copyWith(fontWeight: FontWeight.w600)),
                    Text(suggestion, style: theme.small),
                  ],
                ),
              ),
            ),
        ],
        if (canShop)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: StylzButton(
              'Choose size & shop',
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ),
      ],
    );
  }
}

/// The piece being scored, with its overall score once that is known.
class _Overall extends StatelessWidget {
  const _Overall({required this.product, this.score});

  final StylzProduct product;
  final int? score;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final ring = switch (score) {
      final score? => Semantics(
          container: true,
          liveRegion: true,
          child: _ScoreRing(score, size: 84, style: theme.title, label: '$score%'),
        ),
      null => null,
    };
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final piece = Row(
      children: [
        ExcludeSemantics(
          child: ClipRRect(
            borderRadius: theme.corners,
            child: SizedBox(width: 66, height: 88, child: StylzImage(product.imageUrl)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (product.title case final title?)
                Text(title, style: theme.label, maxLines: 3, overflow: TextOverflow.ellipsis),
              Text('Your selected piece', style: theme.smallMuted),
            ],
          ),
        ),
        if (ring != null && !largeText)
          Padding(padding: const EdgeInsets.only(left: 12), child: ring),
      ],
    );
    return StylzPanel(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          piece,
          if (ring != null && largeText)
            Padding(padding: const EdgeInsets.only(top: 12), child: ring),
        ],
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow(this.metric);

  final StylzScoreMetric metric;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(metric.name ?? 'Score', style: theme.label),
                  if (metric.description case final description?)
                    Text(description, style: theme.smallMuted),
                ],
              ),
            ),
            if (metric.score case final score?)
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: _ScoreRing(score, size: 52, style: theme.label, label: '$score'),
              ),
          ],
        ),
      ),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  const _ScoreRing(this.score, {required this.size, required this.style, required this.label});

  final int score;
  final double size;
  final TextStyle style;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Semantics(
      label: '$score percent',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: MediaQuery.textScalerOf(context).scale(size),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: score.clamp(0, 100) / 100,
              strokeWidth: size / 14,
              color: theme.accent,
              backgroundColor: theme.border,
            ),
            Center(child: Text(label, style: style)),
          ],
        ),
      ),
    );
  }
}
