import 'dart:async';

import '../config.dart';
import '../errors.dart';
import '../events/event_names.dart';
import '../flows.dart';
import '../material.dart';
import '../navigation.dart';
import '../photos.dart';
import '../scope.dart';
import '../search_request.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/chip.dart';
import '../widgets/header.dart';
import '../widgets/page_frame.dart';
import '../widgets/step_parts.dart';
import 'search_results_screen.dart';

/// Finds products from the shopper's words or a photo. `StylzPages.openSearch` opens it.
class StylzSearchScreen extends StatefulWidget {
  const StylzSearchScreen({super.key});

  @override
  State<StylzSearchScreen> createState() => _StylzSearchScreenState();
}

class _StylzSearchScreenState extends State<StylzSearchScreen> {
  static const _occasions = ['Everyday', 'Workwear', 'Festive', 'Wedding guest'];

  late final StylzSense _sense = StylzSenseScope.read(context)!;
  late final List<StylzSearchMode> _photoModes = [
    if (_sense.has(StylzFeature.photoSearchSimilar)) StylzSearchMode.similar,
    if (_sense.has(StylzFeature.photoSearchComplete)) StylzSearchMode.complete,
  ];

  final _text = TextEditingController();
  String? _occasion;
  StylzPhoto? _photo;
  StylzSearchMode? _photoMode;
  String? _error;
  bool _picking = false;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _sense.events.track(StylzEvent.searchOpen, page: StylzPage.search);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _signIn() => ensureSignedIn(context, source: 'account');

