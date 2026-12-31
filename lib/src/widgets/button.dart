import 'dart:async';

import '../material.dart';
import '../scope.dart';
import '../theme.dart';

enum StylzButtonKind { primary, secondary, text }

/// A button in the partner's look. While the future from [onPressed] runs it shows progress and ignores taps.
class StylzButton extends StatefulWidget {
  const StylzButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.kind = StylzButtonKind.primary,
    this.icon,
    this.busy = false,
    this.expand = true,
  });

  final String label;

  /// Null disables the button.
  final FutureOr<void> Function()? onPressed;
  final StylzButtonKind kind;
  final IconData? icon;

  /// Shows progress for work the button didn't start itself.
  final bool busy;

  /// Fills the width available.
  final bool expand;

  @override
  State<StylzButton> createState() => _StylzButtonState();
}

class _StylzButtonState extends State<StylzButton> {
  bool _running = false;

  Future<void> _press() async {
    final sense = StylzSenseScope.read(context);
    try {
      final result = widget.onPressed!();
      if (result is! Future<void>) return;
      setState(() => _running = true);
      await result;
    } catch (error, stackTrace) {
      sense?.report(error, stackTrace);
    } finally {
      if (mounted && _running) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final busy = widget.busy || _running;
    final (background, foreground) = switch (widget.kind) {
      StylzButtonKind.primary => (theme.primary, theme.onPrimary),
      StylzButtonKind.secondary => (theme.surface, theme.text),
      StylzButtonKind.text => (Colors.transparent, theme.text),
    };
    final style = ButtonStyle(
      minimumSize: WidgetStatePropertyAll(Size(widget.expand ? double.infinity : 48, 48)),
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
      textStyle: WidgetStatePropertyAll(theme.label),
      elevation: const WidgetStatePropertyAll(0),
      foregroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled) && !busy ? theme.textMuted : foreground,
      ),
      backgroundColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.disabled) && !busy && widget.kind == StylzButtonKind.primary
                ? theme.surfaceMuted
                : background,
      ),
      shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: theme.corners)),
      side: widget.kind == StylzButtonKind.secondary
          ? WidgetStatePropertyAll(BorderSide(color: theme.border))
          : null,
    );
    return Semantics(
      liveRegion: busy,
      child: TextButton(
        style: style,
        onPressed: widget.onPressed == null || busy ? null : _press,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (busy)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 10),
                child: SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: foreground,
                    semanticsLabel: 'Working',
                  ),
                ),
              )
            else if (widget.icon != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Icon(widget.icon, size: 20),
              ),
            Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}
