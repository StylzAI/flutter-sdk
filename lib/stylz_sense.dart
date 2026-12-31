/// Outfit scores, styling, search and try-on for a partner's app, under the partner's own brand.
///
/// Create a [StylzSense], put it in a [StylzSenseScope] above the app's screens, and place the widgets.
library;

export 'src/config.dart' show StylzConfig, StylzFeature, StylzGender;
export 'src/demo/demo_photos.dart' show StylzDemoPhotoPicker;
export 'src/demo/demo_server.dart' show StylzDemoRequest, StylzDemoServer;
export 'src/errors.dart';
export 'src/events/event_names.dart';
export 'src/events/events.dart' show StylzEvents;
export 'src/flows.dart' show StylzPages;
export 'src/models.dart' show StylzProduct;
export 'src/photos.dart';
export 'src/scope.dart' show StylzSenseScope;
export 'src/session.dart' show StylzSession;
export 'src/storage.dart' show StylzMemoryStorage, StylzStorage;
export 'src/stylz_sense.dart';
export 'src/theme.dart' show StylzThemeOverrides;
export 'src/widgets/complete_the_look.dart';
export 'src/widgets/image.dart';
export 'src/widgets/outfit_score_badge.dart';
export 'src/widgets/outfit_score_button.dart';
export 'src/widgets/search_button.dart';
export 'src/widgets/similar_items.dart';
export 'src/widgets/try_on_button.dart';
