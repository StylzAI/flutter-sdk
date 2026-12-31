import '../config.dart';
import '../errors.dart';
import '../events/event_names.dart';
import '../events/events.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/header.dart';
import '../widgets/page_frame.dart';
import '../widgets/personalise_card.dart';
import '../widgets/product_grid.dart';
import '../widgets/results_view.dart';
import '../widgets/states.dart';

/// Products picked for the shopper's style profile. `StylzPages.openJustForYou` opens it, signed in or not.
class StylzJustForYouScreen extends StatefulWidget {
  const StylzJustForYouScreen({super.key});

  @override
  State<StylzJustForYouScreen> createState() => _StylzJustForYouScreenState();
}

class _StylzJustForYouScreenState extends State<StylzJustForYouScreen> {
  late final StylzSense _sense = StylzSenseScope.read(context)!;
  bool _profileNeeded = false;
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _sense.events.track(StylzEvent.justForYouView, page: StylzPage.justForYou);
  }

  /// Null when the style profile still has to be completed.
  Future<(StylzResults, StylzRecommendation)?> _load() async {
    final session = _sense.session;
    _profileNeeded = false;
    if (!session.isProfileComplete) {
      try {
        await session.loadProfile();
        _profileNeeded = !session.isProfileComplete;
        if (_profileNeeded) return null;
      } on StylzException catch (error) {
        if (error.kind == StylzErrorKind.signInNeeded) rethrow;
      }
    }
    final results = await _sense.api.forYou();
    if (!mounted) return null;
    final recommendation = _sense.events.resultsShown(
      StylzEvent.justForYouResults,
      results,
      page: StylzPage.justForYou,
    );
    return (results, recommendation);
  }

  Future<void> _personalise() async {
    final complete = await ensureStyleProfile(context, source: 'just_for_you');
    if (complete && mounted && _profileNeeded) setState(() => _round++);
  }

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        scrolls: false,
        child: ListenableBuilder(
          listenable: _sense.session,
          builder: (context, _) {
            if (!_sense.session.isSignedIn) return _Invitation(onPersonalise: _personalise);
            return StylzLoader<(StylzResults, StylzRecommendation)?>(
              key: ValueKey(_round),
              load: _load,
              loading: const StylzLoading(message: 'Your stylist is picking your matches'),
              isEmpty: (picks) => picks != null && picks.$1.isEmpty,
              empty: const StylzEmpty(
                title: 'No picks yet',
                message:
                    'Once your style profile is set up, your personalised edit will appear here.',
              ),
              builder: (context, picks, _) {
                if (picks == null) return _Invitation(onPersonalise: _personalise);
                final (results, recommendation) = picks;
                return StylzResultsView(
                  key: ValueKey(recommendation.id),
                  header: _PicksHeader(count: results.items.length),
                  results: results,
                  recommendation: recommendation,
                  page: StylzPage.justForYou,
                );
              },
            );
          },
        ),
      );
}

class _PicksHeader extends StatelessWidget {
  const _PicksHeader({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final scores = StylzSenseScope.read(context)!.has(StylzFeature.outfitScoreCatalog);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StylzHeader(
          kicker: 'Just for you',
          title: 'Picked around you.',
          message: 'Your verified profile unlocks personal picks'
              '${scores ? ' and style match scores' : ''}.',
          announcement: countOf(count, 'piece', 'pieces'),
        ),
        const SizedBox(height: 14),
        StylzPanel(
          padding: const EdgeInsets.all(12),
          child: Text(
            '✓ Profile complete · Personal recommendations enabled',
            style: StylzTheme.of(context).small,
          ),
        ),
      ],
    );
  }
}

class _Invitation extends StatelessWidget {
  const _Invitation({required this.onPersonalise});

  final Future<void> Function() onPersonalise;

  @override
  Widget build(BuildContext context) {
    final sense = StylzSenseScope.read(context)!;
    final scores = sense.has(StylzFeature.outfitScoreCatalog);
    final firstStep = sense.host.signIn == null ? 'Add your mobile,' : 'Sign in and add your';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: StylzReadable(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StylzHeader(
              kicker: 'Just for you',
              title: 'Your style deserves its own edit.',
              message: '$firstStep body shape and face scan to unlock this section'
                  '${scores ? ' and your personal match scores' : ''}.',
            ),
            const SizedBox(height: 20),
            StylzPersonaliseCard(
              title: 'Unlock your personal style edit.',
              note: 'Required for Just for You. General search stays open.',
              onPersonalise: onPersonalise,
            ),
            if (sense.has(StylzFeature.search)) ...[
              const SizedBox(height: 12),
              StylzButton(
                'Keep exploring without a profile',
                kind: StylzButtonKind.secondary,
                onPressed: () => sense.openSearch(context),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
