import 'package:flutter/widgets.dart';

import 'config.dart';
import 'errors.dart';
import 'events/event_names.dart';
import 'models.dart';
import 'navigation.dart';
import 'scope.dart';
import 'screens/just_for_you_screen.dart';
import 'screens/my_try_ons_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'screens/sign_in_screen.dart';
import 'screens/style_profile_screen.dart';
import 'screens/try_on_screen.dart';
import 'stylz_sense.dart';

/// Returns true once the shopper is signed in, asking them to sign in first when they aren't. The partner app's own
/// login is used when it offers one, and the phone screen otherwise. While that login is under way it returns false.
///
/// [source] says what they were doing, such as `score_badge`, and is recorded for the dashboard.
Future<bool> ensureSignedIn(
  BuildContext context, {
  required String source,
  String? productUrl,
}) async {
  final sense = StylzSenseScope.read(context);
  if (sense == null || !sense.isOn) return false;
  if (sense.session.isSignedIn) return true;
  if (sense.session.isPartnerSigningIn) return false;
  sense.events.track(
    StylzEvent.loginOpen,
    page: StylzPage.signIn,
    productUrl: productUrl,
    data: {'source': source},
  );
  final signIn = sense.host.signIn;
  if (signIn != null) {
    if (!await _signInWithPartner(context, sense, signIn)) return sense.session.isSignedIn;
    if (!context.mounted) return false;
  }
  await openStylzPage<void>(
    context,
    page: StylzPage.signIn,
    builder: (context) => StylzSignInScreen(source: source),
  );
  return sense.session.isSignedIn;
}

/// Returns true when it failed and the phone screen is needed instead.
Future<bool> _signInWithPartner(
  BuildContext context,
  StylzSense sense,
  Future<String?> Function(BuildContext context) signIn,
) async {
  final attempt = sense.session.startPartnerSignIn();
  try {
    final token = await signIn(context);
    if (token == null || !attempt.isUnderWay || !context.mounted) return false;
    if (token.isEmpty) throw StateError('StylzHost.signIn returned an empty token');
    await showStylzProgress(
      context,
      message: 'Signing you in…',
      work: attempt.finish(token),
    );
    return false;
  } catch (error, stackTrace) {
    sense.report(error, stackTrace);
    return attempt.isUnderWay && !sense.session.isSignedIn;
  } finally {
    attempt.end();
  }
}

/// Returns true once the shopper is signed in and their style profile is complete, which a score and Just for
/// you need.
///
/// If the profile can't be loaded it returns true: it may well be complete, and the shopper's own request will say
/// if it isn't.
Future<bool> ensureStyleProfile(
  BuildContext context, {
  required String source,
  String? productUrl,
}) async {
  if (!await ensureSignedIn(context, source: source, productUrl: productUrl)) return false;
  if (!context.mounted) return false;
  final session = StylzSenseScope.read(context)!.session;
  if (session.isProfileComplete) return true;
  try {
    await session.loadProfile();
  } on StylzException catch (error) {
    return error.kind != StylzErrorKind.signInNeeded;
  }
  if (session.isProfileComplete) return true;
  if (!context.mounted) return false;
  await openStylzPage<void>(
    context,
    page: StylzPage.styleProfile,
    builder: (context) => const StylzStyleProfileScreen(),
  );
  return session.isProfileComplete;
}

/// Lets the shopper see [product] on their own photo, signing in first when needed.
Future<void> openTryOn(
  BuildContext context,
  StylzProduct product, {
  StylzPage page = StylzPage.product,
}) async {
  final sense = StylzSenseScope.read(context);
  if (sense == null || !sense.isOn) return;
  sense.events.track(StylzEvent.tryOnClick, page: page, productUrl: product.productUrl);
  if (!await ensureSignedIn(context, source: 'try_on', productUrl: product.productUrl)) return;
  if (!context.mounted) return;
  await openStylzPage<void>(
    context,
    page: StylzPage.tryOn,
    builder: (context) => StylzTryOnScreen(product: product),
  );
}

/// The SDK's own pages, for the partner app's menus. Each does nothing while the SDK or its feature is off.
extension StylzPages on StylzSense {
  /// Opens the shopper's profile, signing in first when needed.
  Future<void> openProfile(BuildContext context) async {
    if (!await ensureSignedIn(context, source: 'profile')) return;
    if (!context.mounted) return;
    await openStylzPage<void>(
      context,
      page: StylzPage.profile,
      builder: (context) => const StylzProfileScreen(),
    );
  }

  /// Opens the shopper's earlier try-ons, signing in first when needed.
  Future<void> openMyTryOns(BuildContext context) async {
    if (!has(StylzFeature.tryOn)) return;
    if (!await ensureSignedIn(context, source: 'my_try_ons')) return;
    if (!context.mounted) return;
    await openStylzPage<void>(
      context,
      page: StylzPage.myTryOns,
      builder: (context) => const StylzMyTryOnsScreen(),
    );
  }

  /// Opens Just for you. The page itself invites a signed-out shopper to sign in.
  Future<void> openJustForYou(BuildContext context) async {
    if (!has(StylzFeature.justForYou)) return;
    await openStylzPage<void>(
      context,
      page: StylzPage.justForYou,
      builder: (context) => const StylzJustForYouScreen(),
    );
  }

  /// Opens search by words or photo.
  Future<void> openSearch(BuildContext context) async {
    if (!has(StylzFeature.search)) return;
    await openStylzPage<void>(
      context,
      page: StylzPage.search,
      builder: (context) => const StylzSearchScreen(),
    );
  }
}
