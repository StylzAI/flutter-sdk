import '../material.dart';
import '../scope.dart';
import '../theme.dart';

/// A picture from the network, with a placeholder while it loads and when it can't be shown.
class StylzImage extends StatelessWidget {
  const StylzImage(
    this.url, {
    super.key,
    this.label,
    this.fit = BoxFit.cover,
    this.unavailable = const _Placeholder(icon: Icons.image_not_supported_outlined),
  });

  final String? url;

  /// What the picture shows, for screen readers. Leave it out when nearby text already says so.
  final String? label;
  final BoxFit fit;

  /// Shown when the picture can't be loaded.
  final Widget unavailable;

  @override
  Widget build(BuildContext context) {
    final sense = StylzSenseScope.maybeOf(context);
    final url = this.url;
    if (sense == null || url == null) return const _Placeholder();
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.hasBoundedWidth
          ? (constraints.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil()
          : null;
      return Image(
        image: ResizeImage.resizeIfNeeded(
          width == 0 ? null : width,
          null,
          sense.imageProvider(_sized(url, width)),
        ),
        fit: fit,
        width: constraints.hasBoundedWidth ? constraints.maxWidth : null,
        height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
        semanticLabel: label,
        excludeFromSemantics: label == null,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, loadedAlready) =>
            frame == null && !loadedAlready ? const _Placeholder() : child,
        errorBuilder: (context, error, stackTrace) => unavailable,
      );
    });
  }

  /// Shopify's image server resizes with `width`; product photos are often several megabytes without it.
  static String _sized(String url, int? width) {
    final uri = Uri.tryParse(url);
    if (uri == null || width == null || width == 0) return url;
    final isShopify = uri.host == 'cdn.shopify.com' || uri.path.startsWith('/cdn/shop/');
    if (!isShopify || uri.queryParameters.containsKey('width')) return url;
    final rounded = (width / 200).ceil() * 200;
    return uri.replace(queryParameters: {...uri.queryParameters, 'width': '$rounded'}).toString();
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({this.icon});

  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = StylzTheme.of(context);
    return ColoredBox(
      color: theme.surfaceMuted,
      child: Center(child: icon == null ? null : Icon(icon, color: theme.textMuted)),
    );
  }
}
