import 'events/event_names.dart';
import 'photos.dart';

/// The ways to search, with what each is called and recorded as.
enum StylzSearchMode {
  describe(
    'Your stylist picks',
    StylzEvent.describeSubmit,
    StylzEvent.describeSuccess,
    StylzEvent.describeFailure,
  ),
  similar(
    'Similar items',
    StylzEvent.shopTheLookSubmit,
    StylzEvent.shopTheLookSuccess,
    StylzEvent.shopTheLookFailure,
  ),
  complete(
    'Complete the look',
    StylzEvent.photoCompleteLookSubmit,
    StylzEvent.photoCompleteLookSuccess,
    StylzEvent.photoCompleteLookFailure,
  );

  const StylzSearchMode(this.kicker, this.submitted, this.succeeded, this.failed);

  final String kicker;
  final StylzEvent submitted;
  final StylzEvent succeeded;
  final StylzEvent failed;
}

/// What the shopper asked for, in words or with a photo.
class StylzSearchRequest {
  const StylzSearchRequest.describe({this.text = '', this.occasion})
      : mode = StylzSearchMode.describe,
        photo = null;

  const StylzSearchRequest.photo(this.mode, StylzPhoto this.photo)
      : text = '',
        occasion = null;

  final StylzSearchMode mode;
  final String text;
  final String? occasion;
  final StylzPhoto? photo;

  /// The words the server searches with.
  String get searchText {
    final occasion = this.occasion;
    if (occasion == null) return text;
    return text.isEmpty ? '$occasion outfits' : '$text, for ${occasion.toLowerCase()}';
  }

  /// The same request with [change] added, such as "make it more festive".
  StylzSearchRequest refinedWith(String change) {
    final sentence = change[0].toUpperCase() + change.substring(1);
    final ended = RegExp(r'[.!?]$').hasMatch(text);
    return StylzSearchRequest.describe(
      text: text.isEmpty ? sentence : '$text${ended ? '' : '.'} $sentence',
      occasion: occasion,
    );
  }

  Map<String, Object?> get eventData => {
        if (mode == StylzSearchMode.describe) 'prompt': searchText,
      };
}
