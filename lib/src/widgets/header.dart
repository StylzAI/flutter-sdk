import '../material.dart';
import '../theme.dart';

/// The opening lines of a page or section.
class StylzHeader extends StatelessWidget {
  const StylzHeader({
    super.key,
    this.kicker,
    required this.title,
    this.message,
    this.announcement,
  });

  /// The small line above the title.
  final String? kicker;
  final String title;
  final String? message;

  /// Read out with the title once it appears, such as how many products were found.
  final String? announcement;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final announcement = this.announcement;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kicker case final kicker?)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              kicker.toUpperCase(),
              semanticsLabel: kicker,
              style: theme.small.copyWith(
                color: theme.accent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
          ),
        Semantics(
          container: true,
          header: true,
          liveRegion: announcement != null,
          child: Text(
            title,
            style: theme.heading,
            semanticsLabel: announcement == null ? null : '$title $announcement',
          ),
        ),
        if (message case final message?)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(message, style: theme.bodyMuted),
          ),
      ],
    );
  }
}

/// Keeps text, fields and buttons from stretching across a tablet.
class StylzReadable extends StatelessWidget {
  const StylzReadable({
    super.key,
    this.alignment = Alignment.topCenter,
    this.padding = EdgeInsets.zero,
    required this.child,
  });

  final Alignment alignment;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: alignment,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(padding: padding, child: child),
        ),
      );
}

/// A tinted box that sets something apart from the rest of the page.
class StylzPanel extends StatelessWidget {
  const StylzPanel({super.key, required this.child, this.padding = const EdgeInsets.all(16)});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: theme.surfaceMuted, borderRadius: theme.corners),
      child: Padding(padding: padding, child: SizedBox(width: double.infinity, child: child)),
    );
  }
}
