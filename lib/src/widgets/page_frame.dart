import '../material.dart';
import '../scope.dart';
import '../theme.dart';

/// The frame of a full-screen SDK page: a bar with a way back, the content, and optional buttons pinned below.
class StylzPageFrame extends StatelessWidget {
  const StylzPageFrame({
    super.key,
    this.title,
    required this.child,
    this.actions = const [],
    this.footer,
    this.scrolls = true,
  });

  /// Without one, the partner's logo or name is shown.
  final String? title;
  final Widget child;
  final List<Widget> actions;
  final Widget? footer;

  /// Whether the frame scrolls [child]. Turn it off for content that scrolls itself.
  final bool scrolls;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    final title = this.title;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: theme.surface,
        foregroundColor: theme.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        title: title == null
            ? const StylzBrandMark()
            : Text(title, style: theme.title, overflow: TextOverflow.ellipsis),
        actions: actions,
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: scrolls
                  ? LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                            minWidth: constraints.maxWidth,
                          ),
                          child: child,
                        ),
                      ),
                    )
                  : child,
            ),
            if (footer case final footer?)
              Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 12), child: footer),
          ],
        ),
      ),
    );
  }
}

/// The partner's logo, or their name when there's no logo Flutter can draw.
class StylzBrandMark extends StatelessWidget {
  const StylzBrandMark({super.key, this.height = 28});

  final double height;

  @override
  Widget build(BuildContext context) {
    final sense = StylzSenseScope.maybeOf(context);
    final name = sense?.config?.brand.name ?? '';
    final url = sense?.config?.brand.logoUrl;
    final drawable = url != null && !Uri.parse(url).path.toLowerCase().endsWith('.svg');
    final logo = sense?.theme.logo ?? (drawable ? sense?.imageProvider(url) : null);
    final text = Text(
      name,
      style: StylzTheme.of(context).title,
      overflow: TextOverflow.ellipsis,
    );
    if (logo == null) return text;
    final pixels = (height * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Image(
      image: ResizeImage(logo, height: pixels),
      height: height,
      semanticLabel: name,
      errorBuilder: (context, error, stackTrace) => text,
    );
  }
}
