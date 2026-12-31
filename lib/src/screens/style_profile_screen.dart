import 'dart:async';
import 'dart:math';

import '../config.dart';
import '../errors.dart';
import '../events/event_names.dart';
import '../material.dart';
import '../models.dart';
import '../navigation.dart';
import '../photos.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/body_shape_image.dart';
import '../widgets/button.dart';
import '../widgets/choice.dart';
import '../widgets/header.dart';
import '../widgets/page_frame.dart';
import '../widgets/states.dart';
import '../widgets/step_parts.dart';

/// Takes the shopper from `session.profile.nextStep` to a complete profile, then closes itself.
/// `ensureStyleProfile` opens it.
class StylzStyleProfileScreen extends StatefulWidget {
  const StylzStyleProfileScreen({super.key, this.edit});

  /// The one part to change. The page then closes with true once it's saved.
  final StylzProfileStep? edit;

  @override
  State<StylzStyleProfileScreen> createState() => _StylzStyleProfileScreenState();
}

class _StylzStyleProfileScreenState extends State<StylzStyleProfileScreen> {
  late final StylzSense _sense = StylzSenseScope.read(context)!;
  StylzProfileStep _step = StylzProfileStep.gender;
  bool _closing = false;

  Future<StylzProfile> _load() async {
    final profile = _sense.session.profile ?? await _sense.session.loadProfile();
    _step = widget.edit ?? profile.nextStep;
    if (_step == StylzProfileStep.complete) {
      unawaited(Future.microtask(_close));
    } else if (widget.edit == null && _isFirstStep) {
      _sense.events.track(StylzEvent.onboardingStart, page: StylzPage.styleProfile);
    }
    return profile;
  }

  /// A partner that sells to one gender never shows the gender step.
  bool get _isFirstStep =>
      _step == StylzProfileStep.gender ||
      (_step == StylzProfileStep.bodyShape && _sense.config?.shopperGender != null);

  void _saved(StylzProfileStep part, StylzProfile profile) {
    if (!mounted) return;
    final next = profile.nextStep;
    if (widget.edit != null || next == StylzProfileStep.complete || next == part) return _close();
    if (next == StylzProfileStep.faceScan) {
      ModalRoute.of(context)?.addLocalHistoryEntry(LocalHistoryEntry(onRemove: _backToBodyShape));
    }
    setState(() => _step = next);
  }

  void _backToBodyShape() {
    if (mounted && !_closing) setState(() => _step = StylzProfileStep.bodyShape);
  }

  void _close() {
    _closing = true;
    closeStylzPage(context, true);
  }

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        title: widget.edit == null ? 'Make it personal' : 'My style profile',
        scrolls: false,
        child: StylzLoader<StylzProfile>(
          load: _load,
          loading: const StylzLoading(message: 'Pulling up your style profile…'),
          builder: (context, _, __) => switch (_step) {
            StylzProfileStep.complete => const StylzLoading(),
            StylzProfileStep.faceScan => _FaceStep(
                key: const ValueKey('face'),
                sense: _sense,
                editing: widget.edit != null,
                onSaved: (profile) => _saved(StylzProfileStep.faceScan, profile),
              ),
            StylzProfileStep.gender || StylzProfileStep.bodyShape => _BodyShapeStep(
                key: const ValueKey('body shape'),
                sense: _sense,
                edit: widget.edit,
                onSaved: (profile) => _saved(StylzProfileStep.bodyShape, profile),
              ),
          },
        ),
      );
}

/// The gender decides which body shapes there are, so both are chosen here.
class _BodyShapeStep extends StatefulWidget {
  const _BodyShapeStep({super.key, required this.sense, required this.edit, required this.onSaved});

  final StylzSense sense;
  final StylzProfileStep? edit;
  final void Function(StylzProfile profile) onSaved;

  @override
  State<_BodyShapeStep> createState() => _BodyShapeStepState();
}

class _BodyShapeStepState extends State<_BodyShapeStep> {
  late final _session = widget.sense.session;
  late final StylzProfile? _before = _session.profile;
  late final bool _asksGender = switch (widget.edit) {
    StylzProfileStep.gender => true,
    null => _before?.gender == null || _before?.gender != widget.sense.config?.shopperGender,
    _ => _before?.gender == null,
  };
  late StylzGender? _gender = _before?.gender;
  late String? _shapeId = _before?.bodyShapeId;
  StylzException? _error;
  bool _shapeSaved = false;

