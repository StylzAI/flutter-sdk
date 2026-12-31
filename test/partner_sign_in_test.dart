import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/screens/sign_in_screen.dart';
import 'package:stylz_sense/src/screens/style_profile_screen.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _token = 'signed.by.partner';
const _progress = 'Signing you in…';

/// The partner app's own login, answered by the test.
class _PartnerLogin {
  final List<Completer<String?>> asked = [];

  Future<String?> call(BuildContext context) {
    final answer = Completer<String?>();
    asked.add(answer);
    return answer.future;
  }
}

class _FullStorage extends StylzMemoryStorage {
  @override
  Future<void> writeSecret(String key, String? value) async {
    if (value != null) throw StateError('keystore');
  }
}

void main() {
  final product = StylzDemoServer.products.first;
  final phoneScreen = find.byType(StylzSignInScreen);
  final score = find.text('Your unique outfit score');

  /// A shopper who finished their style profile earlier and is signed out now.
  Future<void> returning(DemoSense demo) async {
    await demo.sense.start();
    final signIn = demo.sense.session.startPartnerSignIn();
    await signIn.finish(_token);
    signIn.end();
    await demo.completeProfile();
    await demo.sense.session.signOut();
    demo.server.requests.clear();
  }

  Future<void> settleBriefly(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> tapScore(WidgetTester tester) => tester.tapOnce('Outfit score');

  testWidgets('a shopper logged in to the partner app goes straight to their score',
      (tester) async {
    var asked = 0;
    final demo = DemoSense(signIn: (_) async {
      asked++;
      return _token;
    });
    await returning(demo);
    await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: product));
    expect(asked, 0);

    await tester.tapText('Outfit score');
    expect(score, findsOneWidget);
    expect(find.text('Fit'), findsOneWidget);
    expect(asked, 1);
    expect(demo.sentTo('/auth/partner-login').single.body, {'token': _token});
    expect(demo.sense.session.shopperName, 'Asha');
    expect(
      demo.server.events.where((event) => event.startsWith('login')),
      ['login_open', 'login_success'],
    );
    expect(demo.eventData(StylzEvent.loginOpen), containsPair('source', 'score_badge'));
    expect(demo.calls.errors, isEmpty);
  });

  testWidgets('a new shopper goes on to the style profile steps', (tester) async {
    final demo = DemoSense(signIn: (_) async => _token);
    await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: product));
    await tester.tapText('Outfit score');
    expect(find.byType(StylzStyleProfileScreen), findsOneWidget);
    expect(demo.sense.session.isSignedIn, isTrue);
  });

  testWidgets('an expired session asks the partner app again', (tester) async {
    final demo = DemoSense(signIn: (_) async => _token);
    await returning(demo);
    await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: product));
    await tester.tapText('Outfit score');
    await tester.goBack();
    demo.sense.scores.clear();
    demo.server.expireTokens(refreshToo: true);

    await tester.tapText('Outfit score');
    await tester.tapText('Sign in');
    expect(find.text('Fit'), findsOneWidget);
    expect(phoneScreen, findsNothing);
    expect(demo.sentTo('/auth/partner-login'), hasLength(2));
  });

  testWidgets('a shopper who chooses not to log in is left where they were', (tester) async {
    var asked = 0;
    final demo = DemoSense(signIn: (_) async {
      asked++;
      return null;
    });
    await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: product));
    await tester.tapText('Outfit score');
    expect(phoneScreen, findsNothing);
    expect(score, findsNothing);
    expect(demo.sentTo('/auth/partner-login'), isEmpty);
    expect(demo.calls.errors, isEmpty);

    await tester.tapText('Outfit score');
    expect(asked, 2);
  });

  group('the phone screen opens without an error, and the error is reported, when', () {
    Future<void> expectPhoneScreen(WidgetTester tester, DemoSense demo) async {
      await tester.pumpHost(demo.sense, StylzOutfitScoreButton(product: product));
      await tester.tapText('Outfit score');
      expect(phoneScreen, findsOneWidget);
      expect(find.text(_progress), findsNothing);
      expect(find.textContaining('went wrong'), findsNothing);
      expect(demo.calls.errors, hasLength(1));
      expect(demo.server.events.where((event) => event == 'login_open'), hasLength(1));

      await tester.enterText(find.byType(TextField), '9999900000');
      await tester.pump();
      await tester.tapText('Send verification code');
      await tester.enterText(find.byType(TextField), StylzDemoServer.otp);
      await tester.pumpAndSettle();
      expect(find.byType(StylzStyleProfileScreen), findsOneWidget);
    }

    for (final (name, signIn) in <(String, Future<String?> Function(BuildContext))>[
      ('the partner app fails', (_) async => throw StateError('no backend')),
      ('the partner app fails at once', (_) => throw StateError('no backend')),
      ('the token is empty', (_) async => ''),
    ]) {
      testWidgets(name, (tester) async {
        final demo = DemoSense(signIn: signIn);
        await expectPhoneScreen(tester, demo);
        expect(demo.calls.errors.single, isStateError);
        expect(demo.sentTo('/auth/partner-login'), isEmpty);
      });
    }

    for (final status in [400, 401, 404, 429, 502]) {
      testWidgets('the token is answered with $status', (tester) async {
        final demo = DemoSense(signIn: (_) async => _token);
        demo.server.failNext('/auth/partner-login', status: status);
        await expectPhoneScreen(tester, demo);
        expect(
          demo.calls.errors.single,
          isA<StylzException>().having((error) => error.status, 'status', status),
        );
      });
    }

    testWidgets('the answer has no session in it', (tester) async {
      final scripted = ScriptedSense((_) => json({}), signIn: (_) async => _token);
      await tester.pumpHost(scripted.sense, const StylzOutfitScoreButton(product: kurta));
      await tester.tapText('Outfit score');
      expect(phoneScreen, findsOneWidget);
      expect(scripted.calls.errors.single, isA<StylzException>());
    });
  });

  testWidgets('a session that cannot be kept on the phone still counts as signed in',
      (tester) async {
    final results = <bool>[];
    final scripted = ScriptedSense(
      (_) => json(sample('verify-otp')),
      storage: _FullStorage(),
      signIn: (_) async => _token,
    );
    await tester.openFrom(
      scripted.sense,
      (context) async => results.add(await ensureSignedIn(context, source: 'profile')),
    );
    expect(results, [true]);
    expect(phoneScreen, findsNothing);
    expect(scripted.calls.errors.single, isStateError);
  });

  testWidgets('a login that takes minutes still counts, and taps meanwhile start no other',
      (tester) async {
    final login = _PartnerLogin();
    final demo = DemoSense(signIn: login.call);
    await returning(demo);
    late BuildContext page;
    await tester.pumpHost(
      demo.sense,
      Column(
        children: [
          Builder(builder: (context) {
            page = context;
            return const SizedBox();
          }),
          StylzOutfitScoreButton(product: product),
          StylzOutfitScoreBadge(product: product),
          StylzTryOnButton(product: product),
        ],
      ),
    );
    await tapScore(tester);
    await tester.tap(find.byType(StylzOutfitScoreBadge));
    await tester.tap(find.byType(StylzTryOnButton));
    if (!page.mounted) return;
    unawaited(demo.sense.openProfile(page));
    await tester.pump(const Duration(minutes: 20));
    expect(login.asked, hasLength(1));
    expect(demo.server.events.where((event) => event == 'login_open'), hasLength(1));

    login.asked.single.complete(_token);
    await tester.pumpAndSettle();
    expect(score, findsOneWidget);
    expect(login.asked, hasLength(1));
  });

  group('while the token is exchanged', () {
    late Completer<http.Response> answer;
    late ScriptedSense scripted;

    setUp(() {
      scripted = ScriptedSense(
        (request) => switch (request.path) {
          '/auth/partner-login' => answer.future,
          '/onboarding/status' => json({'step': 'complete'}),
          '/auth/score-outfit' => json(sample('score-outfit')),
          _ => json({'ok': true}),
        },
        signIn: (_) async => _token,
      );
    });

    Future<void> tapAndWait(WidgetTester tester, {double textScale = 1}) async {
      answer = Completer();
      await tester.pumpHost(
        scripted.sense,
        const StylzOutfitScoreButton(product: kurta),
        textScale: textScale,
      );
      await tapScore(tester);
      await settleBriefly(tester);
      expect(find.text(_progress), findsOneWidget);
    }

    testWidgets('progress is shown, then the score', (tester) async {
      await tapAndWait(tester);
      answer.complete(json(sample('verify-otp')));
      await tester.pumpAndSettle();
      expect(find.text(_progress), findsNothing);
      expect(score, findsOneWidget);
    });

    testWidgets('going back stops the sign-in, and the next tap starts again', (tester) async {
      await tapAndWait(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(_progress), findsNothing);
      final abandoned = answer;
      answer = Completer()..complete(json(sample('verify-otp')));
      abandoned.complete(json(sample('verify-otp')));
      await tester.pumpAndSettle();
      expect(scripted.sense.session.isSignedIn, isFalse);
      expect(phoneScreen, findsNothing);
      expect(score, findsNothing);

      await tester.tapText('Outfit score');
      expect(score, findsOneWidget);
    });

    testWidgets('signing out stops it, whatever the answer', (tester) async {
      for (final late in [json(sample('verify-otp')), json({}, 502)]) {
        await tapAndWait(tester);
        await scripted.sense.session.signOut();
        answer.complete(late);
        await tester.pumpAndSettle();
        expect(scripted.sense.session.isSignedIn, isFalse);
        expect(await scripted.storage.readSecret('session'), isNull);
        expect(find.text(_progress), findsNothing);
        expect(phoneScreen, findsNothing);
        expect(score, findsNothing);
      }
      expect(
        scripted.sentTo('/r').map((event) => event['eventName']),
        isNot(contains('login_success')),
      );
    });

    testWidgets('disposing the SDK stops it', (tester) async {
      await tapAndWait(tester);
      await tester.pumpWidget(const SizedBox());
      scripted.sense.dispose();
      answer.complete(json(sample('verify-otp')));
      await tester.pumpAndSettle();
      expect(scripted.sense.session.isSignedIn, isFalse);
      expect(tester.takeException(), isNull);
    });

    for (final (size, textScale) in layouts) {
      testWidgets('progress fits $size at ${textScale}x text', (tester) async {
        final handle = tester.ensureSemantics();
        tester.useSize(size);
        await tapAndWait(tester, textScale: textScale);
        await tester.expectAccessible();
        expectAnnounced(_progress);
        answer.complete(json(sample('verify-otp')));
        await tester.pumpAndSettle();
        handle.dispose();
      });
    }
  });

  group('while the partner app is asked', () {
    testWidgets('signing out stops it, and the next shopper can sign in', (tester) async {
      final login = _PartnerLogin();
      final demo = DemoSense(signIn: login.call);
      await returning(demo);
      await tester.pumpHost(
        demo.sense,
        Column(
          children: [
            StylzOutfitScoreBadge(product: product),
            StylzOutfitScoreButton(product: product),
          ],
        ),
      );
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      await demo.sense.session.signOut();
      await tapScore(tester);
      expect(login.asked, hasLength(2));

      login.asked.first.complete('signed.for.the-last-shopper');
      await settleBriefly(tester);
      expect(demo.sentTo('/auth/partner-login'), isEmpty);
      expect(demo.sense.session.isSignedIn, isFalse);

      login.asked.last.complete(_token);
      await tester.pumpAndSettle();
      expect(demo.sentTo('/auth/partner-login').single.body, {'token': _token});
      expect(score, findsOneWidget);
    });

    testWidgets('signing out keeps the phone screen closed when the partner app then fails',
        (tester) async {
      final login = _PartnerLogin();
      final demo = DemoSense(signIn: login.call);
      await tester.pumpHost(demo.sense, StylzOutfitScoreBadge(product: product));
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      await demo.sense.session.signOut();
      login.asked.single.completeError(StateError('logged out'));
      await tester.pumpAndSettle();
      expect(phoneScreen, findsNothing);
      expect(demo.calls.errors, hasLength(1));
    });

    testWidgets('disposing the SDK stops it', (tester) async {
      final login = _PartnerLogin();
      final demo = DemoSense(signIn: login.call);
      await tester.pumpHost(demo.sense, StylzOutfitScoreBadge(product: product));
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      demo.sense.dispose();
      login.asked.single.complete(_token);
      await tester.pumpAndSettle();
      expect(demo.sentTo('/auth/partner-login'), isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('leaving the page it was opened from stops it', (tester) async {
      final login = _PartnerLogin();
      final demo = DemoSense(signIn: login.call);
      await tester.pumpHost(demo.sense, StylzOutfitScoreBadge(product: product));
      await tester.tap(find.byType(StylzOutfitScoreBadge));
      await tester.pumpHost(demo.sense, const Text('Another page'));
      login.asked.single.complete(_token);
      await tester.pumpAndSettle();
      expect(demo.sentTo('/auth/partner-login'), isEmpty);
      expect(phoneScreen, findsNothing);
    });
  });

  testWidgets('the partner app opens its login in its own look, over our pages', (tester) async {
    final looks = <Color>[];
    final demo = DemoSense(signIn: (context) async {
      looks.add(Theme.of(context).scaffoldBackgroundColor);
      await showDialog<void>(
        context: context,
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Partner login'),
        ),
      );
      return _token;
    });
    await returning(demo);
    await tester.openFrom(demo.sense, demo.sense.openJustForYou);
    await tester.tapOnce('Make these picks personal');
    await settleBriefly(tester);
    expect(looks, [Colors.pink]);
    await tester.tap(find.text('Partner login'));
    await tester.pumpAndSettle();
    expect(demo.sense.session.isSignedIn, isTrue);
    expect(demo.sentTo('/auth/for-you'), hasLength(1));
  });

  testWidgets("the partner's token is never stored or printed", (tester) async {
    final printed = <String?>[];
    final print = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    for (final answer in [
      json({'error': 'Refused.'}, 401),
      json(sample('verify-otp'))
    ]) {
      final storage = StylzMemoryStorage();
      final scripted = ScriptedSense(
        storage: storage,
        (request) => request.path == '/auth/partner-login' ? answer : json({'step': 'complete'}),
        signIn: (_) async => _token,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.openFrom(scripted.sense, scripted.sense.openProfile);
      expect('${storage.values} ${storage.secrets}', isNot(contains(_token)));
      expect(scripted.calls.errors.join(), isNot(contains(_token)));
      expect(scripted.sentTo('/r').join(), isNot(contains(_token)));
    }
    debugPrint = print;
    expect(printed.join(), allOf(contains('Refused.'), isNot(contains(_token))));
  });
}
