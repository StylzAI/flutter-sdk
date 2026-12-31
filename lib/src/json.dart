typedef Json = Map<String, dynamic>;

Json asJson(Object? value) =>
    value is Map ? value.map((key, item) => MapEntry('$key', item)) : const {};

extension JsonReading on Json {
  String? text(String key) {
    final value = this[key];
    if (value is! String && value is! num) return null;
    final text = '$value'.trim();
    return text.isEmpty ? null : text;
  }

  num? number(String key) {
    final value = this[key];
    final number = value is String ? num.tryParse(value) : value;
    return number is num && number.isFinite ? number : null;
  }

  int? whole(String key) => number(key)?.round();

  bool flag(String key) => this[key] == true;

  Json object(String key) => asJson(this[key]);

  List<T> list<T>(String key, T? Function(Json item) read) {
    final value = this[key];
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map) read(asJson(item)),
    ].whereType<T>().toList();
  }

  List<String> texts(String key) {
    final value = this[key];
    if (value is String && value.trim().isNotEmpty) return [value.trim()];
    if (value is! List) return const [];
    return value.whereType<String>().where((item) => item.trim().isNotEmpty).toList();
  }
}
