import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;

import '../config.dart';
import '../json.dart';
import '../models.dart';
import 'demo_catalogue.dart';
import 'demo_images.dart';

/// A request the demo server received.
class StylzDemoRequest {
  const StylzDemoRequest(this.path, this.body, {this.photo});

  /// Without the base address, such as `/auth/for-you`.
  final String path;

  /// The JSON body, or a form's fields.
  final Json body;
  final Uint8List? photo;
}

/// A stand-in for the real server that answers every endpoint from sample data and remembers what the shopper does.
///
/// Any 10-digit number signs in with the code [otp]. A number keeps its style profile and photos while the app
/// runs, so signing out and in again brings them back. Any token from `StylzHost.signIn` signs in to one more account.
class StylzDemoServer extends http.BaseClient {
  /// With [delays] off every answer is immediate, for tests.
  StylzDemoServer({this.delays = true});

  static const otp = '1234';

  /// How often a try-on is still running before it's ready.
  static const tryOnPolls = 3;

  /// Sample products for the partner app's own pages. Show their pictures with `StylzImage`.
  static final List<StylzProduct> products = [for (final item in demoCatalogue) item.product];

  final bool delays;

  /// Everything received so far, oldest first.
  final List<StylzDemoRequest> requests = [];

  /// The answer to `/config`. Change it before the SDK starts to try another look or set of features.
  final Json config = _sampleConfig();

  final Map<String, _Account> _accounts = {};
  final Map<String, String> _otpNumbers = {};
  final Map<String, String> _tokens = {};
  final Map<String, String> _refreshTokens = {};
  final Map<String, Uint8List> _uploads = {};
  final Map<String, _TryOn> _tryOns = {};
  final Map<String, List<http.Response>> _failures = {};
  int _lastId = 0;

  /// The recorded events' names, oldest first.
  List<String> get events => [
        for (final request in requests)
          if (request.path == '/r') '${request.body['eventName']}',
      ];

  /// Makes the next request to [path] fail with [status].
  void failNext(
    String path, {
    int status = 502,
    String error = 'Something went wrong. Please try again.',
    Map<String, String> headers = const {},
  }) =>
      _failures.putIfAbsent(path, () => []).add(
            http.Response(
              jsonEncode({'error': error}),
              status,
              headers: {'content-type': 'application/json', ...headers},
            ),
          );

  /// Makes the server refuse the current tokens until they're refreshed, or, with [refreshToo], until the shopper
  /// signs in again.
  void expireTokens({bool refreshToo = false}) {
    _tokens.clear();
    if (refreshToo) _refreshTokens.clear();
  }

