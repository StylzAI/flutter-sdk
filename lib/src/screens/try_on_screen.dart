import 'dart:async';
import 'dart:math';

import '../errors.dart';
import '../events/event_names.dart';
import '../material.dart';
import '../models.dart';
import '../navigation.dart';
import '../photos.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../try_ons.dart';
import '../widgets/button.dart';
import '../widgets/header.dart';
import '../widgets/image.dart';
import '../widgets/page_frame.dart';
import '../widgets/picture_view.dart';
import '../widgets/states.dart';
import '../widgets/step_parts.dart';

const _kicker = 'Pro try-on';

/// Shows [product] on the shopper's own photo. `openTryOn` opens it for a signed-in shopper.
class StylzTryOnScreen extends StatefulWidget {
  const StylzTryOnScreen({super.key, required this.product});

  final StylzProduct product;

  @override
  State<StylzTryOnScreen> createState() => _StylzTryOnScreenState();
}

class _StylzTryOnScreenState extends State<StylzTryOnScreen> {
  late final StylzSense _sense = StylzSenseScope.read(context)!;

  StylzTryOnRun? _run;
  String? _picture;
  StylzException? _failure;

  StylzException? _photoProblem;
  StylzTryOnPhoto? _lastPhoto;

  /// Returns false when this product can't be tried on.
  Future<bool> _open() async {
    if (_sense.tryOns.running(widget.product) case final run?) {
      _run = run;
      unawaited(_follow(run));
      return true;
    }
    if (widget.product.imageUrl == null) return false;
    try {
      if (!await _sense.api.tryOnAvailable()) return false;
    } on StylzException catch (error) {
      if (error.kind == StylzErrorKind.unavailable) return false;
      rethrow;
    }
    try {
      final last = await _sense.api.lastTryOn(widget.product);
      if (mounted) setState(() => _picture = last);
    } on StylzException catch (error) {
      if (error.kind == StylzErrorKind.signInNeeded) rethrow;
    }
    return true;
  }

  void _start(StylzTryOnPhoto photo) {
    final run = _sense.tryOns.start(photo, widget.product);
    setState(() {
      _run = run;
      _picture = null;
      _failure = null;
      _photoProblem = null;
    });
    unawaited(_follow(run));
  }

  Future<void> _follow(StylzTryOnRun run) async {
    _lastPhoto = run.photo;
    final productUrl = widget.product.productUrl;
    try {
      final picture = await run.picture;
      if (!mounted) return;
      if (picture == null) throw StylzException.signInNeeded;
      _sense.events
        ..featureUsed(StylzEvent.tryOnSuccess, productUrl)
        ..track(StylzEvent.tryOnSuccess, page: StylzPage.tryOn, productUrl: productUrl);
      setState(() {
        _run = null;
        _picture = picture;
      });
    } on StylzException catch (error) {
      if (!mounted) return;
      if (error.kind != StylzErrorKind.signInNeeded) {
        _sense.events.track(StylzEvent.tryOnFailure, page: StylzPage.tryOn, productUrl: productUrl);
      }
      setState(() {
        _run = null;
        switch (error.kind) {
          case StylzErrorKind.invalid || StylzErrorKind.photoRejected:
            _photoProblem = error;
          case _:
            _failure = error;
        }
      });
    }
  }

  void _choosePhoto() => setState(() {
        _picture = null;
        _failure = null;
        _photoProblem = null;
      });

