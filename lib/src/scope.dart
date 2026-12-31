import 'config.dart';
import 'material.dart';
import 'stylz_sense.dart';
import 'theme.dart';

/// Makes [sense] available to the SDK widgets below it, and starts it. Put it above the app's `MaterialApp`, or
/// in its `builder`.
class StylzSenseScope extends StatefulWidget {
  const StylzSenseScope({super.key, required this.sense, required this.child});

  final StylzSense sense;
  final Widget child;

  /// The SDK for this part of the app, or null outside a scope. Rebuilds the caller when the SDK turns on.
  static StylzSense? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_InheritedSense>()?.notifier;

  /// Like [maybeOf] without rebuilding, for tap handlers and `initState`.
  static StylzSense? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_InheritedSense>()?.notifier;

  @override
  State<StylzSenseScope> createState() => _StylzSenseScopeState();
}

class _StylzSenseScopeState extends State<StylzSenseScope> {
  @override
  void initState() {
    super.initState();
    widget.sense.start();
  }

  @override
  void didUpdateWidget(StylzSenseScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sense != widget.sense) widget.sense.start();
  }

  @override
  Widget build(BuildContext context) =>
      _InheritedSense(notifier: widget.sense, child: widget.child);
}

class _InheritedSense extends InheritedNotifier<StylzSense> {
  const _InheritedSense({required super.notifier, required super.child});
}

/// Wraps every widget and screen the SDK offers. It draws nothing while the SDK or [feature] is off, and
/// otherwise builds [builder] in the partner's look.
class StylzGate extends StatelessWidget {
  const StylzGate({super.key, this.feature, required this.builder});

  final StylzFeature? feature;
  final Widget Function(BuildContext context, StylzSense sense) builder;

  @override
  Widget build(BuildContext context) {
    const nothing = SizedBox.shrink();
    final sense = StylzSenseScope.maybeOf(context);
    if (sense == null || !sense.isOn) return nothing;
    if (feature case final feature? when !sense.has(feature)) return nothing;
    final body = Builder(builder: (context) {
      try {
        return builder(context, sense);
      } catch (error, stackTrace) {
        sense.report(error, stackTrace);
        return nothing;
      }
    });
    if (StylzTheme.maybeOf(context) != null) return body;
    return StylzThemed(
      theme: sense.themeWith(appFont: appFontAt(context)),
      child: body,
    );
  }
}
