import 'dart:convert';

import '../photos.dart';
import 'demo_photo_data.dart';

/// Hands over a drawn person instead of opening the camera, which simulators don't have.
class StylzDemoPhotoPicker implements StylzPhotoPicker {
  @override
  Future<StylzPhoto?> pick(StylzPhotoSource source, StylzPhotoUse use) =>
      StylzPhoto.prepare(base64Decode(demoPhotoPng), use);
}
