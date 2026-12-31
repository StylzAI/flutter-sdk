import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';

import 'errors.dart';

enum StylzPhotoSource { camera, gallery }

/// What a photo is for, which decides how large it's sent.
enum StylzPhotoUse {
  search(1280),
  tryOn(1536),
  faceScan(1536);

  const StylzPhotoUse(this.longestEdge);

  final double longestEdge;
}

/// A photo ready to upload: JPG, PNG or WEBP, and at most 10 MB.
class StylzPhoto {
  StylzPhoto._(this.bytes, this.mimeType);

  static const _maxBytes = 10 * 1024 * 1024;

  static const _unusable = StylzException(
    StylzErrorKind.photoRejected,
    "We couldn't use that photo. Please try another.",
  );

  /// Checks [bytes], and redraws them when the server can't read their format or they're too large.
  static Future<StylzPhoto> prepare(Uint8List bytes, StylzPhotoUse use) async {
    final mimeType = _mimeType(bytes);
    if (mimeType != null && bytes.length <= _maxBytes) return StylzPhoto._(bytes, mimeType);
    final redrawn = await _redraw(bytes, use.longestEdge.round());
    if (redrawn.length > _maxBytes) throw _unusable;
    return StylzPhoto._(redrawn, 'image/png');
  }

  final Uint8List bytes;
  final String mimeType;

  String get fileName => 'photo.${mimeType == 'image/jpeg' ? 'jpg' : mimeType.split('/').last}';

  static String? _mimeType(Uint8List bytes) {
    bool has(List<int> signature, [int offset = 0]) {
      if (bytes.length < offset + signature.length) return false;
      for (var i = 0; i < signature.length; i++) {
        if (bytes[offset + i] != signature[i]) return false;
      }
      return true;
    }

    if (has([0xFF, 0xD8, 0xFF])) return 'image/jpeg';
    if (has([0x89, 0x50, 0x4E, 0x47])) return 'image/png';
    if (has('RIFF'.codeUnits) && has('WEBP'.codeUnits, 8)) return 'image/webp';
    return null;
  }

  static Future<Uint8List> _redraw(Uint8List bytes, int longestEdge) async {
    try {
      final codec = await ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: (width, height) {
          if (width <= longestEdge && height <= longestEdge) {
            return ui.TargetImageSize(width: width, height: height);
          }
          return width > height
              ? ui.TargetImageSize(width: longestEdge)
              : ui.TargetImageSize(height: longestEdge);
        },
      );
      final image = (await codec.getNextFrame()).image;
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      return data!.buffer.asUint8List();
    } catch (_) {
      throw _unusable;
    }
  }
}

/// Asks the shopper for a photo. Replace it to use the partner app's own picker.
abstract class StylzPhotoPicker {
  /// Returns null when the shopper backs out.
  Future<StylzPhoto?> pick(StylzPhotoSource source, StylzPhotoUse use);
}

/// Uses the phone's own camera and photo picker.
class StylzDevicePhotoPicker implements StylzPhotoPicker {
  @override
  Future<StylzPhoto?> pick(StylzPhotoSource source, StylzPhotoUse use) async {
    final Uint8List bytes;
    try {
      final file = await ImagePicker().pickImage(
        source: source == StylzPhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: use.longestEdge,
        maxHeight: use.longestEdge,
        imageQuality: 88,
        preferredCameraDevice:
            use == StylzPhotoUse.faceScan ? CameraDevice.front : CameraDevice.rear,
        requestFullMetadata: false,
      );
      if (file == null) return null;
      bytes = await file.readAsBytes();
    } on PlatformException catch (error) {
      throw error.code.contains('denied')
          ? StylzException(
              StylzErrorKind.photoAccessDenied,
              source == StylzPhotoSource.camera
                  ? "Allow camera access in your phone's settings, or choose a photo instead."
                  : "Allow photo access in your phone's settings, or take a photo instead.",
            )
          : const StylzException(
              StylzErrorKind.photoRejected,
              "We couldn't open that photo. Please try another.",
            );
    }
    return StylzPhoto.prepare(bytes, use);
  }
}