  Future<void> _addPhoto() async {
    if (_picking) return;
    FocusScope.of(context).unfocus();
    final source = await showStylzSheet<StylzPhotoSource>(
      context,
      title: 'Add a photo',
      builder: (context) => const _PhotoSources(),
    );
    if (source == null || !mounted) return;
    setState(() {
      _picking = true;
      _error = null;
    });
    try {
      final photo = await pickPhoto(_sense, source, StylzPhotoUse.search);
      if (photo == null || !mounted) return;
      setState(() => _photo = photo);
      _choosePhotoMode(_photoMode ?? _photoModes.first);
    } on StylzException catch (error) {
      if (mounted) setState(() => _error = explainError(error));
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _choosePhotoMode(StylzSearchMode mode) {
    setState(() => _photoMode = mode);
    _sense.events.track(
      mode == StylzSearchMode.complete
          ? StylzEvent.photoCompleteLookEnter
          : StylzEvent.shopTheLookEnter,
      page: StylzPage.search,
    );
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final photo = _photo;
    final text = _text.text.trim();
    if (photo == null && text.isEmpty && _occasion == null) {
      setState(() => _error = 'Tell us what you have in mind, or pick an occasion.');
      return;
    }
    final request = photo == null
        ? StylzSearchRequest.describe(text: text, occasion: _occasion)
        : StylzSearchRequest.photo(_photoMode!, photo);
    setState(() => _error = null);
    FocusScope.of(context).unfocus();
    _submitting = true;
    try {
      if (photo != null && !await ensureStyleProfile(context, source: 'search')) return;
      if (!mounted) return;
      _sense.events.track(
        request.mode.submitted,
        page: StylzPage.search,
        data: request.eventData,
      );
      final next = await openStylzPage<StylzNextSearch>(
        context,
        page: StylzPage.searchResults,
        builder: (context) => StylzSearchResultsScreen(
          request: request,
          onRefined: (refined) => _text.text = refined.text,
        ),
      );
      if (next != null && mounted) _searchAgain(next);
    } finally {
      _submitting = false;
    }
  }

  void _searchAgain(StylzNextSearch next) {
    _sense.events.track(StylzEvent.searchOpen, page: StylzPage.search);
    if (next == StylzNextSearch.edited) return;
    setState(() {
      _text.clear();
      _occasion = null;
      _photo = null;
      _photoMode = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return ListenableBuilder(
      listenable: _sense.session,
      builder: (context, _) {
        final signedIn = _sense.session.isSignedIn;
        return StylzPageFrame(
          actions: [
            IconButton(
              tooltip: signedIn ? 'My style profile' : 'Sign in',
              icon: const Icon(Icons.person_outline),
              onPressed: () => unawaited(
                signedIn ? _sense.openProfile(this.context) : _signIn(),
              ),
            ),
          ],
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: StylzReadable(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StylzHeader(
                    kicker: 'Your brand. Your conversation.',
                    title: _photoModes.isEmpty
                        ? 'Type it. Say it.'
                        : 'Type it. Say it.\nShow us a photo.',
                    message: "Tell us what you have in mind. We'll help you find it, or put a look "
                        'together.',
                  ),
                  const SizedBox(height: 20),
                  if (_photo case final photo?) ..._attached(photo) else ..._composer(),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        container: true,
                        liveRegion: true,
                        child: Text(error, style: theme.small.copyWith(color: StylzTheme.error)),
                      ),
                    ),
                  const SizedBox(height: 20),
                  StylzButton(
                    _photo != null && _photoMode == StylzSearchMode.complete
                        ? 'Put my look together'
                        : 'Find my picks',
                    onPressed: _submit,
                  ),
                  if (!signedIn) _SignInPrompt(onTap: _signIn),
                  const SizedBox(height: 12),
                  Text(
                    _sense.session.isProfileComplete
                        ? 'Your saved profile will personalise these picks.'
                        : 'Want picks for your features and body shape? You can personalise them '
                            'after seeing your results.',
                    style: theme.smallMuted,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  List<Widget> _composer() => [
        TextField(
          controller: _text,
          minLines: 3,
          maxLines: 6,
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.search,
          textCapitalization: TextCapitalization.sentences,
          contextMenuBuilder: stylzContextMenu,
          decoration: const InputDecoration(hintText: "Tell us what you're looking for…"),
          onSubmitted: (_) => unawaited(_submit()),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            if (_photoModes.isNotEmpty)
              StylzButton(
                'Add a photo',
                kind: StylzButtonKind.text,
                icon: Icons.add_photo_alternate_outlined,
                expand: false,
                busy: _picking,
                onPressed: () => unawaited(_addPhoto()),
              ),
            ValueListenableBuilder(
              valueListenable: _text,
              builder: (context, value, _) => value.text.trim().isEmpty
                  ? const SizedBox.shrink()
                  : StylzButton(
                      'Clear',
                      kind: StylzButtonKind.text,
                      expand: false,
                      onPressed: _text.clear,
                    ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Shop an occasion', style: StylzTheme.of(context).smallMuted),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final occasion in _occasions)
              StylzChip(
                occasion,
                selected: _occasion == occasion,
                onTap: () => setState(() => _occasion = _occasion == occasion ? null : occasion),
              ),
          ],
        ),
      ];

  List<Widget> _attached(StylzPhoto photo) {
    final theme = StylzTheme.of(context);
    return [
      StylzPanel(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: theme.corners,
              child: StylzPhotoPreview(photo, width: 66, height: 88),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Photo attached', style: theme.label),
                  Text(
                    _photoModes.length > 1
                        ? 'What would you like us to do with it?'
                        : _photoMode == StylzSearchMode.complete
                            ? 'Styling this piece'
                            : 'Search for similar looks',
                    style: theme.smallMuted,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove photo',
              icon: const Icon(Icons.close),
              onPressed: () => setState(() => _photo = null),
            ),
          ],
        ),
      ),
      if (_photoModes.length > 1)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final mode in _photoModes)
                StylzChip(
                  mode == StylzSearchMode.complete ? 'Style this piece' : 'Similar looks',
                  selected: _photoMode == mode,
                  onTap: () => _choosePhotoMode(mode),
                ),
            ],
          ),
        ),
    ];
  }
}

class _SignInPrompt extends StatelessWidget {
  const _SignInPrompt({required this.onTap});

  final Future<void> Function() onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Already have a style profile?', style: StylzTheme.of(context).bodyMuted),
            StylzButton('Sign in', kind: StylzButtonKind.text, expand: false, onPressed: onTap),
          ],
        ),
      );
}

class _PhotoSources extends StatelessWidget {
  const _PhotoSources();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (final (source, label, icon) in const [
            (StylzPhotoSource.camera, 'Take a photo', Icons.photo_camera_outlined),
            (StylzPhotoSource.gallery, 'Choose from your photos', Icons.photo_library_outlined),
          ])
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: StylzButton(
                label,
                kind: StylzButtonKind.secondary,
                icon: icon,
                onPressed: () => Navigator.of(context).pop(source),
              ),
            ),
        ],
      );
}
