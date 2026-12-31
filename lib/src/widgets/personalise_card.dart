import 'dart:async';

import '../config.dart';
import '../material.dart';
import '../scope.dart';
import '../theme.dart';
import 'button.dart';
import 'header.dart';

/// Invites the shopper to complete their style profile.
class StylzPersonaliseCard extends StatelessWidget {
  const StylzPersonaliseCard({
    super.key,
    required this.title,
    required this.onPersonalise,
    this.note,
  });

  final String title;
  final FutureOr<void> Function() onPersonalise;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final sense = StylzSenseScope.maybeOf(context)!;
    final unlocked = [
      if (sense.has(StylzFeature.outfitScoreCatalog)) 'match scores',
      if (sense.has(StylzFeature.justForYou)) 'Just for You picks',
    ];
    final reward = unlocked.isEmpty ? 'personal picks' : unlocked.join(' and ');
    final partnerLogin = sense.host.signIn != null;
    final firstStep = partnerLogin ? 'Sign in' : 'Mobile';
    return StylzPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StylzHeader(
            kicker: 'A little more you',
            title: title,
            message: partnerLogin
                ? 'Sign in and add your body shape and face scan to unlock your $reward.'
                : 'Unlock your $reward with a verified mobile, body shape and face scan.',
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: sense.session,
            builder: (context, _) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Step(sense.session.isSignedIn ? '✓ $firstStep' : '1 $firstStep'),
                const _Step('2 Body shape'),
                const _Step('3 Face scan'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          StylzButton('Make these picks personal', onPressed: onPersonalise),
          if (note case final note?)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(note, style: theme.smallMuted, textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: theme.surface,
        shape: StadiumBorder(side: BorderSide(color: theme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        child: Text(label, style: theme.small),
      ),
    );
  }
}