  Future<void> _addToBag() async {
    if (await _sense.host.addToBag!(context, widget.product)) {
      _sense.events.addedToBag(widget.product, page: StylzPage.tryOn);
    }
  }

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        title: _picture == null ? 'Try it on' : 'Your look, visualised.',
        scrolls: false,
        child: StylzLoader<bool>(
          load: _open,
          builder: (context, available, _) => available
              ? _content(context)
              : widget.product.imageUrl == null
                  ? const StylzEmpty(
                      icon: Icons.checkroom,
                      title: "There's no picture of this product to try on.",
                    )
                  : const StylzEmpty(
                      icon: Icons.checkroom,
                      title: "Try-on isn't available right now.",
                      message: 'Please try again later.',
                    ),
        ),
      );

  Widget _content(BuildContext context) {
    if (_run case final run?) return _Making(photo: run.photo);
    if (_picture case final picture?) {
      final name = widget.product.title;
      return StylzPictureView(
        url: picture,
        label: name == null ? 'Your try-on' : 'Your try-on of $name',
        actions: [
          if (_sense.host.addToBag != null) StylzButton('Add to bag', onPressed: _addToBag),
          StylzButton(
            'Use another photo',
            kind: StylzButtonKind.secondary,
            onPressed: _choosePhoto,
          ),
        ],
      );
    }
    if (_failure case final failure?) {
      return _Failed(
        error: failure,
        product: widget.product,
        onRetry: () => _start(_lastPhoto!),
        onChoosePhoto: _choosePhoto,
      );
    }
    return _Photos(
      key: ValueKey(_photoProblem),
      sense: _sense,
      product: widget.product,
      problem: _photoProblem,
      onChosen: _start,
    );
  }
}

class _ProductLine extends StatelessWidget {
  const _ProductLine(this.product);

  final StylzProduct product;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: theme.surfaceMuted, borderRadius: theme.corners),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: theme.corners,
              child: SizedBox(width: 54, height: 72, child: StylzImage(product.imageUrl)),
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
          ],
        ),
      ),
    );
  }
}

class _Photos extends StatefulWidget {
  const _Photos({
    super.key,
    required this.sense,
    required this.product,
    required this.problem,
    required this.onChosen,
  });

  final StylzSense sense;
  final StylzProduct product;
  final StylzException? problem;
  final void Function(StylzTryOnPhoto photo) onChosen;

  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  List<StylzTryOnPhoto> _photos = const [];
  StylzTryOnPhoto? _chosen;
  bool _adding = false;
  bool _uploading = false;
  String? _deletingId;
  late StylzException? _error = widget.problem;

  Future<List<StylzTryOnPhoto>> _load() async {
    _photos = await widget.sense.api.tryOnPhotos();
    _chosen = _photos.firstOrNull;
    if (mounted) setState(() {});
    return _photos;
  }

