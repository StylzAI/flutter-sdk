import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/json.dart';
import 'package:stylz_sense/src/models.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

final _readers = <String, Object Function(Json)>{
  'complete-look': StylzResults.fromJson,
  'config': StylzConfig.fromJson,
  'for-you': StylzResults.fromJson,
  'master-data': (json) => json.list('bodyShapes', StylzBodyShape.fromJson),
  'onboarding-status': StylzProfile.fromJson,
  'score-outfit': StylzOutfitScore.fromJson,
  'search-complete-detected': StylzLookSearch.fromJson,
  'search-describe': StylzResults.fromJson,
  'similar': StylzResults.fromJson,
  'try-on-history': StylzTryOnHistory.fromJson,
  'try-on-images': (json) => json.list('images', StylzTryOnPhoto.fromJson),
  'verify-otp': StylzSignIn.fromJson,
};

Object? _change(Object? value, Object? Function(Object? leaf) change, {bool addUnknown = false}) =>
    switch (value) {
      Map() => {
          for (final entry in value.entries)
            '${entry.key}': _change(entry.value, change, addUnknown: addUnknown),
          if (addUnknown) 'addedLater': {'nested': true},
        },
      List() => [for (final item in value) _change(item, change, addUnknown: addUnknown)],
      _ => change(value),
    };

Set<String> _keys(Object? value, [String path = '']) => switch (value) {
      Map() => {
          for (final entry in value.entries) ...{
            '$path.${entry.key}',
            ..._keys(entry.value, '$path.${entry.key}'),
          },
        },
      List() => {for (final item in value) ..._keys(item, '$path[]')},
      _ => const {},
    };

