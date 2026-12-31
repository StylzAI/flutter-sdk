import '../errors.dart';
import '../flows.dart';
import '../material.dart';
import '../photos.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import 'button.dart';
import 'header.dart';

/// The content of a step, with its buttons pinned below while there's room for both.
class StylzStepBody extends StatefulWidget {
  const StylzStepBody({super.key, required this.child, this.footer = const []});

  final Widget child;
  final List<Widget> footer;

  @override
  State<StylzStepBody> createState() => _StylzStepBodyState();
}

class _StylzStepBodyState extends State<StylzStepBody> {
  final _footerKey = GlobalKey();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
          final pinned = constraints.maxHeight >= 340 * textScale;
          final footer = KeyedSubtree(
            key: _footerKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, item) in widget.footer.indexed) ...[
                  if (index > 0) const SizedBox(height: 8),
                  item,
                ],
              ],
            ),
          );
          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: StylzReadable(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        widget.child,
                        if (!pinned) ...[const SizedBox(height: 20), footer],
                      ],
                    ),
                  ),
                ),
              ),
              if (pinned)
                StylzReadable(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: footer,
                ),
            ],
          );
        },
      );
}

/// Says beside a button why its action failed. When the shopper has to sign in again it offers that, then calls
/// [onSignedIn].
class StylzErrorText extends StatefulWidget {
  const StylzErrorText(this.error, {super.key, this.onSignedIn});

  final Object error;
  final VoidCallback? onSignedIn;

  @override
  State<StylzErrorText> createState() => _StylzErrorTextState();
}

class _StylzErrorTextState extends State<StylzErrorText> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    final signIn = error is StylzException && error.kind == StylzErrorKind.signInNeeded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            explainError(error),
            style: StylzTheme.of(context).body.copyWith(color: StylzTheme.error),
          ),
        ),
        if (signIn && widget.onSignedIn != null)
          StylzButton(
            'Sign in',
            kind: StylzButtonKind.text,
            onPressed: () async {
              if (await ensureSignedIn(context, source: 'expired')) widget.onSignedIn!();
            },
          ),
      ],
    );
  }
}

String explainError(Object error) => switch (error) {
      StylzException(kind: StylzErrorKind.tooManyRequests, :final retryAfter?) =>
        "That's a lot of tries. You can try again in ${waitInWords(retryAfter)}.",
      _ => StylzException.messageFor(error),
    };

String waitInWords(Duration wait) {
  final (count, unit) = switch (wait.inSeconds) {
    final seconds when seconds <= 90 => (seconds, 'second'),
    final seconds when seconds <= 90 * 60 => ((seconds / 60).ceil(), 'minute'),
    final seconds => ((seconds / 3600).ceil(), 'hour'),
  };
  return '$count $unit${count == 1 ? '' : 's'}';
}

/// Takes or chooses a photo, and turns a failure the picker didn't explain into one the shopper can read.
Future<StylzPhoto?> pickPhoto(StylzSense sense, StylzPhotoSource source, StylzPhotoUse use) async {
  try {
    return await sense.photos.pick(source, use);
  } on StylzException {
    rethrow;
  } catch (error, stackTrace) {
    sense.report(error, stackTrace);
    throw const StylzException(
      StylzErrorKind.photoRejected,
      "We couldn't open that photo. Please try another.",
    );
  }
}
