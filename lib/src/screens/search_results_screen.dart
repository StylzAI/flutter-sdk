import 'dart:async';

import '../errors.dart';
import '../events/event_names.dart';
import '../events/events.dart';
import '../flows.dart';
import '../material.dart';
import '../models.dart';
import '../photos.dart';
import '../scope.dart';
import '../search_request.dart';
import '../stylz_sense.dart';
import '../theme.dart';
import '../widgets/button.dart';
import '../widgets/header.dart';
import '../widgets/image.dart';
import '../widgets/page_frame.dart';
import '../widgets/personalise_card.dart';
import '../widgets/product_grid.dart';
import '../widgets/results_view.dart';
import '../widgets/states.dart';

/// What the shopper asked for when they left the results for the search page.
enum StylzNextSearch { edited, fresh }

/// Runs [request] and shows what it found. It closes with a [StylzNextSearch] when the shopper wants another search.
class StylzSearchResultsScreen extends StatefulWidget {
  const StylzSearchResultsScreen({super.key, required this.request, required this.onRefined});

  final StylzSearchRequest request;

  /// Told about each request the shopper refined here, so going back to edit it starts from the latest one.
  final ValueChanged<StylzSearchRequest> onRefined;

  @override
  State<StylzSearchResultsScreen> createState() => _StylzSearchResultsScreenState();
}

class _StylzSearchResultsScreenState extends State<StylzSearchResultsScreen> {
  late final StylzSense _sense = StylzSenseScope.read(context)!;
  late StylzSearchRequest _request = widget.request;
  int _run = 0;

  Object? _error;
  StylzResults? _results;
  StylzRecommendation? _recommendation;
  bool _personalised = false;

  List<StylzGarment>? _garments;
  StylzGarment? _garment;
  String? _photoUrl;

  bool _refining = false;
  String? _refineError;

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  Future<void> _search({StylzGarment? garment}) async {
    setState(() {
      _error = null;
      _results = null;
      _garments = null;
      _garment = garment;
      _refining = false;
      _refineError = null;
    });
    await _load(_request, onError: (error) => _error = error);
  }

  Future<void> _refine(String change) async {
    if (_refining) return;
    final text = change.trim();
    if (text.isEmpty) {
      setState(() => _refineError = 'Tell us what you would like to change.');
      return;
    }
    setState(() {
      _refining = true;
      _refineError = null;
    });
    final request = _request.refinedWith(text);
    _sense.events.track(
      request.mode.submitted,
      page: StylzPage.searchResults,
      data: request.eventData,
    );
    await _load(request, onError: (error) {
      _refining = false;
      _refineError = StylzException.messageFor(error);
    });
  }

  Future<void> _personalise() async {
    if (await ensureStyleProfile(context, source: 'search') && mounted) await _search();
  }

  Future<void> _load(
    StylzSearchRequest request, {
    required void Function(StylzException error) onError,
  }) async {
    final run = ++_run;
    bool abandoned() => !mounted || run != _run;
    final personalised = _sense.session.isProfileComplete;
    try {
      final results = await _find(request, abandoned);
      if (results == null || abandoned()) return;
      final recommendation = _record(request, results);
      _trackView();
      if (!identical(request, _request)) widget.onRefined(request);
      setState(() {
        _request = request;
        _results = results;
        _recommendation = recommendation;
        _personalised = personalised;
        _refining = false;
      });
    } on StylzException catch (error) {
      if (abandoned()) return;
      if (error.kind != StylzErrorKind.signInNeeded) {
        _sense.events.track(
          request.mode.failed,
          page: StylzPage.searchResults,
          data: {
            ...request.eventData,
            ..._garmentData,
            'error': error.message,
            if (error.status != null) 'status': error.status,
          },
        );
      }
      setState(() => onError(error));
    }
  }

  void _trackView() =>
      _sense.events.track(StylzEvent.searchResultsView, page: StylzPage.searchResults);

  /// Null when the shopper has to choose a garment first.
  Future<StylzResults?> _find(StylzSearchRequest request, bool Function() abandoned) async {
    final api = _sense.api;
    switch (request.mode) {
      case StylzSearchMode.describe:
        return api.describeTheLook(request.searchText);
      case StylzSearchMode.similar:
        return api.shopTheLook(request.photo!);
      case StylzSearchMode.complete:
        if (_garment == null) {
          final found = await api.completeLookFromPhoto(request.photo!);
          if (abandoned()) return null;
          _photoUrl = found.photoUrl;
          if (found.results != null) return found.results;
          if (found.garments.length != 1) {
            if (found.garments.isEmpty) _trackView();
            setState(() => _garments = found.garments);
            return null;
          }
          setState(() => _garment = found.garments.single);
        }
        return api.completeLookForGarment(_garment!, photoUrl: _photoUrl);
    }
  }

