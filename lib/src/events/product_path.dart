/// The `/products/<handle>` part of a product address, or null when there isn't one.
String? productPathFrom(String? urlOrPath) {
  if (urlOrPath == null || urlOrPath.isEmpty) return null;
  final String path;
  if (urlOrPath.contains('://')) {
    final uri = Uri.tryParse(urlOrPath);
    if (uri == null) return null;
    path = uri.path;
  } else {
    path = urlOrPath.split('?').first.split('#').first;
  }
  final start = path.indexOf('/products/');
  if (start < 0) return null;
  final parts = path.substring(start).split('/').where((part) => part.isNotEmpty).toList();
  return parts.length < 2 ? null : '/${parts[0]}/${parts[1]}';
}
