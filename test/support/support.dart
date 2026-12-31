import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:stylz_sense/src/json.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/stylz_sense.dart';

const kurta = StylzProduct(
  productUrl: 'https://example-store.test/products/rust-block-print-kurta?variant=1',
  imageUrl: 'https://example-store.test/images/rust-block-print-kurta.jpg',
  title: 'Rust Block Print Kurta',
);

Json sample(String name) => asJson(jsonDecode(File('test/samples/$name.json').readAsStringSync()));

http.Response json(Object body, [int status = 200, Map<String, String> headers = const {}]) =>
    http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: headers);

/// Remembers what the SDK asked the partner app to do.
class HostCalls {
  HostCalls({this.signIn});

  final Future<String?> Function(BuildContext context)? signIn;
  final List<String> opened = [];
  final List<Uri> links = [];
  final List<String> added = [];
  final List<Object> errors = [];
  bool addSucceeds = true;

  late final StylzHost host = StylzHost(
    openProduct: (context, product) => opened.add(product.productUrl),
    openLink: (context, link) => links.add(link),
    addToBag: (context, product) async {
      added.add(product.productUrl);
      return addSucceeds;
    },
    signIn: signIn,
    onError: (error, stackTrace) => errors.add(error),
  );
}

typedef Received = ({String path, Json body, http.Request request});

/// The SDK against a scripted server. [answer] gets every request but `/config`.
class ScriptedSense {
  ScriptedSense(
    FutureOr<http.Response> Function(Received request) answer, {
    FutureOr<http.Response> Function()? config,
    StylzStorage? storage,
    String? previewCode,
    StylzPhotoPicker? photoPicker,
    Future<String?> Function(BuildContext context)? signIn,
  })  : calls = HostCalls(signIn: signIn),
        storage = storage ?? StylzMemoryStorage() {
    sense = StylzSense(
      partnerKey: 'pk_example',
      appId: 'com.example.shop',
      environment: const StylzEnvironment.custom('https://sense.test/v1'),
      previewCode: previewCode,
      host: calls.host,
      storage: this.storage,
      photoPicker: photoPicker,
      httpClient: MockClient((request) async {
        final path = request.url.path.replaceFirst('/v1/pk_example', '');
        final isJson = request.headers['content-type']?.startsWith('application/json') ?? false;
        final received = (
          path: path,
          body: isJson ? asJson(jsonDecode(request.body)) : const <String, dynamic>{},
          request: request,
        );
        requests.add(received);
        if (path == '/config') return config?.call() ?? json(sample('config'));
        return answer(received);
      }),
    );
  }

  final HostCalls calls;
  final StylzStorage storage;
  final List<Received> requests = [];
  late final StylzSense sense;

  List<Json> sentTo(String path) => [
        for (final request in requests)
          if (request.path == path) request.body
      ];

  Future<void> startSignedIn({String token = 'token-1', String refreshToken = 'refresh-1'}) async {
    await storage.write('tracking_id', 'visitor-1');
    await storage.writeSecret(
      'session',
      jsonEncode({'token': token, 'refreshToken': refreshToken}),
    );
    await sense.start();
  }
}

/// The SDK in demo mode with immediate answers.
class DemoSense {
  DemoSense({
    StylzPhotoPicker? photoPicker,
    Future<String?> Function(BuildContext context)? signIn,
  }) : calls = HostCalls(signIn: signIn) {
    sense = StylzSense.demo(host: calls.host, server: server, photoPicker: photoPicker);
  }

  final HostCalls calls;
  final StylzDemoServer server = StylzDemoServer(delays: false);
  late final StylzSense sense;

  Future<void> signIn([String number = '9999900000']) async {
    await sense.start();
    await sense.session.requestOtp(number);
    await sense.session.verifyOtp(StylzDemoServer.otp);
  }

  Future<void> completeProfile() async {
    await sense.session.saveGender(StylzGender.female);
    final shapes = await sense.session.bodyShapes();
    await sense.session.saveBodyShape(StylzGender.female, shapes.first.id);
    final photo = await sense.photos.pick(StylzPhotoSource.camera, StylzPhotoUse.faceScan);
    await sense.session.saveFacePhoto(photo!);
  }

  /// A signed-in shopper with a complete style profile, and nothing recorded yet.
  static Future<DemoSense> ready({StylzPhotoPicker? photoPicker}) async {
    final demo = DemoSense(photoPicker: photoPicker);
    await demo.signIn();
    await demo.completeProfile();
    demo.server.requests.clear();
    return demo;
  }

  List<StylzDemoRequest> sentTo(String path) =>
      [...server.requests.where((request) => request.path == path)];

  Json eventData(StylzEvent event) => asJson(sentTo('/r')
      .lastWhere((request) => request.body['eventName'] == event.wireName)
      .body['additionalData']);
}

extension PumpSense on WidgetTester {
  /// Leaves the page on top, as the phone's back button does.
  Future<void> goBack() async {
    state<NavigatorState>(find.byType(Navigator).first).pop();
    await pumpAndSettle();
  }

  Future<void> tapText(String text) async {
    final found = find.textContaining(text);
    await ensureVisible(found);
    await pumpAndSettle();
    await tap(found);
    await pumpAndSettle();
  }

  void useScreen(Size size) {
    view.physicalSize = size;
    view.devicePixelRatio = 1;
    addTearDown(view.reset);
  }

  /// Shows [child] in a partner's app that uses the SDK.
  Future<void> pumpHost(StylzSense sense, Widget child, {double textScale = 1}) async {
    await pumpWidget(
      StylzSenseScope(
        sense: sense,
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'HostFont', scaffoldBackgroundColor: Colors.pink),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(body: child),
        ),
      ),
    );
    await pumpAndSettle();
  }
}

Matcher failsWith(StylzErrorKind kind, [String? message]) => throwsA(
      isA<StylzException>()
          .having((error) => error.kind, 'kind', kind)
          .having((error) => error.message, 'message', message ?? anything),
    );
