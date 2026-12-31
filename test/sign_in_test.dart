import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:stylz_sense/src/flows.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _send = 'Send verification code';
const _wrongCode = 'That code is wrong or has expired. Check it, or ask for a new one.';

void main() {
  late List<bool> results;
  setUp(() => results = []);

  Future<void> openSignIn(
    WidgetTester tester,
    StylzSense sense, {
    String source = 'profile',
    double textScale = 1,
  }) =>
      tester.openFrom(
        sense,
        (context) async => results.add(await ensureSignedIn(context, source: source)),
        textScale: textScale,
      );

  Future<void> enter(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
  }

  Future<void> askForCode(WidgetTester tester, [String number = '9999900000']) async {
    await enter(tester, number);
    await tester.tapText(_send);
  }

  int codesSent(DemoSense demo) =>
      demo.server.requests.where((request) => request.path == '/auth/request-otp').length;

  testWidgets('a number and the right code sign the shopper in and close the screen',
      (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    expect(find.text('Your style, in one place'), findsOneWidget);
    expect(isEnabled(tester, _send), isFalse);
    await askForCode(tester);
    expect(find.text('We sent it to +91 99999 00000.'), findsOneWidget);

    await enter(tester, '1234');
    expect(partnerPage, findsOneWidget);
    expect(results, [true]);
    expect(demo.sense.session.isSignedIn, isTrue);
  });

  for (final pasted in [
    '+91 99999 00000',
    '09999900000',
    '99999-00000',
    '0091 9999900000',
    '+91 09999900000',
  ]) {
    testWidgets('accepts $pasted', (tester) async {
      final demo = DemoSense();
      await openSignIn(tester, demo.sense);
      await askForCode(tester, pasted);
      final request = demo.server.requests.singleWhere((sent) => sent.path == '/auth/request-otp');
      expect(request.body['mobileNumber'], '9999900000');
    });
  }

  testWidgets('accepts +91 typed one digit at a time, and a number that starts with 91',
      (tester) async {
    await openSignIn(tester, DemoSense().sense);
    String shown() => tester.widget<TextField>(find.byType(TextField)).controller!.text;
    var typed = '';
    for (final digit in '919999900000'.split('')) {
      await enter(tester, typed = shown() + digit);
    }
    expect(typed, '919999900000');
    expect(shown(), '9999900000');
    await enter(tester, '9199900000');
    expect(shown(), '9199900000');
    expect(isEnabled(tester, _send), isTrue);
  });

  testWidgets('says so when the number is submitted too short', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await enter(tester, '99999');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid 10-digit mobile number.'), findsOneWidget);
    expect(codesSent(demo), 0);
  });

  testWidgets('the fields offer the phone number and the texted code', (tester) async {
    await openSignIn(tester, DemoSense().sense);
    Iterable<String>? hints() => tester.widget<TextField>(find.byType(TextField)).autofillHints;
    expect(hints(), [AutofillHints.telephoneNumberNational]);
    await askForCode(tester);
    expect(hints(), [AutofillHints.oneTimeCode]);
  });

  testWidgets('a wrong code is explained and cleared, and another can be tried', (tester) async {
    final handle = tester.ensureSemantics();
    await openSignIn(tester, DemoSense().sense);
    await askForCode(tester);
    await enter(tester, '9999');
    expect(find.text(_wrongCode), findsOneWidget);
    expectAnnounced(_wrongCode);
    expect(find.text('9999'), findsNothing);
    await enter(tester, '1');
    expect(find.text(_wrongCode), findsNothing);
    await enter(tester, '1234');
    expect(results, [true]);
    handle.dispose();
  });

  testWidgets('an old request for a code says it has expired', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await askForCode(tester);
    demo.server.failNext('/auth/verify-otp', status: 401);
    await enter(tester, '1234');
    expect(find.text('That code has expired. Please ask for a new one.'), findsOneWidget);
  });

  testWidgets('a failure that is not about the code keeps it for another go', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await askForCode(tester);
    demo.server.failNext('/auth/verify-otp');
    await enter(tester, '1234');
    expect(find.text('1234'), findsOneWidget);
    await tester.tapText('Verify & continue');
    expect(results, [true]);
  });

  testWidgets('another code can be sent once the countdown ends', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await askForCode(tester);
    expect(isEnabled(tester, 'Resend in 60 seconds'), isFalse);
    await tester.pump(const Duration(seconds: 59));
    expect(find.text('Resend in 1 second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.tapText('Resend code');
    expect(codesSent(demo), 2);
    expect(find.text('Resend in 60 seconds'), findsOneWidget);
  });

  testWidgets('a refused resend waits as long as the server asks', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await askForCode(tester);
    await tester.pump(const Duration(seconds: 60));
    demo.server.failNext('/auth/request-otp', status: 429, headers: {'retry-after': '600'});
    await tester.tapText('Resend code');
    expect(find.text("That's a lot of tries. You can try again in 10 minutes."), findsOneWidget);
    expect(isEnabled(tester, 'Resend in 10 minutes'), isFalse);
  });

  testWidgets('going back to the number and forward again sends no second code', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await askForCode(tester);
    await tester.tapBack();
    expect(find.text('Mobile number'), findsOneWidget);
    await tester.tapText(_send);
    expect(find.text('Enter your code.'), findsOneWidget);
    expect(codesSent(demo), 1);

    await tester.tapText('Change number');
    await askForCode(tester, '9999900001');
    expect(find.text('We sent it to +91 99999 00001.'), findsOneWidget);
    expect(codesSent(demo), 2);
    await tester.tapBack();
    await tester.tapBack();
    expect(results, [false]);
  });

  testWidgets('offline, the number stays and can be sent again', (tester) async {
    var online = false;
    final scripted = ScriptedSense((request) {
      if (!online) throw http.ClientException('offline');
      return json({'token': 'otp-1'});
    });
    await openSignIn(tester, scripted.sense);
    await askForCode(tester);
    expect(find.text('Mobile number'), findsOneWidget);
    expect(find.text('9999900000'), findsOneWidget);
    online = true;
    await tester.tapText(_send);
    expect(find.text('Enter your code.'), findsOneWidget);
  });

  testWidgets('a double tap sends one code, and leaving while it is sent is safe', (tester) async {
    final answer = Completer<http.Response>();
    final scripted = ScriptedSense((_) => answer.future);
    await openSignIn(tester, scripted.sense);
    await enter(tester, '9999900000');
    await tester.tap(button(_send));
    await tester.tap(button(_send));
    await tester.pump();
    expect(scripted.sentTo('/auth/request-otp'), hasLength(1));
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    answer.complete(json({'token': 'otp-1'}));
    await tester.pumpAndSettle();
    expect(partnerPage, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('terms and privacy open through the partner app', (tester) async {
    final demo = DemoSense();
    await openSignIn(tester, demo.sense);
    await tester.tapText('Terms & Conditions');
    await tester.tapText('Privacy Policy');
    expect(demo.calls.links.map((link) => link.path), ['/terms', '/privacy']);
  });

  testWidgets('a partner without terms or privacy pages shows no links', (tester) async {
    final demo = DemoSense();
    demo.server.config['links'] = <String, dynamic>{};
    await openSignIn(tester, demo.sense);
    expect(find.text('By continuing, you agree to our'), findsNothing);
  });

  for (final (size, textScale) in layouts) {
    testWidgets('fits $size at ${textScale}x text', (tester) async {
      final handle = tester.ensureSemantics();
      tester.useSize(size);
      await openSignIn(tester, DemoSense().sense, source: 'score_badge', textScale: textScale);
      tester.view.viewInsets = FakeViewPadding(bottom: size.height * 0.4);
      await tester.pumpAndSettle();
      await tester.expectAccessible();
      await askForCode(tester);
      await enter(tester, '9999');
      await tester.expectAccessible();
      handle.dispose();
    });
  }
}