  Future<void> _add() async {
    if (_adding) return;
    _adding = true;
    try {
      final source = await showStylzSheet<StylzPhotoSource>(
        context,
        title: 'Add a photo',
        builder: (context) => const _PhotoGuide(),
      );
      if (source == null || !mounted) return;
      final photo = await pickPhoto(widget.sense, source, StylzPhotoUse.tryOn);
      if (photo == null || !mounted) return;
      setState(() {
        _uploading = true;
        _error = null;
      });
      final added = await widget.sense.api.uploadTryOnPhoto(photo);
      _photos = [added, ..._photos];
      _chosen = added;
    } on StylzException catch (error) {
      _error = error;
    } finally {
      _adding = false;
      _uploading = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _delete(StylzTryOnPhoto photo) async {
    if (_deletingId != null) return;
    final sure = await showStylzSheet<bool>(
      context,
      title: 'Remove this photo?',
      builder: (context) => _ConfirmDelete(photo),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _deletingId = photo.id;
      _error = null;
    });
    try {
      await widget.sense.api.deleteTryOnPhoto(photo.id);
      _photos = [
        for (final kept in _photos)
          if (kept.id != photo.id) kept,
      ];
      if (_chosen?.id == photo.id) _chosen = _photos.firstOrNull;
    } on StylzException catch (error) {
      _error = error;
    } finally {
      _deletingId = null;
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) => StylzStepBody(
        footer: [
          if (_error case final error?)
            StylzErrorText(error, onSignedIn: () => setState(() => _error = null)),
          StylzButton(
            'Generate my try-on',
            onPressed: _chosen == null || _uploading || _deletingId != null
                ? null
                : () => widget.onChosen(_chosen!),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const StylzHeader(kicker: _kicker, title: 'See the look on you.'),
            const SizedBox(height: 16),
            _ProductLine(widget.product),
            const SizedBox(height: 16),
            Text(
              'Choose a clear photo of yourself for this try-on.',
              style: StylzTheme.of(context).bodyMuted,
            ),
            const SizedBox(height: 16),
            StylzLoader<List<StylzTryOnPhoto>>(
              load: _load,
              loading: const StylzLoading(message: 'Loading your photos'),
              builder: (context, _, __) => _strip(context),
            ),
          ],
        ),
      );

  Widget _strip(BuildContext context) {
    final width = min(200.0, MediaQuery.textScalerOf(context).scale(120));
    final height = width * 4 / 3;
    final add = _AddPhoto(first: _photos.isEmpty, uploading: _uploading, onTap: _add);
    if (_photos.isEmpty) {
      return ConstrainedBox(constraints: BoxConstraints(minHeight: height), child: add);
    }
    return SizedBox(
      height: height,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _photos.length + 1,
        separatorBuilder: (context, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) => SizedBox(
          width: width,
          child: index == 0 ? add : _photo(context, index),
        ),
      ),
    );
  }

  Widget _photo(BuildContext context, int number) {
    final theme = StylzTheme.of(context);
    final photo = _photos[number - 1];
    final chosen = photo.id == _chosen?.id;
    void choose() => setState(() => _chosen = photo);
    return Stack(
      fit: StackFit.expand,
      children: [
        Semantics(
          container: true,
          inMutuallyExclusiveGroup: true,
          checked: chosen,
          label: 'Your photo $number of ${_photos.length}',
          onTap: choose,
          child: GestureDetector(
            onTap: choose,
            excludeFromSemantics: true,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: theme.corners,
                border: Border.all(
                  color: chosen ? theme.accent : theme.border,
                  width: chosen ? 3 : 1,
                ),
              ),
              child: ClipRRect(
                borderRadius: theme.corners,
                child: StylzImage(photo.imageUrl),
              ),
            ),
          ),
        ),
        Positioned(
          top: 0,
          right: 0,
          child: IconButton(
            tooltip: 'Remove photo $number',
            onPressed: () => _delete(photo),
            icon: DecoratedBox(
              decoration: const BoxDecoration(color: Colors.black54, shape: BoxShape.circle),
              child: Padding(
                padding: const EdgeInsets.all(5),
                child: photo.id == _deletingId
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                          semanticsLabel: 'Removing',
                        ),
                      )
                    : const Icon(Icons.close, size: 16, color: Colors.white),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AddPhoto extends StatelessWidget {
  const _AddPhoto({required this.first, required this.uploading, required this.onTap});

  final bool first;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return MergeSemantics(
      child: Semantics(
        button: true,
        liveRegion: uploading,
        child: Material(
          color: theme.surfaceMuted,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: theme.corners,
            side: BorderSide(color: theme.border),
          ),
          child: InkWell(
            onTap: uploading ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (uploading)
                    const SizedBox.square(dimension: 28, child: CircularProgressIndicator())
                  else
                    Icon(Icons.add_a_photo_outlined, size: 28, color: theme.accent),
                  const SizedBox(height: 8),
                  Text(
                    uploading
                        ? 'Uploading…'
                        : first
                            ? 'Choose your try-on photo'
                            : 'Add a photo',
                    style: theme.label,
                    textAlign: TextAlign.center,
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

class _PhotoGuide extends StatelessWidget {
  const _PhotoGuide();

  static const _tips = [
    'Stand facing the camera, with your whole body in view',
    'Use good light and a plain background',
    'Only you in the photo, in clothes that fit closely',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final tip in _tips)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check, size: 20, color: theme.accent),
                const SizedBox(width: 10),
                Expanded(child: Text(tip, style: theme.body)),
              ],
            ),
          ),
        const SizedBox(height: 10),
        StylzButton(
          'Take a photo',
          icon: Icons.photo_camera_outlined,
          onPressed: () => Navigator.of(context).pop(StylzPhotoSource.camera),
        ),
        const SizedBox(height: 8),
        StylzButton(
          'Choose a photo',
          kind: StylzButtonKind.secondary,
          icon: Icons.photo_library_outlined,
          onPressed: () => Navigator.of(context).pop(StylzPhotoSource.gallery),
        ),
      ],
    );
  }
}

class _ConfirmDelete extends StatelessWidget {
  const _ConfirmDelete(this.photo);

  final StylzTryOnPhoto photo;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: StylzTheme.of(context).corners,
              child: SizedBox(width: 120, height: 160, child: StylzImage(photo.imageUrl)),
            ),
          ),
          const SizedBox(height: 20),
          StylzButton('Delete', onPressed: () => Navigator.of(context).pop(true)),
          const SizedBox(height: 8),
          StylzButton(
            'Keep',
            kind: StylzButtonKind.secondary,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      );
}

/// Shown while a try-on is made. The server doesn't say how far along it is, so the bar slows as time passes and
/// never claims to be done.
class _Making extends StatefulWidget {
  const _Making({required this.photo});