  /// Requests run one after another, so quick changes of mind reach the server in order.
  Future<void> _lastRequest = Future.value();

  Future<T> _inTurn<T>(Future<T> Function() request) {
    final result = _lastRequest.then((_) => request());
    _lastRequest = result.then((_) {}, onError: (_) {});
    return result;
  }

  @override
  void dispose() {
    _lastRequest.then((_) => _restoreGender());
    super.dispose();
  }

  /// Leaving after changing the gender but before choosing a shape would pair the new gender with the old shape.
  void _restoreGender() {
    final gender = _before?.gender;
    final changed = _session.profile != null && _session.profile?.gender != gender;
    if (_shapeSaved || !changed || gender == null || _before?.bodyShapeId == null) return;
    _session.saveGender(gender).ignore();
  }

  void _chooseGender(StylzGender gender) {
    if (gender == _gender) return;
    setState(() {
      _gender = gender;
      _shapeId = gender == _before?.gender ? _before?.bodyShapeId : null;
      _error = null;
    });
  }

  Future<List<StylzBodyShape>> _loadShapes() {
    final gender = _gender!;
    return _inTurn(() async {
      if (!mounted || gender != _gender) return const [];
      if (_session.profile?.gender != gender) await _session.saveGender(gender);
      final shapes = await _session.bodyShapes();
      final matching = shapes.where((shape) => shape.gender == null || shape.gender == gender);
      return matching.isEmpty ? shapes : matching.toList();
    });
  }

  Future<void> _save() async {
    setState(() => _error = null);
    try {
      final profile = await _inTurn(() async {
        final saved = await _session.saveBodyShape(_gender!, _shapeId!);
        _shapeSaved = true;
        return saved;
      });
      widget.onSaved(profile);
    } on StylzException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final gender = _gender;
    return StylzStepBody(
      footer: [
        if (_error case final error?) StylzErrorText(error, onSignedIn: _save),
        StylzButton(
          widget.edit == null ? 'Continue' : 'Save body shape',
          onPressed: gender == null || _shapeId == null ? null : _save,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StylzHeader(
            kicker: widget.edit == null ? '2 of 3 · Personalisation' : 'Edit profile',
            title: 'Which shape is closest to yours?',
            message: 'Used to refine silhouette recommendations. You can change it in My style '
                'profile.',
          ),
          const SizedBox(height: 20),
          if (_asksGender) ...[
            Text('Your style direction', style: theme.label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in const [StylzGender.male, StylzGender.female])
                  StylzChoice(
                    label: styleDirection(option),
                    selected: option == gender,
                    onTap: () => _chooseGender(option),
                    child: Center(
                      widthFactor: 1,
                      heightFactor: 1,
                      child: Text(styleDirection(option), style: theme.label),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),
          ],
          if (gender != null) ...[
            StylzLoader<List<StylzBodyShape>>(
              key: ValueKey(gender),
              load: _loadShapes,
              builder: (context, shapes, _) => _Shapes(
                shapes: shapes,
                gender: gender,
                selectedId: _shapeId,
                onSelected: (shape) => setState(() => _shapeId = shape.id),
              ),
            ),
            const SizedBox(height: 20),
          ],
          Text(
            "Style and silhouette guidance doesn't decide your size. Check the brand's "
            'measurements before choosing one.',
            style: theme.smallMuted,
          ),
        ],
      ),
    );
  }
}

String styleDirection(StylzGender gender) => switch (gender) {
      StylzGender.male => 'Masculine',
      StylzGender.female => 'Feminine',
    };

class _Shapes extends StatelessWidget {
  const _Shapes({
    required this.shapes,
    required this.gender,
    required this.selectedId,
    required this.onSelected,
  });

