enum StylzErrorKind {
  /// The request can be corrected.
  invalid,

  /// The shopper has to sign in, or sign in again.
  signInNeeded,

  /// The partner key, app id or feature isn't available.
  unavailable,

  /// The photo can't be used; ask for another.
  photoRejected,

  /// The phone's settings don't let the app use the camera or photos.
  photoAccessDenied,

  tooManyRequests,

  /// Something failed on the server.
  server,

  /// No connection, or no answer in time.
  connection,
}

/// Why a request failed. [message] is written for the shopper and is safe to show.
class StylzException implements Exception {
  const StylzException(this.kind, this.message, {this.status, this.retryAfter});

  static const signInNeeded =
      StylzException(StylzErrorKind.signInNeeded, 'Please sign in to continue.');

  /// The text to show for any error, including ones the SDK didn't expect.
  static String messageFor(Object error) =>
      error is StylzException ? error.message : 'Something went wrong. Please try again.';

  final StylzErrorKind kind;
  final String message;
  final int? status;

  /// How long to wait before trying again, when the server says.
  final Duration? retryAfter;

  @override
  String toString() => 'StylzException(${kind.name}, $status): $message';
}