  final StylzTryOnPhoto photo;

  @override
  State<_Making> createState() => _MakingState();
}

class _MakingState extends State<_Making> with SingleTickerProviderStateMixin {
  static const _longest = Duration(minutes: 3);

  // Preserved because the "reduce motion" setting would otherwise run it 20 times too fast.
  late final _clock = AnimationController(
    vsync: this,
    duration: _longest,
    animationBehavior: AnimationBehavior.preserve,
  )..forward();

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return StylzStepBody(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const StylzHeader(kicker: _kicker, title: 'Making your try-on'),
          const SizedBox(height: 16),
          AnimatedBuilder(
            animation: _clock,
            builder: (context, _) {
              final seconds = _clock.value * _longest.inSeconds;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: LinearProgressIndicator(
                      value: 1 - exp(-seconds / 30),
                      backgroundColor: theme.surfaceMuted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Semantics(
                    container: true,
                    liveRegion: true,
                    child: Text(
                      seconds < 60
                          ? 'This usually takes 20 to 60 seconds.'
                          : 'This is taking longer than usual. Still working on it.',
                      style: theme.body,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 4),
          Text(
            "You can keep shopping. We'll save it in My previous try-ons.",
            style: theme.smallMuted,
          ),
          const SizedBox(height: 20),
          Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: max(200, MediaQuery.sizeOf(context).height * 0.45),
              ),
              child: AspectRatio(
                aspectRatio: 3 / 4,
                child: ClipRRect(
                  borderRadius: theme.corners,
                  child: StylzImage(widget.photo.imageUrl, label: 'Your photo'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Failed extends StatelessWidget {
  const _Failed({
    required this.error,
    required this.product,
    required this.onRetry,
    required this.onChoosePhoto,
  });

  final StylzException error;
  final StylzProduct product;
  final VoidCallback onRetry;
  final VoidCallback onChoosePhoto;

  @override
  Widget build(BuildContext context) {
    final limited = error.kind == StylzErrorKind.tooManyRequests;
    final signIn = error.kind == StylzErrorKind.signInNeeded;
    return StylzStepBody(
      footer: [
        if (limited)
          StylzButton('Close', onPressed: () => Navigator.of(context).pop())
        else if (!signIn) ...[
          StylzButton('Try again', onPressed: onRetry),
          StylzButton(
            'Choose another photo',
            kind: StylzButtonKind.secondary,
            onPressed: onChoosePhoto,
          ),
        ],
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StylzHeader(
            title: limited ? "That's all the try-ons for now." : "Let's try that again.",
            message: limited ? null : 'Your product and photo are still here.',
          ),
          const SizedBox(height: 16),
          StylzErrorText(error, onSignedIn: onRetry),
          const SizedBox(height: 16),
          _ProductLine(product),
        ],
      ),
    );
  }
}
