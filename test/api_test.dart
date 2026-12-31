import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('requests carry the partner key, app id, preview code and token', () async {
    final scripted = ScriptedSense((_) => json(sample('for-you')), previewCode: 'try-me');
    await scripted.startSignedIn();
    await scripted.sense.api.forYou();

    final config = scripted.requests.first.request;
    expect('${config.url}', 'https://sense.test/v1/pk_example/config?preview=try-me');
    expect(config.method, 'GET');
    final forYou = scripted.requests.last.request;
    expect(forYou.method, 'POST');
    expect(forYou.headers['X-Stylz-App'], 'com.example.shop');
    expect(scripted.sentTo('/auth/for-you').single, {'token': 'token-1'});
  });

  test('a call that needs a shopper asks for sign-in without a request', () async {
    final scripted = ScriptedSense((_) => json({}));
    await scripted.sense.start();
    await expectLater(scripted.sense.api.forYou(), failsWith(StylzErrorKind.signInNeeded));
    expect(scripted.requests.map((request) => request.path), ['/config']);
  });

  group('an expired token', () {
    test('is refreshed once for calls made at the same time, and each is retried', () async {
      final refreshing = Completer<http.Response>();
      final scripted = ScriptedSense((request) {
        if (request.path == '/auth/refresh-token') return refreshing.future;
        return request.body['token'] == 'token-2'
            ? json(sample('for-you'))
            : json({'error': 'Expired'}, 401);
      });
      await scripted.startSignedIn();

      final calls = [
        scripted.sense.api.forYou(),
        scripted.sense.api.tryOnPhotos(),
        scripted.sense.api.similar(kurta.productUrl),
      ];
      await pumpEventQueue();
      refreshing.complete(json({'token': 'token-2', 'refreshToken': 'refresh-2'}));
      await Future.wait(calls);

      expect(scripted.sentTo('/auth/refresh-token'), [
        {'refreshToken': 'refresh-1'},
      ]);
      expect(scripted.sense.session.isSignedIn, isTrue);
      expect(await scripted.storage.readSecret('session'), contains('refresh-2'));
    });

    test('is not refreshed again by a 401 that arrives after the refresh', () async {
      final slow = Completer<http.Response>();
      final scripted = ScriptedSense((request) {
        if (request.path == '/auth/refresh-token') return json({'token': 'token-2'});
        if (request.body['token'] == 'token-2') return json({});
        return request.path == '/auth/for-you' ? json({}, 401) : slow.future;
      });
      await scripted.startSignedIn();
      final late = scripted.sense.api.tryOnPhotos();
      await scripted.sense.api.forYou();
      slow.complete(json({}, 401));
      await late;
      expect(scripted.sentTo('/auth/refresh-token'), hasLength(1));
    });

    test('signs the shopper out when the refresh is refused', () async {
      final scripted = ScriptedSense((_) => json({'error': 'Expired'}, 401));
      await scripted.startSignedIn();
      var told = 0;
      scripted.sense.session.addListener(() => told++);

      await expectLater(scripted.sense.api.forYou(), failsWith(StylzErrorKind.signInNeeded));
      expect(scripted.sense.session.isSignedIn, isFalse);
      expect(told, 1);
      expect(await scripted.storage.readSecret('session'), isNull);
    });

    test('keeps the shopper signed in when the refresh only failed to connect', () async {
      final scripted = ScriptedSense((request) => request.path == '/auth/refresh-token'
          ? throw http.ClientException('offline')
          : json({}, 401));
      await scripted.startSignedIn();
      await expectLater(scripted.sense.api.forYou(), failsWith(StylzErrorKind.connection));
      expect(scripted.sense.session.isSignedIn, isTrue);
    });

    test('does not stop a call that works signed out', () async {
      final scripted = ScriptedSense((request) =>
          request.body.containsKey('token') || request.path == '/auth/refresh-token'
              ? json({}, 401)
              : json(sample('similar')));
      await scripted.startSignedIn();
      final results = await scripted.sense.api.similar(kurta.productUrl);
      expect(results.items, hasLength(2));
      expect(scripted.sense.session.isSignedIn, isFalse);
    });

    test('is refreshed before the request when the token says it has expired', () async {
      const expired = 'e30.eyJleHAiOjF9.x';
      final scripted = ScriptedSense((request) =>
          request.path == '/auth/refresh-token' ? json({'token': 'token-2'}) : json({}));
      await scripted.startSignedIn(token: expired);
      await scripted.sense.api.tryOnPhotos();
      expect(scripted.sentTo('/auth/try-on-images'), [
        {'token': 'token-2'},
      ]);
    });

    test('is not restored when the shopper signs out during the refresh', () async {
      final refreshing = Completer<http.Response>();
      final scripted = ScriptedSense((request) => switch (request.path) {
            '/auth/refresh-token' => refreshing.future,
            '/r' => json({'ok': true}),
            _ => json({}, 401),
          });
      await scripted.startSignedIn();
      final call = expectLater(scripted.sense.api.forYou(), failsWith(StylzErrorKind.signInNeeded));
      await pumpEventQueue();
      await scripted.sense.session.signOut();
      refreshing.complete(json({'token': 'token-2', 'refreshToken': 'refresh-2'}));
      await call;
      expect(scripted.sense.session.isSignedIn, isFalse);
      expect(await scripted.storage.readSecret('session'), isNull);
    });
  });

  group('errors', () {
    Future<void> check(http.Response response, StylzErrorKind kind, String message) async {
      final scripted = ScriptedSense((_) => response);
      await scripted.startSignedIn();
      await expectLater(scripted.sense.api.tryOnPhotos(), failsWith(kind, message));
    }

    test('show the server text', () async {
      await check(json({'error': 'Pick one.'}, 400), StylzErrorKind.invalid, 'Pick one.');
      await check(json({'error': 'Too dark.'}, 422), StylzErrorKind.photoRejected, 'Too dark.');
      await check(json({'error': 'Not here.'}, 404), StylzErrorKind.unavailable, 'Not here.');
      await check(json({'error': 'Our fault.'}, 502), StylzErrorKind.server, 'Our fault.');
    });

    test('have text of their own when the server sends none', () async {
      await check(
        http.Response('<html>Bad gateway</html>', 502),
        StylzErrorKind.server,
        'Something went wrong. Please try again.',
      );
      await check(
        http.Response('<html>Captive portal</html>', 200),
        StylzErrorKind.server,
        'Something went wrong. Please try again.',
      );
    });

    test('say how long to wait after too many requests', () async {
      final scripted =
          ScriptedSense((_) => json({'error': 'Slow down.'}, 429, const {'retry-after': '30'}));
      await scripted.sense.start();
      await expectLater(
        scripted.sense.api.requestOtp('9999900000'),
        throwsA(isA<StylzException>()
            .having((error) => error.kind, 'kind', StylzErrorKind.tooManyRequests)
            .having((error) => error.retryAfter, 'retryAfter', const Duration(seconds: 30))),
      );
    });

    test('cover no connection', () async {
      final scripted = ScriptedSense((_) => throw http.ClientException('offline'));
      await scripted.startSignedIn();
      await expectLater(scripted.sense.api.tryOnPhotos(), failsWith(StylzErrorKind.connection));
    });

    testWidgets('cover a server that never answers', (tester) async {
      final scripted = ScriptedSense((_) => Completer<http.Response>().future);
      await scripted.startSignedIn();
      Object? error;
      unawaited(scripted.sense.api.tryOnPhotos().then((_) {}, onError: (Object e) => error = e));
      await tester.pump(const Duration(seconds: 14));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(error, isA<StylzException>());
    });
  });

  group('a try-on', () {
    Future<(ScriptedSense, Future<Object?>)> start(
      WidgetTester tester,
      List<http.Response> statuses, {
      bool Function()? keepWaiting,
    }) async {
      final scripted = ScriptedSense((request) => request.path == '/auth/try-on'
          ? json({'requestId': 'r1', 'status': 'running'})
          : statuses.length > 1
              ? statuses.removeAt(0)
              : statuses.single);
      await scripted.startSignedIn();
      final result = scripted.sense.api
          .tryOn(photoId: 'p1', product: kurta, keepWaiting: keepWaiting)
          .then<Object?>((url) => url, onError: (Object error) => error);
      return (scripted, result);
    }

    testWidgets('is polled every 2 seconds, through a busy server, until it is ready',
        (tester) async {
      final (scripted, result) = await start(tester, [
        json({'status': 'running'}),
        json({}, 429, const {'retry-after': '5'}),
        json({'status': 'completed', 'imageUrl': 'https://x.test/done.jpg'}),
      ]);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(scripted.sentTo('/auth/try-on-status'), hasLength(2));
      await tester.pump(const Duration(seconds: 4));
      expect(scripted.sentTo('/auth/try-on-status'), hasLength(2));
      await tester.pump(const Duration(seconds: 1));
      expect(await result, 'https://x.test/done.jpg');
    });

    testWidgets('gives up after 60 polls', (tester) async {
      final (scripted, result) = await start(tester, [
        json({'status': 'running'})
      ]);
      for (var i = 0; i < 61; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      expect(await result, isA<StylzException>());
      expect(scripted.sentTo('/auth/try-on-status'), hasLength(60));
    });

    testWidgets('fails on an ending the contract does not describe', (tester) async {
      final (_, result) = await start(tester, [
        json({'status': 'failed'})
      ]);
      await tester.pump(const Duration(seconds: 2));
      expect(await result, isA<StylzException>());
    });

    testWidgets('stops when the shopper leaves', (tester) async {
      final (scripted, result) = await start(
          tester,
          [
            json({'status': 'running'})
          ],
          keepWaiting: () => false);
      await tester.pump(const Duration(seconds: 2));
      expect(await result, isNull);
      expect(scripted.sentTo('/auth/try-on-status'), isEmpty);
    });
  });
}