  /// The picture at an address this server gave out, or null for any other address.
  ImageProvider? imageFor(String url) {
    final upload = _uploads[url];
    return upload == null ? StylzDemoImage.forUrl(url) : MemoryImage(upload);
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final path = request.url.path.split('/').skip(3).map((part) => '/$part').join();
    final photo = request is http.MultipartRequest && request.files.isNotEmpty
        ? await request.files.first.finalize().toBytes()
        : null;
    final body = switch (request) {
      http.MultipartRequest() => <String, dynamic>{...request.fields},
      http.Request() when request.body.isNotEmpty => asJson(jsonDecode(request.body)),
      _ => <String, dynamic>{},
    };
    requests.add(StylzDemoRequest(path, body, photo: photo));
    if (delays) await Future<void>.delayed(_delayFor(path));
    final failures = _failures[path];
    final response = failures != null && failures.isNotEmpty
        ? failures.removeAt(0)
        : _respond(path, body, photo);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
      request: request,
    );
  }

  http.Response _respond(String path, Json body, Uint8List? photo) {
    try {
      final answer = _answer(path, body, photo);
      return http.Response.bytes(
        utf8.encode(jsonEncode(answer)),
        200,
        headers: {'content-type': 'application/json'},
      );
    } on _Refusal catch (refusal) {
      return http.Response.bytes(
        utf8.encode(jsonEncode({'error': refusal.error})),
        refusal.status,
        headers: {'content-type': 'application/json'},
      );
    }
  }

  static Duration _delayFor(String path) => Duration(
        milliseconds: switch (path) {
          '/r' || '/orders' => 80,
          '/config' || '/try-on-available' || '/auth/try-on-status' => 250,
          '/auth/score-outfit' || '/auth/similar' || '/auth/for-you' => 1300,
          '/auth/complete-look' || '/auth/style-search' || '/onboarding/face-data' => 2400,
          '/auth/try-on-upload' || '/auth/try-on' => 1200,
          _ => 500,
        },
      );

  Json _answer(String path, Json body, Uint8List? photo) {
    const signingIn = {'/auth/verify-otp', '/auth/partner-login'};
    if (body['token'] != null && !signingIn.contains(path)) _account(body);
    switch (path) {
      case '/config':
        return config;
      case '/auth/request-otp':
        final number = body.text('mobileNumber') ?? '';
        if (!RegExp(r'^\d{10}$').hasMatch(number)) {
          throw const _Refusal(400, 'Enter a 10-digit mobile number.');
        }
        final token = _id('otp');
        _otpNumbers[token] = number;
        return {'token': token};
      case '/auth/verify-otp':
        final number = _otpNumbers[body['token']];
        if (number == null || body['otp'] != otp) {
          throw const _Refusal(400, "That code isn't right. Please check it and try again.");
        }
        _otpNumbers.remove(body['token']);
        return _signIn(number);
      case '/auth/partner-login':
        return _signIn('partner');
      case '/auth/refresh-token':
        final number = _refreshTokens.remove(body['refreshToken']);
        if (number == null) throw const _Refusal(401, 'Please sign in again.');
        return _newTokens(number);
      case '/auth/delete-account':
        final account = _account(body);
        final number = _accounts.keys.firstWhere((key) => _accounts[key] == account);
        _accounts.remove(number);
        _tokens.removeWhere((_, owner) => owner == number);
        _refreshTokens.removeWhere((_, owner) => owner == number);
        return _ok;
      case '/onboarding/status':
        return _account(body).toStatus();
      case '/onboarding/basic-profile':
        _account(body).gender = _gender(body);
        return _ok;
      case '/onboarding/master-data':
        final gender = _account(body).gender;
        if (gender == null) throw const _Refusal(400, 'Choose your gender first.');
        return {'bodyShapes': _bodyShapes(gender)};
      case '/onboarding/user-info':
        final gender = _gender(body);
        final shape = body.text('bodyShape');
        if (!_bodyShapes(gender).any((known) => known['id'] == shape)) {
          throw const _Refusal(400, 'Select your body shape.');
        }
        _account(body)
          ..gender = gender
          ..bodyShape = shape;
        return _ok;
      case '/onboarding/face-data':
        _requirePhoto(photo);
        _account(body).faceDone = true;
        return _ok;
      case '/auth/score-outfit':
        return _score(_account(body), body);
      case '/auth/complete-look':
        return _looksFor(
          _viewed(body),
          _accountOrNull(body),
          limit: body.whole('maxCombinations') ?? 4,
        );
      case '/auth/similar':
        final viewed = DemoProduct.find(body.text('productUrl'));
        final account = _accountOrNull(body);
        final others = _ranked(account, viewed?.gender).where((item) => item != viewed).toList()
          ..sort((a, b) => _closeness(b, viewed).compareTo(_closeness(a, viewed)));
        return _results(others.take(body.whole('maxItems') ?? 4), account);
      case '/auth/for-you':
        final account = _account(body);
        if (!account.isComplete) throw _profileNeeded;
        return _results(_ranked(account, null), account);
      case '/auth/style-search':
        return _search(body, photo);
      case '/try-on-available':
        return {'available': true};
      case '/auth/try-on-images':
        return {'images': _account(body).photos};
      case '/auth/try-on-upload':
        _requirePhoto(photo);
        final id = _id('photo');
        final uploaded = {'imageId': id, 'imageUrl': 'stylz-demo://photo/$id'};
        _uploads[uploaded['imageUrl']!] = photo!;
        _account(body).photos.insert(0, uploaded);
        return uploaded;
      case '/auth/try-on-delete-image':
        _account(body).photos.removeWhere((saved) => saved['imageId'] == body['imageId']);
        return _ok;
      case '/auth/try-on':
        final account = _account(body);
        final used =
            account.photos.where((saved) => saved['imageId'] == body['imageId']).firstOrNull;
        if (used == null) throw const _Refusal(400, 'Choose a photo to try this on.');
        account.photos
          ..remove(used)
          ..insert(0, used);
        final requestId = _id('try-on');
        _tryOns[requestId] = _TryOn(
          productUrl: body.text('productUrl') ?? '',
          garmentImageUrl: body.text('garmentImageUrl') ?? '',
        );
        return {'requestId': requestId, 'status': 'running'};
      case '/auth/try-on-status':
        final account = _account(body);
        final tryOn = _tryOns[body['requestId']];
        if (tryOn == null) throw const _Refusal(400, "We couldn't find that try-on.");
        if (++tryOn.polls <= tryOnPolls) return {'status': 'running'};
        final done = {
          'imageUrl': 'stylz-demo://try-on/${DemoProduct.find(tryOn.productUrl)?.handle ?? 'any'}',
          'productUrl': tryOn.productUrl,
          'garmentImageUrl': tryOn.garmentImageUrl,
          'updatedOn': DateTime.now().toUtc().toIso8601String(),
        };
        account.tryOns
          ..removeWhere((past) => past['productUrl'] == tryOn.productUrl)
          ..insert(0, done);
        return {'status': 'completed', 'imageUrl': done['imageUrl']};
      case '/auth/try-on-last':
        final last = _account(body)
            .tryOns
            .where((past) => past['garmentImageUrl'] == body['garmentImageUrl'])
            .firstOrNull;
        return {'imageUrl': last?['imageUrl']};
      case '/auth/try-on-history':
        const pageSize = 10;
        final all = _account(body).tryOns;
        final page = body.whole('pageNumber') ?? 1;
        return {
          'items': all.skip((page - 1) * pageSize).take(pageSize).toList(),
          'pageNumber': page,
          'totalPages': (all.length / pageSize).ceil().clamp(1, 1000),
        };
      case '/r':
      case '/orders':
        return _ok;
    }
    throw const _Refusal(404, 'Not found.');
  }

  static const Json _ok = {'ok': true};
  static const _profileNeeded = _Refusal(400, 'Finish your style profile first.');

  String _id(String kind) => 'demo-$kind-${++_lastId}';

  Json _signIn(String number) {
    _accounts.putIfAbsent(number, _Account.new);
    return {..._newTokens(number), 'name': 'Asha', 'dob': '1996-04-18'};
  }

  Json _newTokens(String number) {
    final token = _id('token');
    final refreshToken = _id('refresh');
    _tokens[token] = number;
    _refreshTokens[refreshToken] = number;
    return {'token': token, 'refreshToken': refreshToken};
  }

  _Account? _accountOrNull(Json body) => body['token'] == null ? null : _account(body);

  _Account _account(Json body) =>
      _accounts[_tokens[body['token']]] ?? (throw const _Refusal(401, 'Please sign in again.'));

  static String _gender(Json body) => switch (body['gender']) {
        'MALE' || 'FEMALE' => '${body['gender']}',
        _ => throw const _Refusal(400, 'Select your gender.'),
      };

  static void _requirePhoto(Uint8List? photo) {
    if (photo == null) throw const _Refusal(400, 'Choose a photo to upload.');
  }

  List<DemoProduct> _ranked(_Account? account, StylzGender? gender) {
    final wanted = account?.gender ?? gender?.wireName;
    return demoCatalogue.where((item) => wanted == null || item.gender.wireName == wanted).toList()
      ..sort((a, b) => b.scoreFor(account?.bodyShape).compareTo(a.scoreFor(account?.bodyShape)));
  }

  static int _closeness(DemoProduct item, DemoProduct? to) =>
      (item.garment == to?.garment ? 2 : 0) +
      (item.garment.category == to?.garment.category ? 1 : 0);

  static Json _item(DemoProduct item, _Account? account) => {
        'id': item.product.id,
        'title': item.title,
        'imageUrl': item.imageUrl,
        'productUrl': item.productUrl,
        'brand': item.brand,
        'price': item.price,
        'currency': 'INR',
        'overallScore': account?.isComplete ?? false ? item.scoreFor(account?.bodyShape) : null,
      };

  static Json _results(Iterable<DemoProduct> found, _Account? account, {Json? query}) {
    final tabs = <String, List<Json>>{};
    for (final item in found) {
      tabs.putIfAbsent(item.garment.category, () => []).add(_item(item, account));
    }
    return {
      'grouped': false,
      'categories': [
        for (final tab in tabs.entries) {'type': tab.key, 'items': tab.value},
      ],
      'items': [for (final item in found) _item(item, account)],
      if (query != null) 'query': query,
    };
  }

  static Json _viewed(Json body) => {
        'id': null,
        'title': body['title'] ?? DemoProduct.find(body.text('productUrl'))?.title,
        'imageUrl': body['imageUrl'],
        'productUrl': body['productUrl'],
        'brand': null,
        'price': null,
        'currency': null,
        'overallScore': null,
      };

  Json _looksFor(Json viewed, _Account? account, {int limit = 4, Json? query}) {
    final anchor = DemoProduct.find(viewed.text('productUrl'));
    final all = _ranked(account, anchor?.gender).where((item) => item != anchor).toList();
    final tops = all.where((item) => const {
          DemoGarment.top,
          DemoGarment.shirt,
          DemoGarment.kurta,
        }.contains(item.garment));
    final bottoms = all.where((item) => item.garment.category == 'Bottoms');
    final extras = all
        .where((item) => const {'Shoes', 'Accessories', 'Jackets'}.contains(item.garment.category))
        .toList();
    final isBottom = anchor?.garment.category == 'Bottoms';
    final isWhole = const {DemoGarment.dress, DemoGarment.saree}.contains(anchor?.garment);
    final partners = isWhole ? extras : (isBottom ? tops : bottoms).toList();
    const names = [
      ('Warm and easy', 'Soft, earthy pieces that let the first one lead.'),
      ('Dressed up', 'A little shine and a sharper line for the evening.'),
      ('Off duty', 'Comfortable shapes in colours that sit well together.'),
      ('Something bolder', 'More contrast, for when you want to be noticed.'),
    ];
    final looks = [
      for (var i = 0; i < partners.length && i < limit && i < names.length; i++)
        {
          'type': names[i].$1,
          'description': names[i].$2,
          'items': [
            viewed,
            _item(partners[i], account),
            if (extras.isNotEmpty && extras[(i + 1) % extras.length] != partners[i])
              _item(extras[(i + 1) % extras.length], account),
          ],
        },
    ];
    return {
      'grouped': true,
      'categories': looks,
      'items': [for (final look in looks) ...look['items']! as List<Json>],
      if (query != null) 'query': query,
    };
  }

  Json _search(Json body, Uint8List? photo) {
    final account = _accountOrNull(body);
    switch (body['mode']) {
      case 'describe':
        final prompt = body.text('searchText') ?? '';
        final words =
            prompt.toLowerCase().split(RegExp('[^a-z]+')).where((word) => word.length > 2);
        int matches(DemoProduct item) {
          final text = '${item.title} ${item.garment.name} ${item.words}'.toLowerCase();
          return words.where(text.contains).length;
        }
        final found = _ranked(account, null).where((item) => matches(item) > 0).toList()
          ..sort((a, b) => matches(b).compareTo(matches(a)));
        return _results(found, account, query: {'mode': 'describe', 'prompt': prompt});
      case 'similar':
        final shopper = _account(body);
        _requirePhoto(photo);
        return _results(_ranked(shopper, null).take(8), shopper, query: {'mode': 'similar'});
      case 'complete':
        final shopper = _account(body);
        if (body.text('selectedItem') case final selected?) {
          final segment = asJson(jsonDecode(selected));
          final chosen = DemoProduct.find(segment.text('imageUrl')) ?? demoCatalogue.first;
          return {
            'kind': 'results',
            'data': _looksFor(_item(chosen, shopper), shopper, query: {'mode': 'complete'}),
          };
        }
        _requirePhoto(photo);
        final found = _ranked(shopper, null);
        final garments = [
          found.firstWhere((item) => item.garment == DemoGarment.kurta),
          found.firstWhere((item) => item.garment == DemoGarment.trousers),
        ];
        return {
          'kind': 'detected',
          'providedImage': 'stylz-demo://try-on/${garments.first.handle}',
          'items': [
            for (final item in garments)
              {
                'label': item.garment == DemoGarment.kurta ? 'Kurta' : 'Trousers',
                'segment': {
                  'category': item.garment.category,
                  'subCategory': item.garment.name,
                  'itemName': item.title,
                  'imageUrl': item.imageUrl,
                },
              },
          ],
        };
    }
    throw const _Refusal(400, 'Tell us what you have in mind.');
  }

  Json _score(_Account account, Json body) {
    if (!account.isComplete) throw _profileNeeded;
    final item = DemoProduct.find(body.text('productUrl'));
    final overall = item?.scoreFor(account.bodyShape) ?? 78;
    return {
      'overallScore': overall,
      'style': 'Contemporary classic',
      'idealFor': 'Festive lunches and relaxed evenings',
      'styleAdvice': 'Keep the rest of the outfit plain and let this piece lead.',
      'feedback': 'The colour sits close to your best shades and the cut follows your frame.',
      'components': [
        {
          'name': 'Colour',
          'suggestion': 'Pair it with camel, olive or deep teal.',
          'metrics': [
            {
              'name': 'Color',
              'score': (overall + 4).clamp(0, 100),
              'description': 'Close to the warm, muted shades in your palette.',
            },
          ],
        },
        {
          'name': 'Fit',
          'suggestion': 'Define the waist with a slim belt.',
          'metrics': [
            {
              'name': 'Fit',
              'score': (overall - 5).clamp(0, 100),
              'description': 'The cut balances your shoulders and hips.',
            },
          ],
        },
      ],
    };
  }

  static List<Json> _bodyShapes(String gender) => [
        for (final (id, title, first, second) in gender == 'FEMALE'
            ? const [
                (
                  'Hourglass',
                  'Balanced shoulders and hips',
                  'Shoulders and hips are about the same width',
                  'Clearly defined waist'
                ),
                (
                  'Triangle',
                  'Hips wider than shoulders',
                  'Hips are wider than shoulders',
                  'Defined waist'
                ),
                (
                  'Inverted Triangle',
                  'Shoulders wider than hips',
                  'Shoulders are wider than hips',
                  'Straighter waist'
                ),
                (
                  'Rectangle',
                  'Straight up and down',
                  'Shoulders, waist and hips are close in width',
                  'Little waist definition'
                ),
                (
                  'Oval',
                  'Fuller through the middle',
                  'Waist is the widest point',
                  'Slimmer legs and arms'
                ),
              ]
            : const [
                (
                  'Trapezoid',
                  'Broad shoulders, narrower waist',
                  'Shoulders are wider than hips',
                  'Waist tapers gently'
                ),
                (
                  'Inverted Triangle',
                  'Very broad shoulders',
                  'Shoulders are much wider than hips',
                  'Waist tapers sharply'
                ),
                (
                  'Rectangle',
                  'Straight up and down',
                  'Shoulders and hips are close in width',
                  'Little waist definition'
                ),
                (
                  'Triangle',
                  'Hips wider than shoulders',
                  'Waist and hips are wider than shoulders',
                  'Narrower chest'
                ),
                (
                  'Oval',
                  'Fuller through the middle',
                  'Waist is the widest point',
                  'Slimmer legs and arms'
                ),
              ])
          {
            'id': id.toUpperCase().replaceAll(' ', '_'),
            'shape': id,
            'name': id,
            'title': title,
            'description': [first, second],
            'gender': gender,
          },
      ];

  static Json _sampleConfig() => {
        'partner': 'demo-store',
        'enabled': true,
        'storeUrl': 'https://demo-store.example',
        'brand': {
          'name': 'Demo Store',
          'colors': {
            'primary': '#1F1F1F',
            'onPrimary': '#FFFFFF',
            'accent': '#B4552D',
            'surface': '#FFFFFF',
            'surfaceMuted': '#F5F2EE',
            'text': '#1F1F1F',
            'textMuted': '#6F6A64',
            'border': '#E3DDD5',
          },
          'cornerRadius': 8,
        },
        'links': {
          'terms': 'https://demo-store.example/terms',
          'privacy': 'https://demo-store.example/privacy',
          'support': 'https://demo-store.example/contact',
        },
        'features': {
          'search': true,
          'photoSearchSimilar': true,
          'photoSearchComplete': true,
          'voiceSearch': true,
          'justForYou': true,
          'outfitScoreProductPage': true,
          'outfitScoreCatalog': true,
          'completeTheLook': true,
          'completeTheLookMaxCombinations': 4,
          'similar': true,
          'similarMaxItems': 4,
          'tryOn': true,
          'introBanner': false,
          'productBrand': true,
        },
        'entryPoint': {'mode': 'search', 'label': 'Ask your stylist…'},
        'shopperGender': null,
      };
}

class _Account {
  String? gender;
  String? bodyShape;
  bool faceDone = false;
  final List<Json> photos = [];
  final List<Json> tryOns = [];

  bool get isComplete => gender != null && bodyShape != null && faceDone;

  Json toStatus() => {
        'step': gender == null
            ? 'userInfo'
            : bodyShape == null
                ? 'bodyShape'
                : faceDone
                    ? 'complete'
                    : 'faceScan',
        'faceScanCompleted': faceDone,
        'profile': {
          'name': 'Asha',
          'email': null,
          'gender': gender,
          'bodyShapeId': bodyShape,
        },
      };
}

class _TryOn {
  _TryOn({required this.productUrl, required this.garmentImageUrl});

  final String productUrl;
  final String garmentImageUrl;
  int polls = 0;
}

class _Refusal implements Exception {
  const _Refusal(this.status, this.error);

  final int status;
  final String error;
}
