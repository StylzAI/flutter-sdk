import 'dart:async';

import '../errors.dart';
import '../flows.dart';
import '../material.dart';
import '../scope.dart';
import '../theme.dart';
import 'button.dart';

/// Shown while something loads. [message] says what's happening when it takes more than a moment.
class StylzLoading extends StatelessWidget {
  const StylzLoading({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) => _Centred(
        children: [
          CircularProgressIndicator(semanticsLabel: message ?? 'Loading'),
          if (message case final message?)
            ExcludeSemantics(
              child: Text(
                message,
                style: StylzTheme.of(context).bodyMuted,
                textAlign: TextAlign.center,
              ),
            ),
        ],
      );
}

/// Shown when there's nothing to show.
class StylzEmpty extends StatelessWidget {
  const StylzEmpty({
    super.key,
    required this.title,
    this.message,
    this.icon,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final IconData? icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return _Centred(
      children: [
        if (icon != null) ExcludeSemantics(child: Icon(icon, size: 36, color: theme.textMuted)),
        Text(title, style: theme.title, textAlign: TextAlign.center),
        if (message case final message?)
          Text(message, style: theme.bodyMuted, textAlign: TextAlign.center),
        if (actionLabel case final label? when onAction != null)
          StylzButton(label, onPressed: onAction, expand: false),
      ],
    );
  }
}

/// Shown when something failed. When the shopper has to sign in again it offers that, then calls [onRetry]. When
/// the server says how long to wait, trying again waits for that.
class StylzErrorView extends StatefulWidget {
  const StylzErrorView({super.key, required this.error, this.onRetry});

  final Object error;
  final VoidCallback? onRetry;

  @override
  State<StylzErrorView> createState() => _StylzErrorViewState();
}

class _StylzErrorViewState extends State<StylzErrorView> {
  Timer? _timer;
  int _secondsLeft = 0;

  @override
  void initState() {
    super.initState();
    _startWait();
  }

  @override
  void didUpdateWidget(StylzErrorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.error != widget.error) _startWait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startWait() {
    _timer?.cancel();
    final error = widget.error;
    _secondsLeft = error is StylzException ? error.retryAfter?.inSeconds ?? 0 : 0;
    if (_secondsLeft == 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(() => _secondsLeft--);
      if (_secondsLeft == 0) timer.cancel();
    });
  }

  String get _retryLabel => switch (_secondsLeft) {
        0 => 'Try again',
        <= 90 => 'Try again in $_secondsLeft s',
        _ => 'Try again in ${(_secondsLeft / 60).ceil()} min',
      };

  @override
  Widget build(BuildContext context) {
    final error = widget.error;
    final onRetry = widget.onRetry;
    final signIn = error is StylzException && error.kind == StylzErrorKind.signInNeeded;
    return _Centred(
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            StylzException.messageFor(error),
            style: StylzTheme.of(context).body,
            textAlign: TextAlign.center,
          ),
        ),
        if (onRetry != null)
          StylzButton(
            signIn ? 'Sign in' : _retryLabel,
            kind: StylzButtonKind.secondary,
            expand: false,
            onPressed: signIn
                ? () async {
                    if (await ensureSignedIn(context, source: 'expired')) onRetry();
                  }
                : _secondsLeft > 0
                    ? null
                    : onRetry,
          ),
      ],
    );
  }
}

/// Loads something and shows the loading, empty, error or finished state.
///
/// Give it a [Key] that changes with what it loads, so it starts again for a different product.
class StylzLoader<T> extends StatefulWidget {
  const StylzLoader({
    super.key,
    required this.load,
    required this.builder,
    this.isEmpty,
    this.empty = const SizedBox.shrink(),
    this.loading = const StylzLoading(),
  });

  final Future<T> Function() load;

  /// [reload] runs [load] again.
  final Widget Function(BuildContext context, T value, VoidCallback reload) builder;
  final bool Function(T value)? isEmpty;
  final Widget empty;
  final Widget loading;

  @override
  State<StylzLoader<T>> createState() => _StylzLoaderState<T>();
}

class _StylzLoaderState<T> extends State<StylzLoader<T>> {
  late Future<T> _future = _load();

  Future<T> _load() async {
    final sense = StylzSenseScope.read(context);
    try {
      return await widget.load();
    } catch (error, stackTrace) {
      if (error is! StylzException) sense?.report(error, stackTrace);
      rethrow;
    }
  }

  void _reload() => setState(() {
        _future = _load();
      });

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) return widget.loading;
          if (snapshot.error case final error?) {
            return StylzErrorView(error: error, onRetry: _reload);
          }
          final value = snapshot.data as T;
          if (widget.isEmpty?.call(value) ?? false) return widget.empty;
          return widget.builder(context, value, _reload);
        },
      );
}

class _Centred extends StatelessWidget {
  const _Centred({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final (index, child) in children.indexed) ...[
                if (index > 0) const SizedBox(height: 14),
                child,
              ],
            ],
          ),
        ),
      );
}
