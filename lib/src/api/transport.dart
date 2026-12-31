import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';

import '../errors.dart';
import '../json.dart';
import '../photos.dart';

class StylzTransport {
  StylzTransport({required this.baseUrl, required this.appId, required this.client});

  static const quick = Duration(seconds: 15);

  /// Scores, searches and uploads run models on the server.
  static const slow = Duration(seconds: 90);

  final Uri baseUrl;
  final String appId;
  final http.Client client;

  Future<Json> get(String path, {Map<String, String>? query, Duration timeout = quick}) =>
      _send(http.Request('GET', _url(path, query)), timeout);

  Future<Json> post(String path, Json body, {Duration timeout = quick}) {
    final request = http.Request('POST', _url(path))
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body);
    return _send(request, timeout);
  }

  Future<Json> postForm(
    String path,
    Map<String, String> fields, {
    StylzPhoto? photo,
    Duration timeout = slow,
  }) {
    final request = http.MultipartRequest('POST', _url(path))..fields.addAll(fields);
    if (photo != null) {
      request.files.add(http.MultipartFile.fromBytes(
        'image',
        photo.bytes,
        filename: photo.fileName,
        contentType: MediaType.parse(photo.mimeType),
      ));
    }
    return _send(request, timeout);
  }

  Uri _url(String path, [Map<String, String>? query]) {
    final base = baseUrl.path.endsWith('/')
        ? baseUrl.path.substring(0, baseUrl.path.length - 1)
        : baseUrl.path;
    return baseUrl.replace(path: '$base$path', queryParameters: query);
  }

  Future<Json> _send(http.BaseRequest request, Duration timeout) async {
    request.headers.addAll({'Accept': 'application/json', 'X-Stylz-App': appId});
    final http.Response response;
    try {
      response = await client.send(request).then(http.Response.fromStream).timeout(timeout);
    } on TimeoutException {
      throw const StylzException(
        StylzErrorKind.connection,
        'This is taking longer than it should. Please try again.',
      );
    } catch (_) {
      throw const StylzException(
        StylzErrorKind.connection,
        'Check your internet connection and try again.',
      );
    }
    final body = _decode(response.bodyBytes);
    if (response.statusCode == 200 && body != null) return body;
    throw _failure(response, body);
  }

  static Json? _decode(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      return decoded is Map ? asJson(decoded) : null;
    } on FormatException {
      return null;
    }
  }

  static StylzException _failure(http.Response response, Json? body) {
    final status = response.statusCode;
    final (kind, fallback) = switch (status) {
      401 => (StylzErrorKind.signInNeeded, StylzException.signInNeeded.message),
      403 || 404 => (StylzErrorKind.unavailable, "This isn't available right now."),
      422 => (StylzErrorKind.photoRejected, "We couldn't use that photo. Please try another."),
      429 => (StylzErrorKind.tooManyRequests, 'Please wait a moment and try again.'),
      >= 400 && < 500 => (StylzErrorKind.invalid, 'Please check your details and try again.'),
      _ => (StylzErrorKind.server, 'Something went wrong. Please try again.'),
    };
    final wait = int.tryParse(response.headers['retry-after'] ?? '');
    return StylzException(
      kind,
      body?.text('error') ?? fallback,
      status: status,
      retryAfter: wait == null ? null : Duration(seconds: wait),
    );
  }
}
