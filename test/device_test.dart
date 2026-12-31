import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:stylz_sense/src/demo/demo_photo_data.dart';
import 'package:stylz_sense/src/storage.dart';
import 'package:stylz_sense/stylz_sense.dart';

import 'support/support.dart';

class _Picker extends ImagePickerPlatform {
  _Picker(this.answer);

  final XFile? Function() answer;
  ImageSource? source;
  ImagePickerOptions? options;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    this.source = source;
    this.options = options;
    return answer();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('storage', () {
    test('keeps, returns and removes values', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final storage = StylzDeviceStorage();
      await storage.write('a', 'plain');
      await storage.writeSecret('b', 'secret');
      expect(await storage.read('a'), 'plain');
      expect(await storage.readSecret('b'), 'secret');
      expect((await SharedPreferences.getInstance()).getKeys(), {'stylz_sense.a'});
      await storage.write('a', null);
      await storage.writeSecret('b', null);
      expect(await storage.read('a'), isNull);
      expect(await storage.readSecret('b'), isNull);
    });

    test('a phone whose secure storage fails starts signed out', () async {
      SharedPreferences.setMockInitialValues({});
      const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
      final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'BadPaddingException'),
      );
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final scripted = ScriptedSense(
        (request) => json(request.path == '/auth/verify-otp' ? {'token': 't'} : {'token': 'otp'}),
        storage: StylzDeviceStorage(),
      );
      await scripted.sense.start();
      expect(scripted.sense.isOn, isTrue);
      await scripted.sense.session.requestOtp('9999900000');
      await scripted.sense.session.verifyOtp('1234');
      expect(scripted.sense.session.isSignedIn, isTrue);
    });
  });

  group('photos', () {
    final png = base64Decode(demoPhotoPng);

    Future<StylzPhoto?> pick(
      _Picker picker, [
      StylzPhotoSource source = StylzPhotoSource.camera,
      StylzPhotoUse use = StylzPhotoUse.search,
    ]) {
      ImagePickerPlatform.instance = picker;
      return StylzDevicePhotoPicker().pick(source, use);
    }

    test('are shrunk by the platform to the size each use allows', () async {
      final picker = _Picker(() => XFile.fromData(png));
      final photo = await pick(picker, StylzPhotoSource.camera, StylzPhotoUse.faceScan);
      expect(photo!.mimeType, 'image/png');
      expect(photo.fileName, 'photo.png');
      expect(picker.source, ImageSource.camera);
      expect(picker.options!.maxWidth, 1536);
      expect(picker.options!.preferredCameraDevice, CameraDevice.front);
      await pick(picker);
      expect(picker.options!.maxWidth, 1280);
      expect(picker.options!.preferredCameraDevice, CameraDevice.rear);
    });

    test('are null when the shopper backs out', () async {
      expect(await pick(_Picker(() => null)), isNull);
    });

    test('explain a refused permission', () async {
      final refused = _Picker(() => throw PlatformException(code: 'camera_access_denied'));
      await expectLater(pick(refused), failsWith(StylzErrorKind.photoAccessDenied));
      final gallery = _Picker(() => throw PlatformException(code: 'photo_access_denied'));
      await expectLater(
        pick(gallery, StylzPhotoSource.gallery),
        failsWith(StylzErrorKind.photoAccessDenied),
      );
      final broken = _Picker(() => throw PlatformException(code: 'invalid_image'));
      await expectLater(pick(broken), failsWith(StylzErrorKind.photoRejected));
    });

    test('in a format the server cannot read are redrawn as PNG', () async {
      final gif = base64Decode('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7');
      final photo = await StylzPhoto.prepare(gif, StylzPhotoUse.search);
      expect(photo.mimeType, 'image/png');
      expect(photo.bytes.take(4), [0x89, 0x50, 0x4E, 0x47]);
    });

    test('too large to send are made smaller', () async {
      final padded = Uint8List(11 * 1024 * 1024)..setAll(0, png);
      final photo = await StylzPhoto.prepare(padded, StylzPhotoUse.search);
      expect(photo.bytes.length, lessThan(1024 * 1024));
    });

    test('that are not photos are refused', () async {
      await expectLater(
        StylzPhoto.prepare(Uint8List.fromList('not a photo'.codeUnits), StylzPhotoUse.search),
        failsWith(StylzErrorKind.photoRejected),
      );
    });
  });
}