  StylzRecommendation _record(StylzSearchRequest request, StylzResults results) =>
      request.mode == StylzSearchMode.complete
          ? _sense.events.looksShown(
              request.mode.succeeded,
              results,
              page: StylzPage.searchResults,
              data: _garmentData,
            )
          : _sense.events.resultsShown(
              request.mode.succeeded,
              results,
              page: StylzPage.searchResults,
              data: request.eventData,
            );

  Map<String, Object?> get _garmentData => {
        if (_photoUrl != null) 'imageUrl': _photoUrl,
        if (_garment != null) 'selectedItem': _garment!.label,
      };

  void _leave(StylzNextSearch next) => Navigator.of(context).pop(next);

  @override
  Widget build(BuildContext context) => StylzPageFrame(scrolls: false, child: _content());

  Widget _content() {
    final results = _results;
    final garments = _garments;
    if (results != null && !results.isEmpty) return _found(results);
    if (results != null || (garments != null && garments.isEmpty)) {
      return _Scrolling(
        child: StylzEmpty(
          title: 'No matching pieces yet.',
          message: 'Try describing it another way.',
          actionLabel: 'Edit my request',
          onAction: () => _leave(StylzNextSearch.edited),
        ),
      );
    }
    if (_error case final error?) {
      return _Scrolling(
        child: StylzErrorView(error: error, onRetry: () => _search(garment: _garment)),
      );
    }
    if (garments != null) {
      return _GarmentPicker(
        garments: garments,
        onChosen: (garment) => _search(garment: garment),
      );
    }
    return _Scrolling(child: _Searching(request: _request, garment: _garment));
  }

  Widget _found(StylzResults results) => ListenableBuilder(
        listenable: _sense.session,
        builder: (context, _) {
          final personalised = _personalised && _sense.session.isProfileComplete;
          final describes = _request.mode == StylzSearchMode.describe;
          return StylzResultsView(
            key: ValueKey(_recommendation!.id),
            results: results,
            recommendation: _recommendation!,
            page: StylzPage.searchResults,
            aside: describes && !personalised
                ? StylzPersonaliseCard(
                    title: "These match your request.\nLet's find what suits you.",
                    onPersonalise: _personalise,
                  )
                : null,
            header: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StylzHeader(
                  kicker: personalised ? 'Personalised to you' : 'Customised to your request',
                  title: _request.mode == StylzSearchMode.complete
                      ? "Let's put it together."
                      : "Here's a place to start.",
                  message: personalised
                      ? '✓ Your personal picks are ready. Face scan + body shape refine the '
                          'recommendations, while your original request stays in place.'
                      : 'Chosen for what you asked us. Add your profile whenever you want.',
                  announcement: results.grouped
                      ? countOf(results.categories.length, 'look', 'looks')
                      : countOf(results.items.length, 'piece', 'pieces'),
                ),
                const SizedBox(height: 16),
                _RequestPanel(
                  request: _request,
                  garment: _garment,
                  refining: _refining,
                  error: _refineError,
                  onRefine: describes ? _refine : null,
                  onNewRequest: () => _leave(StylzNextSearch.fresh),
                ),
              ],
            ),
          );
        },
      );
}

class _Scrolling extends StatelessWidget {
  const _Scrolling({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Center(child: SingleChildScrollView(child: child));
}

class _Searching extends StatelessWidget {
  const _Searching({required this.request, required this.garment});

  final StylzSearchRequest request;
  final StylzGarment? garment;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final photo = request.photo;
    final about = switch (request.mode) {
      StylzSearchMode.describe => '“${request.searchText}”',
      StylzSearchMode.similar => 'Finding pieces like it',
      StylzSearchMode.complete =>
        garment == null ? 'Finding pieces to go with it' : 'Styling around ${garment!.label}',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          if (photo != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: ClipRRect(
                borderRadius: theme.corners,
                child: StylzPhotoPreview(photo, width: 120, height: 160),
              ),
            ),
          Text(
            request.mode.kicker,
            style: theme.small.copyWith(color: theme.accent, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(about, style: theme.title, textAlign: TextAlign.center),
          const StylzLoading(message: 'Your stylist is picking your matches'),
        ],
      ),
    );
  }
}

/// What the shopper asked for, with ways to change it.
class _RequestPanel extends StatefulWidget {
  const _RequestPanel({
    required this.request,
    required this.garment,
    required this.refining,
    required this.error,
    required this.onRefine,
    required this.onNewRequest,
  });

  final StylzSearchRequest request;
  final StylzGarment? garment;
  final bool refining;
  final String? error;

