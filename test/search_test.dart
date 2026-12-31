import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/src/material.dart';
import 'package:stylz_sense/src/screens/search_results_screen.dart';
import 'package:stylz_sense/src/screens/search_screen.dart';
import 'package:stylz_sense/src/screens/sign_in_screen.dart';
import 'package:stylz_sense/src/widgets/product_card.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

class _Picker implements StylzPhotoPicker {
  _Picker(this.answer);

  final FutureOr<StylzPhoto?> Function() answer;
  final List<StylzPhotoSource> asked = [];

  @override
  Future<StylzPhoto?> pick(StylzPhotoSource source, StylzPhotoUse use) async {
    asked.add(source);
    return answer();
  }
}

Future<void> _open(WidgetTester tester, StylzSense sense, {double textScale = 1}) async {
  await tester.pumpHost(sense, const StylzSearchButton(), textScale: textScale);
  await tester.tap(find.byType(StylzSearchButton));
  await tester.pumpAndSettle();
}

Future<void> _describe(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
  await tester.tapText('Find my picks');
}

Future<void> _addPhoto(WidgetTester tester, [String from = 'Choose from your photos']) async {
  await tester.tapText('Add a photo');
  await tester.tap(find.text(from));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the button uses the label from the settings', (tester) async {
    final demo = DemoSense();
    demo.server.config['entryPoint'] = {'label': 'Find a look'};
    await tester.pumpHost(demo.sense, const StylzSearchButton());
    await tester.tap(find.text('Find a look'));
    await tester.pumpAndSettle();
    expect(find.byType(StylzSearchScreen), findsOneWidget);
    expect(demo.server.events, ['search_open']);
  });

  group('describing', () {
    testWidgets('needs no sign-in, and takes words and an occasion', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await tester.tapText('Wedding guest');
      await _describe(tester, 'a red saree');

      final asked = demo.sentTo('/auth/style-search').single.body;
      expect(asked['mode'], 'describe');
      expect(asked['searchText'], 'a red saree, for wedding guest');
      expect(asked, isNot(contains('token')));
      expect(find.text("Here's a place to start."), findsOneWidget);
      expect(find.text('a red saree\nOccasion: Wedding guest'), findsOneWidget);
      expect(find.byType(StylzProductCard), findsWidgets);
      expect(demo.server.events, [
        'search_open',
        'search_describe_the_look_submit',
        'search_describe_the_look_success',
        'stylz_search_view',
      ]);
      expect(
        demo.eventData(StylzEvent.describeSubmit),
        containsPair('prompt', 'a red saree, for wedding guest'),
      );
    });

    testWidgets('works from an occasion alone, and from the keyboard', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await tester.tapText('Festive');
      await tester.tap(find.byType(TextField));
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(demo.sentTo('/auth/style-search').single.body['searchText'], 'Festive outfits');
    });

    testWidgets('asks for something to go on', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await tester.tapText('Find my picks');
      expect(find.text('Tell us what you have in mind, or pick an occasion.'), findsOneWidget);
      expect(demo.sentTo('/auth/style-search'), isEmpty);
    });

    testWidgets('results can be filtered by category', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await _describe(tester, 'wedding festive');
      await tester.tapText('Kurtas (');
      expect(find.text('Brass Drop Earrings'), findsNothing);
      expect(find.textContaining('Kurta'), findsWidgets);
    });

    testWidgets('results can be refined, and the new words are kept', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await _describe(tester, 'saree');
      await tester.tap(find.byTooltip('Refine these results'));
      await tester.pumpAndSettle();
      expect(find.text('Tell us what you would like to change.'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'make it red');
      await tester.tap(find.byTooltip('Refine these results'));
      await tester.pumpAndSettle();
      expect(
        demo.sentTo('/auth/style-search').last.body['searchText'],
        'saree. Make it red',
      );
      expect(find.text('saree. Make it red'), findsOneWidget);
      expect(find.text('make it red'), findsNothing);

      await tester.goBack();
      expect(find.text('saree. Make it red'), findsOneWidget);
    });

    testWidgets('a refinement that fails leaves the results in place', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await _describe(tester, 'saree');
      demo.server.failNext('/auth/style-search', error: 'Our fault.');
      await tester.enterText(find.byType(TextField), 'make it red');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      expect(find.text('Our fault.'), findsOneWidget);
      expect(find.text('make it red'), findsOneWidget);
      expect(find.byType(StylzProductCard), findsWidgets);
      expect(demo.server.events.last, 'search_describe_the_look_failure');
    });

    testWidgets('a new request starts from nothing', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await tester.tapText('Festive');
      await _describe(tester, 'saree');
      await tester.tapText('New request');
      expect(find.byType(StylzSearchResultsScreen), findsNothing);
      expect(find.text('saree'), findsNothing);
      expect(demo.server.events.last, 'search_open');
      await tester.tapText('Find my picks');
      expect(find.textContaining('or pick an occasion'), findsOneWidget);
    });

    testWidgets('nothing found leads back to the request', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await _describe(tester, 'zzzz');
      expect(find.text('No matching pieces yet.'), findsOneWidget);
      await tester.tapText('Edit my request');
      expect(find.text('zzzz'), findsOneWidget);
    });

    testWidgets('a failure can be tried again', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      demo.server.failNext('/auth/style-search', error: 'Our fault.');
      await _describe(tester, 'saree');
      expect(find.text('Our fault.'), findsOneWidget);
      expect(demo.server.events.last, 'search_describe_the_look_failure');
      expect(demo.eventData(StylzEvent.describeFailure), containsPair('status', 502));
      await tester.tapText('Try again');
      expect(find.byType(StylzProductCard), findsWidgets);
    });

    testWidgets('leaving while it searches is safe', (tester) async {
      final scripted = ScriptedSense((request) async {
        if (request.path == '/auth/style-search') {
          await Future<void>.delayed(const Duration(seconds: 3));
        }
        return json(sample('search-describe'));
      });
      await _open(tester, scripted.sense);
      await tester.enterText(find.byType(TextField), 'something for a haldi');
      await tester.tap(find.text('Find my picks'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('“something for a haldi”'), findsOneWidget);
      await tester.goBack();
      await tester.pump(const Duration(seconds: 3));
      expect(
        scripted.sentTo('/r').map((event) => event['eventName']),
        ['search_open', 'search_describe_the_look_submit'],
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('picks become personal once the style profile is complete', (tester) async {
      tester.useScreen(const Size(390, 2400));
      final demo = DemoSense();
      await demo.signIn();
      await demo.completeProfile();
      await demo.sense.session.signOut();
      await _open(tester, demo.sense);
      await _describe(tester, 'saree');
      expect(find.text('Customised to your request'.toUpperCase()), findsOneWidget);
      await tester.tapText('Make these picks personal');
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      expect(demo.eventData(StylzEvent.loginOpen), containsPair('source', 'search'));
      await demo.signIn();
      await tester.goBack();

      final searches = demo.sentTo('/auth/style-search');
      expect(searches.map((search) => search.body['searchText']), ['saree', 'saree']);
      expect(searches.last.body, contains('token'));
      expect(find.text('Personalised to you'.toUpperCase()), findsOneWidget);
      expect(find.text('Make these picks personal'), findsNothing);
      expect(find.textContaining('%'), findsWidgets);
      expect(
        demo.server.events.where((event) => event == 'search_describe_the_look_submit'),
        hasLength(1),
      );
    });
  });

  group('with a photo', () {
    testWidgets('finds similar looks', (tester) async {
      final demo = await DemoSense.ready();
      await _open(tester, demo.sense);
      await _addPhoto(tester);
      expect(find.text('Photo attached'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      await tester.tapText('Find my picks');
      final asked = demo.sentTo('/auth/style-search').single;
      expect(asked.body['mode'], 'similar');
      expect(asked.photo, isNotEmpty);
      expect(find.byType(StylzProductCard), findsWidgets);
      expect(find.byType(TextField), findsNothing, reason: 'only words can be refined');
      expect(demo.server.events, [
        'search_open',
        'search_shop_the_look_enter',
        'search_shop_the_look_submit',
        'search_shop_the_look_success',
        'stylz_search_view',
      ]);
    });

    testWidgets('builds a look around the garment the shopper chooses', (tester) async {
      tester.useScreen(const Size(390, 2000));
      final demo = await DemoSense.ready();
      await _open(tester, demo.sense);
      await _addPhoto(tester, 'Take a photo');
      await tester.tapText('Style this piece');
      await tester.tapText('Put my look together');
      expect(find.text('Which item should we style?'), findsOneWidget);
      await tester.tapText('Put my look together');
      expect(demo.sentTo('/auth/style-search'), hasLength(1), reason: 'nothing is chosen yet');

      await tester.tapText('Trousers');
      await tester.tapText('Put my look together');
      final asked = demo.sentTo('/auth/style-search').last.body;
      expect((jsonDecode('${asked['selectedItem']}') as Map)['subCategory'], 'trousers');
      expect(asked['queryImageUrl'], startsWith('stylz-demo://'));
      expect(find.text("Let's put it together."), findsOneWidget);
      expect(find.text('Styling around: Trousers'), findsOneWidget);
      expect(find.text('Warm and easy'), findsOneWidget);
      expect(find.text('Dressed up'), findsOneWidget);
      expect(demo.server.events, [
        'search_open',
        'search_shop_the_look_enter',
        'search_complete_the_look_enter',
        'search_complete_the_look_submit',
        'search_complete_the_look_success',
        'stylz_search_view',
      ]);
      expect(
        demo.eventData(StylzEvent.photoCompleteLookSuccess),
        containsPair('selectedItem', 'Trousers'),
      );
    });

    group('styling a piece', () {
      Future<ScriptedSense> style(
        WidgetTester tester,
        List<String> garments, {
        List<int> selectionStatuses = const [200],
      }) async {
        final statuses = [...selectionStatuses];
        final scripted = ScriptedSense(
          (request) {
            if (request.path == '/onboarding/status') return json({'step': 'complete'});
            if (request.path != '/auth/style-search') return json({'ok': true});
            return latin1.decode(request.request.bodyBytes).contains('selectedItem')
                ? json({'kind': 'results', 'data': sample('complete-look')}, statuses.removeAt(0))
                : json({
                    'kind': 'detected',
                    'items': [
                      for (final garment in garments)
                        {
                          'label': garment,
                          'segment': {'itemName': garment},
                        },
                    ],
                  });
          },
          photoPicker: StylzDemoPhotoPicker(),
        );
        await scripted.startSignedIn();
        await _open(tester, scripted.sense);
        await _addPhoto(tester);
        await tester.tapText('Style this piece');
        await tester.tapText('Put my look together');
        return scripted;
      }

      int searches(ScriptedSense scripted) => scripted.sentTo('/auth/style-search').length;

      testWidgets('goes straight on when the photo shows one', (tester) async {
        final scripted = await style(tester, ['Kurta']);
        expect(searches(scripted), 2);
        expect(find.text('Styling around: Kurta'), findsOneWidget);
      });

      testWidgets('says when the photo shows none', (tester) async {
        final scripted = await style(tester, []);
        expect(searches(scripted), 1);
        expect(find.text('No matching pieces yet.'), findsOneWidget);
      });

      testWidgets('a failure after choosing does not ask for the garment again', (tester) async {
        final scripted = await style(tester, ['Kurta', 'Jutti'], selectionStatuses: [502, 200]);
        await tester.tapText('Jutti');
        await tester.tapText('Put my look together');
        expect(
          scripted.sentTo('/r').last['eventName'],
          'search_complete_the_look_failure',
        );
        await tester.tapText('Try again');
        expect(searches(scripted), 3);
        expect(find.text('Styling around: Jutti'), findsOneWidget);
      });
    });

    testWidgets('needs sign-in, and keeps the photo when the shopper backs out', (tester) async {
      final demo = DemoSense();
      await _open(tester, demo.sense);
      await _addPhoto(tester);
      await tester.tapText('Find my picks');
      expect(find.byType(StylzSignInScreen), findsOneWidget);
      await tester.goBack();
      expect(find.text('Photo attached'), findsOneWidget);
      expect(demo.sentTo('/auth/style-search'), isEmpty);
      expect(demo.server.events, isNot(contains('search_shop_the_look_submit')));

      await tester.tap(find.byTooltip('Remove photo'));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('a photo the server refuses says why', (tester) async {
      final demo = await DemoSense.ready();
      await _open(tester, demo.sense);
      await _addPhoto(tester);
      demo.server.failNext('/auth/style-search', status: 422, error: 'We need a clearer photo.');
      await tester.tapText('Find my picks');
      expect(find.text('We need a clearer photo.'), findsOneWidget);
      await tester.goBack();
      expect(find.text('Photo attached'), findsOneWidget);
    });

    testWidgets('an expired sign-in offers to sign in, then searches', (tester) async {
      final demo = await DemoSense.ready();
      await _open(tester, demo.sense);
      await _addPhoto(tester);
      demo.server.expireTokens(refreshToo: true);
      await tester.tapText('Find my picks');
      await tester.tapText('Sign in');
      await demo.signIn();
      await tester.goBack();
      expect(find.byType(StylzProductCard), findsWidgets);
      expect(demo.server.events, isNot(contains('search_shop_the_look_failure')));
    });

    testWidgets('says when the camera is not allowed, and survives a broken picker',
        (tester) async {
      final denied = _Picker(
        () => throw const StylzException(StylzErrorKind.photoAccessDenied, 'Allow the camera.'),
      );
      await _open(tester, DemoSense(photoPicker: denied).sense);
      await _addPhoto(tester, 'Take a photo');
      expect(denied.asked, [StylzPhotoSource.camera]);
      expect(find.text('Allow the camera.'), findsOneWidget);

      final broken = DemoSense(photoPicker: _Picker(() => throw StateError('bug')));
      await tester.pumpWidget(const SizedBox());
      await _open(tester, broken.sense);
      await _addPhoto(tester);
      expect(find.text("We couldn't open that photo. Please try another."), findsOneWidget);
      expect(broken.calls.errors.single, isStateError);
    });

    testWidgets('backing out of choosing one changes nothing', (tester) async {
      final demo = DemoSense(photoPicker: _Picker(() => null));
      await _open(tester, demo.sense);
      await tester.tapText('Add a photo');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      await _addPhoto(tester);
      expect(find.byType(TextField), findsOneWidget);
      expect(demo.server.events, ['search_open']);
    });

    testWidgets('each way to use one follows its own setting', (tester) async {
      Future<DemoSense> openWith({required bool similar, required bool complete}) async {
        await tester.pumpWidget(const SizedBox());
        final demo = DemoSense();
        demo.server.config['features'] = {
          'search': true,
          'photoSearchSimilar': similar,
          'photoSearchComplete': complete,
        };
        await _open(tester, demo.sense);
        return demo;
      }

      await openWith(similar: false, complete: false);
      expect(find.text('Add a photo'), findsNothing);
      expect(find.text('Type it. Say it.'), findsOneWidget);

      await openWith(similar: true, complete: false);
      await _addPhoto(tester);
      expect(find.text('Search for similar looks'), findsOneWidget);
      expect(find.text('Style this piece'), findsNothing);

      final demo = await openWith(similar: false, complete: true);
      await _addPhoto(tester);
      expect(find.text('Put my look together'), findsOneWidget);
      expect(find.text('Similar looks'), findsNothing);
      expect(demo.server.events, ['search_open', 'search_complete_the_look_enter']);
    });
  });

  testWidgets('sign-in and the style profile are one tap away', (tester) async {
    final demo = DemoSense();
    await _open(tester, demo.sense);
    await tester.tap(find.byTooltip('Sign in'));
    await tester.pumpAndSettle();
    expect(demo.eventData(StylzEvent.loginOpen), containsPair('source', 'account'));
    await demo.signIn();
    await demo.completeProfile();
    await tester.goBack();
    expect(find.text('Already have a style profile?'), findsNothing);
    expect(find.text('Your saved profile will personalise these picks.'), findsOneWidget);
    await tester.tap(find.byTooltip('My style profile'));
    await tester.pumpAndSettle();
    expect(find.byType(StylzSearchScreen), findsNothing);
  });

  testWidgets('every step fits, with the keyboard open, and is labelled', (tester) async {
    final handle = tester.ensureSemantics();
    Future<void> check() async {
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }

    for (final (size, scale, keyboard) in const [
      (Size(320, 568), 2.0, 250.0),
      (Size(568, 320), 2.0, 180.0),
      (Size(1024, 1366), 1.0, 400.0),
    ]) {
      tester.useScreen(size);
      final demo = await DemoSense.ready();
      await tester.pumpWidget(const SizedBox());
      await _open(tester, demo.sense, textScale: scale);
      await check();
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      await check();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await _describe(tester, 'wedding festive');
      await check();
      await tester.goBack();
      await _addPhoto(tester);
      await check();
      await tester.tapText('Style this piece');
      await tester.tapText('Put my look together');
      await check();
      await tester.tapText('Trousers');
      await tester.tapText('Put my look together');
      await check();
    }
    handle.dispose();
  });
}