  final List<StylzBodyShape> shapes;
  final StylzGender gender;
  final String? selectedId;
  final void Function(StylzBodyShape shape) onSelected;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final narrowest = MediaQuery.textScalerOf(context).scale(130);
          final columns = (constraints.maxWidth / narrowest).floor().clamp(1, 3);
          return Column(
            children: [
              for (var start = 0; start < shapes.length; start += columns)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = start; i < start + columns; i++) ...[
                          if (i > start) const SizedBox(width: 10),
                          Expanded(
                            child: i < shapes.length ? _card(context, shapes[i]) : const SizedBox(),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      );

  Widget _card(BuildContext context, StylzBodyShape shape) {
    final name = shape.name ?? shape.shape ?? 'Shape';
    return StylzChoice(
      label: [name, if (shape.title != null) shape.title!].join('. '),
      selected: shape.id == selectedId,
      onTap: () => onSelected(shape),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          StylzBodyShapeImage(shape, gender: gender, height: 130),
          const SizedBox(height: 8),
          Text(name, style: StylzTheme.of(context).label, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class _FaceStep extends StatefulWidget {
  const _FaceStep({super.key, required this.sense, required this.editing, required this.onSaved});

  final StylzSense sense;
  final bool editing;
  final void Function(StylzProfile profile) onSaved;

  @override
  State<_FaceStep> createState() => _FaceStepState();
}

class _FaceStepState extends State<_FaceStep> {
  static const _unreadable = StylzException(
    StylzErrorKind.photoRejected,
    "We couldn't read your face in that photo. Please use a clear, well-lit selfie facing the "
    'camera, with your whole face in view.',
  );

  StylzPhoto? _photo;
  StylzException? _error;
  bool _picking = false;

  Future<void> _pick(StylzPhotoSource source) async {
    if (_picking) return;
    _picking = true;
    try {
      final photo = await pickPhoto(widget.sense, source, StylzPhotoUse.faceScan);
      if (!mounted || photo == null) return;
      setState(() {
        _photo = photo;
        _error = null;
      });
    } on StylzException catch (error) {
      if (mounted) setState(() => _error = error);
    } finally {
      _picking = false;
    }
  }

  Future<void> _save() async {
    setState(() => _error = null);
    try {
      widget.onSaved(await widget.sense.session.saveFacePhoto(_photo!));
    } on StylzException catch (error) {
      if (!mounted) return;
      final rejected = error.kind == StylzErrorKind.photoRejected;
      setState(() {
        _error = rejected ? _unreadable : error;
        if (rejected) _photo = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final photo = _photo;
    return StylzStepBody(
      footer: [
        if (_error case final error?)
          StylzErrorText(error, onSignedIn: photo == null ? null : _save),
        if (photo == null) ...[
          StylzButton(
            'Take a selfie',
            icon: Icons.photo_camera_outlined,
            onPressed: () => _pick(StylzPhotoSource.camera),
          ),
          StylzButton(
            'Choose a photo',
            kind: StylzButtonKind.secondary,
            icon: Icons.photo_library_outlined,
            onPressed: () => _pick(StylzPhotoSource.gallery),
          ),
        ] else ...[
          StylzButton(
            widget.editing ? 'Save face scan' : 'Save face scan & continue',
            onPressed: _save,
          ),
          StylzButton(
            'Try another photo',
            kind: StylzButtonKind.text,
            onPressed: () => setState(() => _photo = null),
          ),
        ],
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StylzHeader(
            kicker: widget.editing ? 'Edit profile' : '3 of 3 · Personalisation',
            title: 'A clear view of your features.',
            message: 'A front-facing photo helps refine recommendations for colours, necklines '
                'and accessories.',
          ),
          const SizedBox(height: 20),
          if (photo == null) const _FaceGuide() else _FacePreview(photo),
        ],
      ),
    );
  }
}

class _FaceGuide extends StatelessWidget {
  const _FaceGuide();

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: theme.surfaceMuted, borderRadius: theme.corners),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.face_outlined, size: 56, color: theme.accent),
            const SizedBox(height: 14),
            Text(
              'Face forward, in natural light',
              style: theme.title,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'One face, no filters, no obstructions.',
              style: theme.bodyMuted,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _FacePreview extends StatelessWidget {
  const _FacePreview(this.photo);

  final StylzPhoto photo;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: max(200, MediaQuery.sizeOf(context).height * 0.45)),
        child: Center(
          child: ClipRRect(
            borderRadius: StylzTheme.of(context).corners,
            child: Image.memory(photo.bytes, semanticLabel: 'Your photo'),
          ),
        ),
      );
}
