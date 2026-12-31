import 'events/event_names.dart';
import 'material.dart';
import 'scope.dart';
import 'theme.dart';

/// Opens an SDK screen over the whole app, on the partner app's own navigator. Does nothing while the SDK is off.
Future<T?> openStylzPage<T>(
  BuildContext context, {
  required StylzPage page,
  required WidgetBuilder builder,
}) async {
  final sense = StylzSenseScope.read(context);
  if (sense == null || !sense.isOn) return null;
  return Navigator.of(context, rootNavigator: true).push<T>(MaterialPageRoute(
    settings: RouteSettings(name: page.path),
    builder: (context) => StylzSenseScope(
      sense: sense,
      child: StylzGate(builder: (context, _) => builder(context)),
    ),
  ));
}

/// Closes the SDK page or sheet at [context], including any steps it added to the back button. Does nothing when the
/// shopper has already left it.
void closeStylzPage<T>(BuildContext context, [T? result]) {
  if (!context.mounted) return;
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return;
  final navigator = Navigator.of(context);
  while (route.willHandlePopInternally) {
    navigator.pop();
  }
  navigator.pop(result);
}

/// Opens a bottom sheet in the partner's look. Does nothing while the SDK is off.
///
/// The sheet grows with its content, scrolls when that is taller than the screen, and stays above the keyboard.
Future<T?> showStylzSheet<T>(
  BuildContext context, {
  required String title,
  required WidgetBuilder builder,
}) async {
  final sense = StylzSenseScope.read(context);
  if (sense == null || !sense.isOn) return null;
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 250),
    transitionBuilder: (context, animation, _, child) => SlideTransition(
      position: animation.drive(
        Tween(begin: const Offset(0, 1), end: Offset.zero)
            .chain(CurveTween(curve: Curves.easeOutCubic)),
      ),
      child: child,
    ),
    pageBuilder: (context, _, __) => StylzSenseScope(
      sense: sense,
      child: StylzGate(
        builder: (context, _) => _Sheet(title: title, child: Builder(builder: builder)),
      ),
    ),
  );
}

/// Shows [message] over the whole app until [work] ends. Going back closes it early and leaves [work] running.
Future<void> showStylzProgress(
  BuildContext context, {
  required String message,
  required Future<void> work,
}) async {
  final sense = StylzSenseScope.read(context)!;
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = RawDialogRoute<void>(
    barrierDismissible: false,
    barrierColor: Colors.black54,
    pageBuilder: (context, _, __) => StylzSenseScope(
      sense: sense,
      child: StylzGate(builder: (context, _) => _Progress(message)),
    ),
  );
  try {
    await Future.any([work, navigator.push(route)]);
  } finally {
    if (route.isActive) navigator.removeRoute(route);
  }
}

class _Progress extends StatelessWidget {
  const _Progress(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Material(
          color: theme.surface,
          borderRadius: theme.corners,
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ExcludeSemantics(child: CircularProgressIndicator()),
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Text(message, style: theme.body, textAlign: TextAlign.center),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final corner = Radius.circular(theme.cornerRadius * 2);
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Material(
            color: theme.surface,
            borderRadius: BorderRadius.vertical(top: corner),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(header: true, child: Text(title, style: theme.title)),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ],
                    ),
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                      child: child,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
