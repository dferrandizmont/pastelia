import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker_android/image_picker_android.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:pastelia/engine/user_color.dart';
import 'package:pastelia/platform/photo_color_source.dart';

import 'fake_photo_color_source.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final original = ImagePickerPlatform.instance;
  late _Picker picker;
  late Directory directory;
  const source = ImagePickerPhotoColorSource();
  const uuid = '3ea5dfbb-3148-42ba-adcc-2ecbe80801ae';

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('pastelia-photo-');
    addTearDown(() => directory.delete(recursive: true));
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => directory.path);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    picker = _Picker();
    ImagePickerPlatform.instance = picker;
  });
  tearDown(() => ImagePickerPlatform.instance = original);

  Future<File> selectPng(img.Image image, {Directory? parent}) async {
    final file = File.fromUri((parent ?? directory).uri.resolve('photo.png'));
    await file.writeAsBytes(img.encodePng(image));
    picker.result = XFile(file.path);
    return file;
  }

  test(
    'uses the Android Photo Picker without resizing or requesting metadata',
    () async {
      expect(await source.pickPhoto(), isNull);
      expect(picker.useAndroidPhotoPicker, isTrue);
      expect(picker.source, ImageSource.gallery);
      expect(picker.options?.maxWidth, isNull);
      expect(picker.options?.maxHeight, isNull);
      expect(picker.options?.requestFullMetadata, isFalse);
    },
  );

  test(
    'decodes small photos at native size and samples a disk in OKLab',
    () async {
      final png = img.Image(width: 3, height: 3, numChannels: 4);
      for (final (x, y) in [(0, 0), (0, 2), (2, 0), (2, 2)]) {
        png.setPixelRgba(x, y, 0, 255, 0, 255);
      }
      png.setPixelRgba(1, 1, 255, 0, 0, 255);
      png.setPixelRgba(1, 0, 255, 0, 0, 255);
      png.setPixelRgba(1, 2, 0, 0, 255, 255);
      png.setPixelRgba(0, 1, 0, 0, 255, 255);
      final parent = await Directory.fromUri(directory.uri.resolve('$uuid/'))
          .create();
      final unrelated = File.fromUri(directory.uri.resolve('unrelated.png'));
      await unrelated.writeAsString('keep');
      final file = await selectPng(png, parent: parent);
      final image = (await pickPhoto())!;
      addTearDown(image.dispose);
      expect(await file.exists(), isFalse);
      expect(await parent.exists(), isFalse);
      expect(await unrelated.readAsString(), 'keep');
      expect((image.width, image.height), (3, 3));
      expect(toHex(sampleColor(image, 0.5, 0.5, radius: 0)), '#FF0000');
      expect(toHex(sampleColor(image, 1, 0, radius: 0)), '#00FF00');
      expect(toHex(sampleColor(image, 1, 0.5, radius: 0)), '#000000');

      final average = sampleColor(image, 0.5, 0.5, radius: 1).toLab();
      expect(average.l, closeTo(0.5399845, 1e-6));
      expect(average.a, closeTo(0.0962030, 1e-6));
      expect(average.b, closeTo(-0.0928409, 1e-6));
    },
  );

  test('gives the main colors of the picked photo', () async {
    final png = img.Image(width: 8, height: 4, numChannels: 4);
    for (var y = 0; y < 4; y++) {
      for (var x = 0; x < 8; x++) {
        if (x < 5) {
          png.setPixelRgba(x, y, 230, 40, 40, 255);
        } else {
          png.setPixelRgba(x, y, 40, 60, 230, 255);
        }
      }
    }
    await selectPng(png);
    final image = (await source.pickPhoto())!;
    addTearDown(image.dispose);
    expect(source.dominantColors(image, count: 6).map(toHex).toList(), [
      '#E62828',
      '#283CE6',
    ]);
    expect(source.dominantColors(image, count: 1).map(toHex).toList(), [
      '#E62828',
    ]);
    // An image that did not come from pickPhoto has nothing to read.
    final other = image.clone();
    addTearDown(other.dispose);
    expect(() => source.dominantColors(other), throwsArgumentError);
  });

  test('tells a photo stuck in iCloud from any other failure', () {
    PlatformException error(Object? details, {String code = 'invalid_image'}) =>
        PlatformException(code: code, message: 'x', details: details);
    expect(isCloudPhotoError(error('CloudPhotoLibraryErrorDomain')), isTrue);
    expect(isCloudPhotoError(error('NSURLErrorDomain')), isTrue);
    expect(isCloudPhotoError(error('NSItemProviderErrorDomain')), isFalse);
    expect(isCloudPhotoError(error(null)), isFalse);
    expect(isCloudPhotoError(error(7)), isFalse);
    expect(
      isCloudPhotoError(error('CloudPhotoLibraryErrorDomain', code: 'other')),
      isFalse,
    );
    expect(
      isCloudPhotoError(StateError('CloudPhotoLibraryErrorDomain')),
      isFalse,
    );
  });

  test('caps either long side at 1024 px and keeps the aspect ratio', () async {
    for (final (width, height, targetWidth, targetHeight) in [
      (2048, 8, 1024, 4),
      (8, 2048, 4, 1024),
      (4096, 1, 1024, 1),
      (1, 4096, 1, 1024),
    ]) {
      await selectPng(img.Image(width: width, height: height));
      final image = (await source.pickPhoto())!;
      addTearDown(image.dispose);
      expect((image.width, image.height), (targetWidth, targetHeight));
    }
  });

  test('deletes a corrupt temporary even when decoding fails', () async {
    final file = File.fromUri(directory.uri.resolve('corrupt.png'));
    await file.writeAsString('not a PNG');
    picker.result = XFile(file.path);

    await expectLater(source.pickPhoto(), throwsA(isA<Exception>()));
    expect(await file.exists(), isFalse);
  });

  test('preserves the read failure if the temporary has disappeared', () async {
    final file = await selectPng(img.Image(width: 1, height: 1));
    await file.delete();

    await expectLater(
      source.pickPhoto(),
      throwsA(
        isA<Exception>().having(
          (error) => error.toString(),
          'message',
          contains('Could not load file'),
        ),
      ),
    );
    expect(await file.exists(), isFalse);
  });

  test('consumes lost photos even when an earlier deletion fails', () async {
    final failed = await Directory.fromUri(directory.uri.resolve('failed/'))
        .create();
    final parent = await Directory.fromUri(directory.uri.resolve('$uuid/'))
        .create();
    final first = File.fromUri(parent.uri.resolve('first.png'));
    final second = File.fromUri(parent.uri.resolve('second.png'));
    final unrelated = File.fromUri(directory.uri.resolve('unrelated.png'));
    await first.writeAsString('no need to decode');
    await second.writeAsString('no need to decode');
    await unrelated.writeAsString('keep');
    picker.lostData = LostDataResponse(
      file: XFile(second.path),
      files: [XFile(failed.path), XFile(first.path), XFile(second.path)],
    );

    await source.recoverLostSelection();

    expect(picker.lostData.isEmpty, isTrue);
    expect(await failed.exists(), isTrue);
    expect(await first.exists(), isFalse);
    expect(await second.exists(), isFalse);
    expect(await parent.exists(), isFalse);
    expect(await unrelated.readAsString(), 'keep');
    await source.recoverLostSelection();
  });

  test('keeps nonempty, non-UUID and nested cache directories', () async {
    final nonempty = await Directory.fromUri(directory.uri.resolve('$uuid/'))
        .create();
    final keep = File.fromUri(nonempty.uri.resolve('unrelated.png'));
    await keep.writeAsString('keep');

    for (final parent in [
      nonempty,
      await Directory.fromUri(directory.uri.resolve('ordinary/')).create(),
      await Directory.fromUri(directory.uri.resolve('nested/$uuid/'))
          .create(recursive: true),
    ]) {
      final file = await selectPng(
        img.Image(width: 1, height: 1),
        parent: parent,
      );
      final image = (await source.pickPhoto())!;
      image.dispose();
      expect(await file.exists(), isFalse);
      expect(await parent.exists(), isTrue);
    }
    expect(await keep.readAsString(), 'keep');
  });

  test(
    'the UI fake provides a caller-owned image and an injected color',
    () async {
      await selectPng(img.Image(width: 1, height: 1));
      final image = (await source.pickPhoto())!;
      addTearDown(image.dispose);
      final color = fromRgb(79, 179, 193);
      final fake = FakePhotoColorSource(photo: image, color: color);
      final selected = (await fake.pickPhoto())!;
      addTearDown(selected.dispose);
      expect(selected.isCloneOf(image), isTrue);
      expect(fake.sampleColor(selected, 0, 1), same(color));
      expect(await const FakePhotoColorSource().pickPhoto(), isNull);
    },
  );
}

final class _Picker extends ImagePickerAndroid {
  XFile? result;
  ImageSource? source;
  ImageOptions? options;
  LostDataResponse lostData = LostDataResponse.empty();

  @override
  Future<LostDataResponse> getLostData() async {
    final response = lostData;
    lostData = LostDataResponse.empty();
    return response;
  }

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImageOptions options = const ImageOptions(),
  }) async {
    this.source = source;
    this.options = options;
    return result;
  }
}
