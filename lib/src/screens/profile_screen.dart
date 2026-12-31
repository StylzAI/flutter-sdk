import 'dart:async';

import '../config.dart';
import '../errors.dart';
import '../events/event_names.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../navigation.dart';
import '../scope.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/header.dart';
import '../widgets/page_frame.dart';
import '../widgets/states.dart';
import '../widgets/step_parts.dart';
import 'style_profile_screen.dart';

/// The signed-in shopper's profile: what they've added, their pages, signing out and deleting it.
/// `StylzPages.openProfile` opens it.
class StylzProfileScreen extends StatefulWidget {
  const StylzProfileScreen({super.key});

  @override
  State<StylzProfileScreen> createState() => _StylzProfileScreenState();
}

class _StylzProfileScreenState extends State<StylzProfileScreen> {
  late final StylzSense _sense = StylzSenseScope.read(context)!;
  StylzProfile? _profile;
  List<StylzBodyShape> _shapes = const [];
  bool _justSaved = false;

  @override
  void initState() {
    super.initState();
    _sense.session.addListener(_sessionChanged);
  }

  @override
  void dispose() {
    _sense.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (_profile == null) return;
    if (!_sense.session.isSignedIn) return closeStylzPage<void>(context);
    if (_sense.session.profile case final profile?) setState(() => _profile = profile);
  }

  Future<StylzProfile> _load() async {
    final profile = await _sense.session.loadProfile();
    await _loadShapes(profile);
    return _profile = profile;
  }

  /// Only for the name of the shopper's shape, so the profile shows without it when this fails.
  Future<void> _loadShapes(StylzProfile profile) async {
    if (profile.bodyShapeId == null || _shapeName(profile) != null) return;
    try {
      _shapes = await _sense.session.bodyShapes();
    } on StylzException {
      return;
    }
    if (mounted) setState(() {});
  }

  String? _shapeName(StylzProfile profile) {
    for (final shape in _shapes) {
      if (shape.id == profile.bodyShapeId) return shape.name ?? shape.shape;
    }
    return null;
  }

  Future<void> _edit(StylzProfileStep part) async {
    setState(() => _justSaved = false);
    final saved = await openStylzPage<bool>(
      context,
      page: StylzPage.styleProfile,
      builder: (context) => StylzStyleProfileScreen(edit: _profile?.gender == null ? null : part),
    );
    if (!mounted) return;
    if (!_sense.session.isSignedIn) return closeStylzPage<void>(context);
    setState(() => _justSaved = saved ?? false);
    await _loadShapes(_profile!);
  }

  Future<void> _delete() async {
    await showStylzSheet<void>(
      context,
      title: 'Delete style profile',
      builder: (context) => _DeleteProfile(sense: _sense),
    );
    if (mounted && !_sense.session.isSignedIn) closeStylzPage<void>(context);
  }

  @override
  Widget build(BuildContext context) => StylzPageFrame(
        title: 'My style profile',
        child: StylzLoader<StylzProfile>(
          load: _load,
          builder: (context, loaded, _) => _content(context, _profile ?? loaded),
        ),
      );

  Widget _content(BuildContext context, StylzProfile profile) {
    final config = _sense.config!;
    final openSupport = _sense.host.openSupport;
    final supportLink = Uri.tryParse(config.supportUrl ?? '');
    final hasSupport = openSupport != null || (supportLink?.hasScheme ?? false);
    final hasShape = profile.bodyShapeId != null;
    final ready = profile.gender != null && hasShape && profile.faceScanCompleted;
    final gender = profile.gender;
    return StylzReadable(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StylzHeader(
            title: 'Your style, in one place.',
            message: ready
                ? 'Personalisation ready'
                : 'Add your body shape and face scan to make your results personal.',
          ),
          if (_justSaved) const _Saved(),
          const SizedBox(height: 20),
          _Rows(
            rows: [
              const _Row(title: 'Mobile number', detail: 'Verified'),
              if (config.shopperGender == null || gender != config.shopperGender)
                _Row(
                  title: 'Style direction',
                  detail: gender == null ? 'Not added' : styleDirection(gender),
                  onTap: () => _edit(StylzProfileStep.gender),
                ),
              _Row(
                title: 'Body shape',
                detail: hasShape ? _shapeName(profile) ?? 'Added' : 'Not added',
                onTap: () => _edit(StylzProfileStep.bodyShape),
              ),
              _Row(
                title: 'Face scan',
                detail: profile.faceScanCompleted ? 'Added · Review or redo' : 'Not added',
                onTap: () => _edit(StylzProfileStep.faceScan),
              ),
              if (_sense.has(StylzFeature.tryOn))
                _Row(
                  title: 'My previous try-ons',
                  detail: 'Your saved looks',
                  onTap: () => _sense.openMyTryOns(context),
                ),
              if (_sense.has(StylzFeature.justForYou))
                _Row(
                  title: 'Just for you',
                  detail: 'Picked for your profile',
                  onTap: () => _sense.openJustForYou(context),
                ),
              if (hasSupport)
                _Row(
                  title: 'Need help?',
                  detail: ['Contact', config.brand.name ?? 'us'].join(' '),
                  onTap: () => _sense.guard(
                    () => openSupport != null
                        ? openSupport(context)
                        : _sense.host.openLink(context, supportLink!),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          StylzButton(
            'Log out of my style profile',
            kind: StylzButtonKind.secondary,
            onPressed: _sense.session.signOut,
          ),
          const SizedBox(height: 8),
          StylzButton(
            'Delete my style profile',
            kind: StylzButtonKind.text,
            onPressed: () => unawaited(_delete()),
          ),
        ],
      ),
    );
  }
}

class _Saved extends StatelessWidget {
  const _Saved();

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Semantics(
        container: true,
        liveRegion: true,
        child: Row(
          children: [
            Icon(Icons.check_circle_outline, size: 20, color: theme.accent),
            const SizedBox(width: 8),
            Expanded(
              child: Text('Saved. Your picks now follow your new profile.', style: theme.body),
            ),
          ],
        ),
      ),
    );
  }
}

class _Rows extends StatelessWidget {
  const _Rows({required this.rows});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Material(
      color: theme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: theme.corners,
        side: BorderSide(color: theme.border),
      ),
      child: Column(
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0) const Divider(height: 1, thickness: 1),
            row,
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.detail, this.onTap});

  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return MergeSemantics(
      child: Semantics(
        button: onTap != null,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.body),
                      Text(detail, style: theme.smallMuted),
                    ],
                  ),
                ),
                if (onTap != null) Icon(Icons.chevron_right, color: theme.textMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DeleteProfile extends StatefulWidget {
  const _DeleteProfile({required this.sense});

  final StylzSense sense;

  @override
  State<_DeleteProfile> createState() => _DeleteProfileState();
}

class _DeleteProfileState extends State<_DeleteProfile> {
  StylzException? _error;

  Future<void> _delete() async {
    setState(() => _error = null);
    try {
      await widget.sense.session.deleteAccount();
      if (mounted) closeStylzPage<void>(context);
    } on StylzException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.sense.config?.brand.name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Are you sure you want to permanently delete your style profile? It will also stop '
          'working on any other store where you use it. Your ${name == null ? '' : '$name '}'
          'account stays as it is.',
          style: StylzTheme.of(context).body,
        ),
        const SizedBox(height: 20),
        if (_error case final error?) ...[
          StylzErrorText(error, onSignedIn: _delete),
          const SizedBox(height: 12),
        ],
        StylzButton('Delete permanently', onPressed: _delete),
        const SizedBox(height: 8),
        StylzButton(
          'Keep my style profile',
          kind: StylzButtonKind.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
