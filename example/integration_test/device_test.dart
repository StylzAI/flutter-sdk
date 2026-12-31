import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:stylz_sense/stylz_sense.dart';
import 'package:stylz_sense_example/app.dart';

/// Serves the demo's answers over HTTP on this device, and returns its address.
Future<String> startServer() async {
  final demo = StylzDemoServer(delays: false);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  server.listen((request) async {
    final body = await request.expand((chunk) => chunk).toList();
    final answer = await http.Response.fromStream(await demo.send(
      http.Request(request.method, request.requestedUri)
        ..headers['content-type'] = 'application/json'
        ..bodyBytes = body,
    ));
    request.response
      ..statusCode = answer.statusCode
      ..headers.contentType = ContentType.json
      ..add(answer.bodyBytes);
    await request.response.close();
  });
  return 'http://localhost:${server.port}/v1';
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the store opens with its pictures', (tester) async {
    await tester.pumpWidget(const ExampleApp());
    await tester.pumpAndSettle(const Duration(seconds: 1));
    expect(find.text('New this week'), findsOneWidget);
    expect(find.byType(StylzImage), findsWidgets);
  });

  testWidgets('the phone keeps the shopper signed in until they sign out', (tester) async {
    final address = await startServer();
    Future<StylzSense> start() async {
      final sense = StylzSense(
        partnerKey: 'pk_example',
        appId: 'com.example.stylzsense',
        environment: StylzEnvironment.custom(address),
        host: StylzHost(openProduct: (_, __) {}, openLink: (_, __) {}),
      );
      await sense.start();
      expect(sense.isOn, isTrue);
      return sense;
    }

    final first = await start();
    await first.session.signOut();
    await first.session.requestOtp('9999900000');
    await first.session.verifyOtp(StylzDemoServer.otp);

    final second = await start();
    expect(second.session.isSignedIn, isTrue);
    await second.session.signOut();

    final third = await start();
    expect(third.session.isSignedIn, isFalse);
  });
}
