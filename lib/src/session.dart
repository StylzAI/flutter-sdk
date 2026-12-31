import 'package:flutter/foundation.dart';

import 'api/api.dart';
import 'api/tokens.dart';
import 'config.dart';
import 'errors.dart';
import 'events/event_names.dart';
import 'events/events.dart';
import 'models.dart';
import 'photos.dart';

/// The signed-in shopper and their style profile. Widgets can listen to it.
///
/// It records the sign-in, sign-out and profile events itself. Screens record only [StylzEvent.loginOpen],
/// [StylzEvent.onboardingStart] and the face guide's events.
class StylzSession extends ChangeNotifier {
  StylzSession(
    this._api,
    this._tokens,
    this._events, {
    required StylzGender? Function() onlyGender,
    required VoidCallback onProfileSaved,
  })  : _onlyGender = onlyGender,
        _onProfileSaved = onProfileSaved {
    _tokens.addListener(_shopperChanged);
  }

  final StylzApi _api;
  final StylzTokens _tokens;
  final StylzEvents _events;
  final StylzGender? Function() _onlyGender;
  final VoidCallback _onProfileSaved;

  String? _otpToken;
  StylzPartnerSignIn? _partnerSignIn;
  StylzProfile? _profile;

  bool get isSignedIn => _tokens.isSignedIn;

  String? get shopperName => _profile?.name ?? _tokens.shopperName;

  /// Null until [loadProfile] has run for this shopper.
  StylzProfile? get profile => _profile;

  /// True once the style profile has everything a score needs. Remembered between launches.
  bool get isProfileComplete => isSignedIn && _tokens.profileComplete;

  /// Texts a code to a 10-digit Indian mobile number.
  Future<void> requestOtp(String mobileNumber) async {
    _otpToken = await _api.requestOtp(mobileNumber);
    _events.track(StylzEvent.loginOtpSent, page: StylzPage.signIn);
  }

  /// Signs in with the 4-digit code from the last [requestOtp].
  Future<void> verifyOtp(String otp) async {
    final otpToken = _otpToken;
    const expired =
        StylzException(StylzErrorKind.invalid, 'That code has expired. Please ask for a new one.');
    if (otpToken == null) throw expired;
    final signIn = await _api.verifyOtp(token: otpToken, otp: otp);
    final token = signIn.token;
    if (token == null) throw expired;
    _otpToken = null;
    await _signedIn(token, signIn);
  }

  /// True while the partner app's own login, or the exchange of its token, is under way.
  bool get isPartnerSigningIn => _partnerSignIn != null;

  /// Starts a sign-in through the partner app's own login. `ensureSignedIn` does this when it's needed.
  StylzPartnerSignIn startPartnerSignIn() => _partnerSignIn = StylzPartnerSignIn._(this);

  Future<void> _signedIn(String token, StylzSignIn signIn) async {
    await _tokens.signIn(token: token, refreshToken: signIn.refreshToken, name: signIn.name);
    _events.track(StylzEvent.loginSuccess, page: StylzPage.signIn);
  }

  /// Signs the shopper out, and stops a sign-in through the partner app's own login that is still under way.
  Future<void> signOut() async {
    _partnerSignIn = null;
    if (!isSignedIn) return;
    _events.track(StylzEvent.logout);
    await _tokens.signOut();
  }

  /// Deletes the shopper's account and signs them out.
  Future<void> deleteAccount() async {
    await _api.deleteAccount();
    await _tokens.signOut();
  }

  /// Fetches the profile and its next step. When the partner sells to one gender, that gender is saved here, so
  /// the next step is never [StylzProfileStep.gender].
  Future<StylzProfile> loadProfile() async {
    final shopper = _tokens.generation;
    var profile = await _api.profile();
    final onlyGender = _onlyGender();
    if (profile.nextStep == StylzProfileStep.gender && onlyGender != null) {
      await _api.saveGender(onlyGender);
      profile = await _api.profile();
    }
    if (shopper != _tokens.generation) throw StylzException.signInNeeded;
    _profile = profile;
    final complete = profile.nextStep == StylzProfileStep.complete;
    if (complete != _tokens.profileComplete) {
      _tokens.profileComplete = complete;
      await _tokens.save();
    }
    notifyListeners();
    return profile;
  }

  /// The body shapes to choose from. Save the gender first.
  Future<List<StylzBodyShape>> bodyShapes() => _api.bodyShapes();

  /// Each save returns the updated profile, whose next step is the screen to show next.
  Future<StylzProfile> saveGender(StylzGender gender) =>
      _save(() => _api.saveGender(gender), StylzEvent.onboardingGenderComplete);

  Future<StylzProfile> saveBodyShape(StylzGender gender, String bodyShapeId) => _save(
        () => _api.saveBodyShape(gender, bodyShapeId),
        StylzEvent.onboardingBodyShapeComplete,
      );

  Future<StylzProfile> saveFacePhoto(StylzPhoto photo) =>
      _save(() => _api.saveFacePhoto(photo), StylzEvent.onboardingFaceScanComplete);

  Future<StylzProfile> _save(Future<void> Function() save, StylzEvent event) async {
    final editing = isProfileComplete;
    await save();
    _onProfileSaved();
    if (!editing) _events.track(event, page: StylzPage.styleProfile);
    final profile = await loadProfile();
    if (!editing && isProfileComplete) {
      _events.track(StylzEvent.onboardingComplete, page: StylzPage.styleProfile);
    }
    return profile;
  }

  void _shopperChanged() {
    _profile = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _partnerSignIn = null;
    _tokens.removeListener(_shopperChanged);
    super.dispose();
  }
}

/// One sign-in through the partner app's own login. Signing out or disposing the SDK stops it.
class StylzPartnerSignIn {
  StylzPartnerSignIn._(this._session);

  final StylzSession _session;

  bool get isUnderWay => identical(_session._partnerSignIn, this);

  /// Exchanges the partner's token for a session. Does nothing if this stopped before the answer came.
  Future<void> finish(String partnerToken) async {
    final signIn = await _session._api.partnerSignIn(partnerToken);
    if (!isUnderWay) return;
    final token = signIn.token;
    if (token == null) {
      throw const StylzException(
          StylzErrorKind.server, "We couldn't sign you in. Please try again.");
    }
    await _session._signedIn(token, signIn);
  }

  void end() {
    if (isUnderWay) _session._partnerSignIn = null;
  }
}
