import '../material.dart';
import '../scope.dart';
import '../theme.dart';
import 'header.dart';

/// A try-on as large as the screen allows, which can be zoomed, with [actions] below it or beside it in landscape.
class StylzPictureView extends StatelessWidget {
  const StylzPictureView({
    super.key,
    required this.url,
    required this.label,
    this.actions = const [],
  });

  final String url;

  final String label;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final beside = constraints.maxWidth > constraints.maxHeight;
          final theme = StylzTheme.of(context);
          return Flex(
            direction: beside ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ColoredBox(
                  color: theme.surfaceMuted,
                  child: _ZoomablePicture(url: url, label: label),
                ),
              ),
              ConstrainedBox(
                constraints: beside
                    ? BoxConstraints(maxWidth: constraints.maxWidth * 0.4)
                    : BoxConstraints(maxHeight: constraints.maxHeight * 0.6),
                child: SingleChildScrollView(
                  child: StylzReadable(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final action in actions) ...[action, const SizedBox(height: 8)],
                        Text(
                          'A visual preview, not a fit or size guarantee.',
                          style: theme.smallMuted,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
}

class _ZoomablePicture extends StatefulWidget {
  const _ZoomablePicture({required this.url, required this.label});

  final String url;
  final String label;

  @override
  State<_ZoomablePicture> createState() => _ZoomablePictureState();
}

class _ZoomablePictureState extends State<_ZoomablePicture> {
  static const _doubleTapZoom = 2.5;

  final _view = TransformationController();
  Offset _tapped = Offset.zero;

  @override
  void dispose() {
    _view.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_view.value != Matrix4.identity()) {
      _view.value = Matrix4.identity();
      return;
    }
    final shift = -_tapped * (_doubleTapZoom - 1);
    _view.value = Matrix4.diagonal3Values(_doubleTapZoom, _doubleTapZoom, 1)
      ..setTranslationRaw(shift.dx, shift.dy, 0);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onDoubleTapDown: (details) => _tapped = details.localPosition,
        onDoubleTap: _toggleZoom,
        excludeFromSemantics: true,
        child: InteractiveViewer(
          transformationController: _view,
          maxScale: 4,
          child: Semantics(
            liveRegion: true,
            child: Image(
              image: StylzSenseScope.read(context)!.imageProvider(widget.url),
              width: double.infinity,
              height: double.infinity,
              fit: BoxFit.contain,
              semanticLabel: widget.label,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const Center(child: CircularProgressIndicator(semanticsLabel: 'Loading')),
              errorBuilder: (context, error, stackTrace) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      "This picture can't be shown any more.",
                      style: StylzTheme.of(context).body,
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