  /// Null when this kind of request can't be refined.
  final Future<void> Function(String change)? onRefine;
  final VoidCallback onNewRequest;

  @override
  State<_RequestPanel> createState() => _RequestPanelState();
}

class _RequestPanelState extends State<_RequestPanel> {
  final _change = TextEditingController();

  @override
  void dispose() {
    _change.dispose();
    super.dispose();
  }

  void _send() {
    FocusScope.of(context).unfocus();
    unawaited(widget.onRefine!(_change.text));
  }

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final request = widget.request;
    final lines = [
      if (request.text.isNotEmpty) request.text,
      if (widget.garment case final garment?) 'Styling around: ${garment.label}',
      if (request.occasion case final occasion?) 'Occasion: $occasion',
    ];
    final asked = lines.isNotEmpty
        ? lines.join('\n')
        : request.mode == StylzSearchMode.complete
            ? 'Style this piece'
            : 'Similar looks';
    return StylzPanel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('You asked', style: theme.label),
              TextButton(
                onPressed: widget.onNewRequest,
                child: Text('New request', style: theme.small.copyWith(color: theme.accent)),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (request.photo case final photo?)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 12),
                  child: ClipRRect(
                    borderRadius: theme.corners,
                    child: StylzPhotoPreview(photo, width: 48, height: 64),
                  ),
                ),
              Expanded(child: Text(asked, style: theme.body)),
            ],
          ),
          if (widget.onRefine != null) ...[
            const SizedBox(height: 14),
            Text('Keep the conversation going', style: theme.label),
            const SizedBox(height: 8),
            TextField(
              controller: _change,
              readOnly: widget.refining,
              minLines: 1,
              maxLines: 3,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.sentences,
              contextMenuBuilder: stylzContextMenu,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: 'Make it more festive, or show another colour',
                hintMaxLines: 3,
                suffixIcon: widget.refining
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            semanticsLabel: 'Refining these results',
                          ),
                        ),
                      )
                    : IconButton(
                        tooltip: 'Refine these results',
                        icon: const Icon(Icons.arrow_forward),
                        onPressed: _send,
                      ),
              ),
            ),
            if (widget.error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(error, style: theme.small.copyWith(color: StylzTheme.error)),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Asks which garment in the photo to build a look around.
class _GarmentPicker extends StatefulWidget {
  const _GarmentPicker({required this.garments, required this.onChosen});

  final List<StylzGarment> garments;
  final Future<void> Function(StylzGarment garment) onChosen;

  @override
  State<_GarmentPicker> createState() => _GarmentPickerState();
}

class _GarmentPickerState extends State<_GarmentPicker> {
  StylzGarment? _chosen;

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: StylzReadable(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StylzHeader(
              kicker: 'Choose one piece',
              title: 'Which item should we style?',
              message: 'We found multiple pieces. Select one to build your look around.',
              announcement: countOf(widget.garments.length, 'piece', 'pieces'),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 12.0;
                final columns = StylzProductGrid.columnsFor(context, constraints.maxWidth);
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final garment in widget.garments)
                      SizedBox(
                        width: (constraints.maxWidth - gap * (columns - 1)) / columns,
                        child: _GarmentTile(
                          garment: garment,
                          selected: garment == chosen,
                          onTap: () => setState(() => _chosen = garment),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (chosen != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: StylzPanel(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    "Styling around: ${chosen.label}. Other items in the photo won't be used as "
                    'anchors.',
                    style: StylzTheme.of(context).small,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            StylzButton(
              'Put my look together',
              onPressed: chosen == null ? null : () => widget.onChosen(chosen),
            ),
          ],
        ),
      ),
    );
  }
}

class _GarmentTile extends StatelessWidget {
  const _GarmentTile({required this.garment, required this.selected, required this.onTap});

  final StylzGarment garment;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      label: garment.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: theme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: theme.corners,
          side: BorderSide(color: selected ? theme.accent : theme.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (garment.imageUrl != null)
                AspectRatio(aspectRatio: 1, child: StylzImage(garment.imageUrl)),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(garment.label, style: theme.label),
                    Text(selected ? '✓ Selected' : 'Select item', style: theme.smallMuted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The shopper's own photo, before it's uploaded.
class StylzPhotoPreview extends StatelessWidget {
  const StylzPhotoPreview(this.photo, {super.key, required this.width, required this.height});

  final StylzPhoto photo;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Image.memory(
        photo.bytes,
        width: width,
        height: height,
        cacheWidth: (width * MediaQuery.devicePixelRatioOf(context)).ceil(),
        fit: BoxFit.cover,
        gaplessPlayback: true,
        semanticLabel: 'Your photo',
      );
}