void main() {
  test('every sample in the contract has a model', () {
    final samples = Directory('test/samples')
        .listSync()
        .map((file) => file.uri.pathSegments.last.replaceAll('.json', ''));
    expect(_readers.keys, unorderedEquals(samples));
  });

  for (final MapEntry(key: name, value: read) in _readers.entries) {
    test('$name survives unknown fields, nulls, wrong types and missing fields', () {
      final json = sample(name);
      read(json);
      read(asJson(_change(json, (leaf) => leaf, addUnknown: true)));
      read(asJson(_change(json, (_) => null)));
      read(asJson(_change(json, (_) => const ['unexpected'])));
      read({for (final key in json.keys) key: null});
      read({for (final key in json.keys) key: 'unexpected'});
      read(const {});
    });
  }

  test('config', () {
    final config = StylzConfig.fromJson(sample('config'));
    expect(config.enabled, isTrue);
    expect(config.brand.name, 'Example Store');
    expect(config.brand.headingFont, 'Playfair Display');
    expect(config.termsUrl, 'https://example-store.test/terms');
    expect(config.has(StylzFeature.tryOn), isTrue);
    expect(config.has(StylzFeature.introBanner), isFalse);
    expect(config.similarMaxItems, 4);
    expect(config.entryPointLabel, 'Ask your stylist…');
    expect(config.shopperGender, isNull);
  });

  test('results keep their order, tabs and looks', () {
    final looks = StylzResults.fromJson(sample('complete-look'));
    expect(looks.grouped, isTrue);
    expect(looks.categories.map((look) => look.title), ['Warm and easy', 'Dressed up']);
    expect(looks.categories.first.items[1].overallScore, 84);
    expect(looks.categories.first.items.first.priceLabel, isNull);

    final search = StylzResults.fromJson(sample('search-describe'));
    expect(search.grouped, isFalse);
    expect(search.prompt, 'something for a haldi');
    expect(search.items.first.priceLabel, '₹2,499');
  });

  test('a product without a link is left out, since it could not be opened', () {
    final results = StylzResults.fromJson({
      'items': [
        {'title': 'No link'},
        {'productUrl': 'https://example-store.test/products/a'},
      ],
    });
    expect(results.items.single.title, isNull);
  });

  test('prices', () {
    String? label(num? price, [String? currency]) =>
        StylzProduct(productUrl: '', price: price, currency: currency).priceLabel;
    expect(label(null), isNull);
    expect(label(899), '₹899');
    expect(label(123456, 'INR'), '₹1,23,456');
    expect(label(2199.5, 'INR'), '₹2,199.50');
    expect(label(1234567, 'USD'), 'USD 1,234,567');
  });

  test('score, profile, body shapes, photos and history', () {
    final score = StylzOutfitScore.fromJson(sample('score-outfit'));
    expect(score.overallScore, 91);
    expect(score.components.last.metrics.single.score, 87);

    final profile = StylzProfile.fromJson(sample('onboarding-status'));
    expect(profile.nextStep, StylzProfileStep.faceScan);
    expect(profile.gender, StylzGender.female);

    final shapes = sample('master-data').list('bodyShapes', StylzBodyShape.fromJson);
    expect(shapes.first.description, hasLength(2));

    final history = StylzTryOnHistory.fromJson(sample('try-on-history'));
    expect(history.items.single.updatedOn, DateTime.utc(2026, 12, 20, 10, 15));
    expect(history.hasMore, isFalse);
  });

  test('a profile step added later does not lock the shopper out', () {
    expect(StylzProfile.fromJson({'step': 'shoeSize'}).nextStep, StylzProfileStep.complete);
  });

  test("a photo search offers the garments, then sends the chosen one's segment back unchanged",
      () async {
    final detected = sample('search-complete-detected');
    final forms = <String>[];
    final scripted = ScriptedSense((request) {
      if (request.path == '/r') return json({'ok': true});
      forms.add(utf8.decode(request.request.bodyBytes, allowMalformed: true));
      return json(forms.length == 1 ? detected : {'kind': 'results', 'data': sample('similar')});
    });
    await scripted.startSignedIn();
    final photo = await StylzDemoPhotoPicker().pick(StylzPhotoSource.gallery, StylzPhotoUse.search);

    final search = await scripted.sense.api.completeLookFromPhoto(photo!);
    expect(search.results, isNull);
    expect(search.garments.map((garment) => garment.label), ['Kurta', 'Trousers']);

    final results = await scripted.sense.api
        .completeLookForGarment(search.garments.last, photoUrl: search.photoUrl);
    expect(results.items, isNotEmpty);
    expect(forms.first, contains('content-type: image/png'));
    expect(forms.last, contains(jsonEncode(asJson((detected['items'] as List)[1])['segment'])));
    expect(forms.last, contains('https://example-store.test/uploads/photo.jpg'));
  });

  test("the demo server's answers have every field the contract's samples have", () async {
    final demo = DemoSense();
    await demo.signIn();
    await demo.completeProfile();
    final token = asJson(jsonDecode((await demo.server.post(
      Uri.parse('https://demo.invalid/v1/demo/auth/request-otp'),
      body: jsonEncode({'mobileNumber': '9999900000'}),
    ))
        .body))['token'];

    Future<Json> post(String path, Json body) async => asJson(jsonDecode((await demo.server.post(
          Uri.parse('https://demo.invalid/v1/demo$path'),
          body: jsonEncode(body),
        ))
            .body));
    Future<Json> form(String path, Map<String, String> fields) async {
      final photo = (await demo.sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.search))!;
      final request = http.MultipartRequest('POST', Uri.parse('https://demo.invalid/v1/demo$path'))
        ..fields.addAll(fields)
        ..files.add(http.MultipartFile.fromBytes('image', photo.bytes));
      final response = await http.Response.fromStream(await demo.server.send(request));
      return asJson(jsonDecode(response.body));
    }

    final signIn = await post('/auth/verify-otp', {'token': token, 'otp': StylzDemoServer.otp});
    final me = {'token': '${signIn['token']}'};
    final product = StylzDemoServer.products.first;
    final viewed = {'productUrl': product.productUrl, 'imageUrl': product.imageUrl};
    final photo = await form('/auth/try-on-upload', me);
    final tryOn = await post('/auth/try-on', {
      ...me,
      'imageId': photo['imageId'],
      'productUrl': product.productUrl,
      'garmentImageUrl': product.imageUrl,
    });
    for (var i = 0; i <= StylzDemoServer.tryOnPolls; i++) {
      await post('/auth/try-on-status', {...me, 'requestId': tryOn['requestId']});
    }

    final partnerSignIn = await post('/auth/partner-login', {'token': 'partner-token'});
    expect(_keys(partnerSignIn), containsAll(_keys(sample('verify-otp'))));

    final answers = {
      'verify-otp': signIn,
      'onboarding-status': await post('/onboarding/status', me),
      'master-data': await post('/onboarding/master-data', me),
      'score-outfit': await post('/auth/score-outfit', {...me, ...viewed}),
      'complete-look': await post('/auth/complete-look', {...me, ...viewed}),
      'similar': await post('/auth/similar', {...me, ...viewed}),
      'for-you': await post('/auth/for-you', me),
      'search-describe':
          await form('/auth/style-search', {...me, 'mode': 'describe', 'searchText': 'haldi'}),
      'try-on-images': await post('/auth/try-on-images', me),
      'try-on-history': await post('/auth/try-on-history', me),
    };
    for (final MapEntry(key: name, value: answer) in answers.entries) {
      expect(_keys(answer), containsAll(_keys(sample(name))), reason: name);
    }
  });
}
