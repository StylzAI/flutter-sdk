import 'package:flutter_test/flutter_test.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/screens.dart';
import 'support/support.dart';

const _logOut = 'Log out of my style profile';
const _delete = 'Delete my style profile';
const _saved = 'Saved. Your picks now follow your new profile.';

void main() {
  Future<DemoSense> withProfile({bool complete = true}) async {
    final demo = DemoSense();
    await demo.signIn();
    if (complete) await demo.completeProfile();
    return demo;
  }

  Future<void> openProfile(WidgetTester tester, StylzSense sense, {double textScale = 1}) =>
      tester.openFrom(sense, (context) => sense.openProfile(context), textScale: textScale);

  testWidgets("shows what's been added", (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    expect(find.text('Personalisation ready'), findsOneWidget);
    expect(find.text('Feminine'), findsOneWidget);
    expect(find.text('Hourglass'), findsOneWidget);
    expect(find.text('Added · Review or redo'), findsOneWidget);
    expect(find.textContaining('Stylz'), findsNothing);
    expect(find.textContaining('Sense'), findsNothing);
  });

  testWidgets('a new shopper sees what is missing and can add it', (tester) async {
    final demo = await withProfile(complete: false);
    await openProfile(tester, demo.sense);
    expect(find.text('Not added'), findsNWidgets(3));
    await tester.tapText('Face scan');
    await tester.tapText('Masculine');
    await tester.tapText('Trapezoid');
    await tester.tapText('Continue');
    await tester.tapText('Take a selfie');
    await tester.tapText('Save face scan & continue');
    expect(find.text('Personalisation ready'), findsOneWidget);
    expect(find.text('Trapezoid'), findsOneWidget);
  });

  testWidgets('body shape can be changed on its own', (tester) async {
    final handle = tester.ensureSemantics();
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText('Body shape');
    expect(find.text('Your style direction'), findsNothing);
    await tester.tapText('Rectangle');
    await tester.tapText('Save body shape');
    expect(find.text('Rectangle'), findsOneWidget);
    expectAnnounced(_saved);
    handle.dispose();
  });

  testWidgets('gender is changed together with a shape that suits it', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText('Style direction');
    await tester.tapText('Masculine');
    expect(isEnabled(tester, 'Save body shape'), isFalse);
    await tester.tapText('Trapezoid');
    await tester.tapText('Save body shape');
    expect(find.text('Masculine'), findsOneWidget);
    expect(find.text('Trapezoid'), findsOneWidget);
  });

  testWidgets('leaving after changing gender alone puts it back', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText('Style direction');
    await tester.tapText('Masculine');
    await tester.tapBack();
    expect(find.text('Feminine'), findsOneWidget);
    expect(find.text(_saved), findsNothing);
    expect((await demo.sense.session.loadProfile()).gender, StylzGender.female);
  });

  testWidgets('the face photo can be redone', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText('Face scan');
    await tester.tapText('Choose a photo');
    await tester.tapText('Save face scan');
    expect(find.text(_saved), findsOneWidget);
  });

  testWidgets('links to earlier try-ons, Just for you and support', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText('My previous try-ons');
    expect(find.text('No try-ons yet'), findsOneWidget);
    await tester.tapBack();
    await tester.tapText('Just for you');
    await tester.tapBack();
    await tester.tapText('Need help?');
    expect(demo.calls.links.single.path, '/contact');
  });

  testWidgets("uses the partner app's own support page when it has one", (tester) async {
    var opened = 0;
    final sense = StylzSense.demo(
      host: StylzHost(
        openProduct: (_, __) {},
        openLink: (_, __) => fail('support has its own page'),
        openSupport: (_) => opened++,
      ),
      server: StylzDemoServer(delays: false),
    );
    await sense.start();
    await sense.session.requestOtp('9999900000');
    await sense.session.verifyOtp(StylzDemoServer.otp);
    await openProfile(tester, sense);
    await tester.tapText('Need help?');
    expect(opened, 1);
  });

  testWidgets('leaves out what the partner has turned off', (tester) async {
    final demo = DemoSense();
    demo.server.config['links'] = <String, dynamic>{};
    demo.server.config['features'] = <String, dynamic>{};
    demo.server.config['shopperGender'] = 'FEMALE';
    await demo.signIn();
    await demo.completeProfile();
    await openProfile(tester, demo.sense);
    for (final row in ['My previous try-ons', 'Just for you', 'Need help?', 'Style direction']) {
      expect(find.text(row), findsNothing);
    }
    expect(find.text('Body shape'), findsOneWidget);
  });

  testWidgets('a profile that fails to load can be tried again', (tester) async {
    final demo = await withProfile();
    demo.server.failNext('/onboarding/status');
    await openProfile(tester, demo.sense);
    expect(find.text(_logOut), findsNothing);
    await tester.tapText('Try again');
    expect(find.text('Personalisation ready'), findsOneWidget);
  });

  testWidgets('the shape is only called added when its name cannot be loaded', (tester) async {
    final demo = await withProfile();
    demo.server.failNext('/onboarding/master-data');
    await openProfile(tester, demo.sense);
    expect(find.text('Added'), findsOneWidget);
  });

  testWidgets('logging out closes the page', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText(_logOut);
    expect(partnerPage, findsOneWidget);
    expect(demo.sense.session.isSignedIn, isFalse);
  });

  testWidgets('deleting asks first, says what it affects, and can be called off', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText(_delete);
    expect(find.textContaining('any other store where you use it'), findsOneWidget);
    expect(find.textContaining('Your Demo Store account stays as it is.'), findsOneWidget);
    await tester.tapText('Keep my style profile');
    expect(demo.sense.session.isSignedIn, isTrue);
    expect(find.text(_logOut), findsOneWidget);
  });

  testWidgets('deleting signs out and closes the page, after a failure too', (tester) async {
    final demo = await withProfile();
    await openProfile(tester, demo.sense);
    await tester.tapText(_delete);
    demo.server.failNext('/auth/delete-account', error: 'Something broke.');
    await tester.tapText('Delete permanently');
    expect(find.text('Something broke.'), findsOneWidget);
    expect(demo.sense.session.isSignedIn, isTrue);
    await tester.tapText('Delete permanently');
    expect(partnerPage, findsOneWidget);
    expect(demo.sense.session.isSignedIn, isFalse);
  });

  for (final (size, textScale) in layouts) {
    testWidgets('fits $size at ${textScale}x text', (tester) async {
      final handle = tester.ensureSemantics();
      tester.useSize(size);
      final demo = await withProfile();
      await openProfile(tester, demo.sense, textScale: textScale);
      await tester.expectAccessible();
      await tester.tapText(_delete);
      await tester.expectAccessible();
      handle.dispose();
    });
  }
}
