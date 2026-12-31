/// What the partner's dashboard counts. The names are shared with the web script.
enum StylzEvent {
  pageView('page_view'),
  justForYouView('just_for_you_view'),
  justForYouResults('just_for_you_results'),
  searchResultsView('stylz_search_view'),
  myTryOnsView('my_try_ons_view'),
  scoreBadgeClick('score_badge_click'),
  scoreSuccess('score_success'),
  scoreFailure('score_failure'),
  completeLookClick('complete_look_click'),
  completeLookSuccess('complete_look_success'),
  completeLookFailure('complete_look_failure'),
  tryOnClick('try_on_click'),
  tryOnSuccess('try_on_success'),
  tryOnFailure('try_on_failure'),
  tryOnShare('try_on_share'),
  similarClick('similar_click'),
  similarSuccess('similar_success', 'similar'),
  similarFailure('similar_failure'),
  searchOpen('search_open'),
  describeEnter('search_describe_the_look_enter', 'describe_the_look'),
  describeSubmit('search_describe_the_look_submit', 'describe_the_look'),
  describeSuccess('search_describe_the_look_success', 'describe_the_look'),
  describeFailure('search_describe_the_look_failure', 'describe_the_look'),
  shopTheLookEnter('search_shop_the_look_enter', 'shop_the_look'),
  shopTheLookSubmit('search_shop_the_look_submit', 'shop_the_look'),
  shopTheLookSuccess('search_shop_the_look_success', 'shop_the_look'),
  shopTheLookFailure('search_shop_the_look_failure', 'shop_the_look'),
  photoCompleteLookEnter('search_complete_the_look_enter', 'complete_the_look'),
  photoCompleteLookSubmit('search_complete_the_look_submit', 'complete_the_look'),
  photoCompleteLookSuccess('search_complete_the_look_success', 'complete_the_look'),
  photoCompleteLookFailure('search_complete_the_look_failure', 'complete_the_look'),
  recommendationClick('recommendation_click'),
  loginOpen('login_open'),
  loginOtpSent('login_otp_sent'),
  loginSuccess('login_success'),
  loginIntroContinue('login_intro_continue'),
  logout('logout'),
  onboardingStart('onboarding_start'),
  onboardingGenderComplete('onboarding_user_info_complete'),
  onboardingBodyShapeComplete('onboarding_body_shape_complete'),
  onboardingFaceScanComplete('onboarding_face_scan_complete'),
  onboardingFaceGuideCapture('onboarding_face_guide_capture'),
  onboardingFaceGuideFallback('onboarding_face_guide_fallback'),
  onboardingComplete('onboarding_complete'),
  introBannerHide('intro_banner_hide'),
  cartAdd('cart_add');

  const StylzEvent(this.wireName, [this.feature]);

  final String wireName;

  /// Sent with the event as `additionalData.feature`.
  final String? feature;
}

/// Where in the app something happened, sent as the event's page path.
enum StylzPage {
  home('/app/home', 'other'),
  product('/app/product', 'product'),
  collection('/app/collection', 'collection'),
  search('/app/search', 'other'),
  searchResults('/app/search-results', 'other'),
  justForYou('/app/just-for-you', 'other'),
  signIn('/app/sign-in', 'other'),
  profile('/app/profile', 'other'),
  styleProfile('/app/style-profile', 'other'),
  tryOn('/app/try-on', 'other'),
  myTryOns('/app/my-try-ons', 'other'),
  bag('/app/bag', 'other'),
  other('/app', 'other');

  const StylzPage(this.path, this.type);

  final String path;
  final String type;
}
