import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/receipt_photo_source.dart';

/// What the picker handed back: a file path, plus the photo's bytes where there
/// is no file to read (the browser).
class PickedImage {
  const PickedImage(this.path, {this.bytes});

  final String path;
  final Uint8List? bytes;
}

/// Opens the system camera or photo picker and returns the photo chosen, or
/// null if the user backed out. Throws [PlatformException] for platform
/// failures and [PhotoTooLarge] for a photo that is still huge after scaling.
typedef PickImage = Future<PickedImage?> Function(PhotoSource source);

/// A photo that is still larger than [ImagePickerPhotoSource.maxPhotoBytes]
/// after the picker's own scaling, which means scaling did not happen.
class PhotoTooLarge implements Exception {
  const PhotoTooLarge();
}

/// Camera and gallery through the `image_picker` plugin.
///
/// On Android both go through the system's own UI. In a browser the camera is a
/// file chooser that asks for the camera on devices that have one, and the
/// gallery is a plain file chooser. Images stay on the device: nothing here
/// uploads.
///
/// JPEG at 85% and at most [maxPhotoWidth] pixels wide keeps a receipt legible
/// while avoiding multi-megabyte originals. There is no crop step on purpose: a
/// square crop would cut the bottom off a tall receipt. The same limits are
/// passed on every platform and the plugin applies them on each.
///
/// On Android the photo stays a file: only its path is returned, so it is read
/// by the recogniser and copied into storage without ever being held in memory.
/// A browser has no file, so there the bytes are read once, here, and carried
/// with the photo.
class ImagePickerPhotoSource implements ReceiptPhotoSource {
  ImagePickerPhotoSource({PickImage? pick}) : _pick = pick ?? _pickWithPlugin;

  final PickImage _pick;

  /// Photos wider than this are scaled down, keeping their proportions.
  static const double maxPhotoWidth = 2000;

  /// Largest photo accepted after scaling. A scaled receipt is well under 2 MB;
  /// anything near this means scaling did not apply (an unusual format), and
  /// decoding it would be slow and memory-hungry on a phone.
  static const int maxPhotoBytes = 15 * 1024 * 1024;

  static Future<PickedImage?> _pickWithPlugin(PhotoSource source) async {
    final file = await ImagePicker().pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      // Width only: a tall receipt keeps its legibility, and a 12 MP photo is
      // brought down to a size recognition handles quickly and in little memory.
      maxWidth: maxPhotoWidth,
      imageQuality: 85,
      requestFullMetadata: false,
    );
    if (file == null) return null;
    if (await file.length() > maxPhotoBytes) throw const PhotoTooLarge();
    return PickedImage(
      file.path,
      // Only where there is no file to read the photo from.
      bytes: kIsWeb ? await file.readAsBytes() : null,
    );
  }

  @override
  Future<PhotoResult> takePhoto() => _run(PhotoSource.camera);

  @override
  Future<PhotoResult> pickFromGallery() => _run(PhotoSource.gallery);

  Future<PhotoResult> _run(PhotoSource source) async {
    try {
      final picked = await _pick(source);
      if (picked == null) return const PhotoCancelled();
      if (picked.path.isEmpty) {
        return const PhotoFailed('No photo came back. Please try again.');
      }
      return PhotoPicked(picked.path, source, bytes: picked.bytes);
    } on PhotoTooLarge {
      return const PhotoFailed(
        'That photo is too large to use. Choose a smaller one, or take a new '
        'photo.',
      );
    } on PlatformException catch (e) {
      return describePickerError(e, source);
    } catch (_) {
      return PhotoFailed(_genericMessage(source));
    }
  }

  /// Turns a plugin error into a result the UI can show. Public for tests.
  static PhotoResult describePickerError(
    PlatformException e,
    PhotoSource source,
  ) {
    final code = e.code;
    if (code == 'camera_access_denied' || code == 'camera_access_restricted') {
      return const PhotoDenied();
    }
    // A photo-library refusal is not expected from the system picker, but if
    // the plugin falls back to a mode that needs access, say so.
    if (code == 'photo_access_denied' || code == 'photo_access_restricted') {
      return const PhotoFailed(
        'Divvy cannot open your photos. Allow photo access in Settings, '
        'or take a photo instead.',
      );
    }
    if (source == PhotoSource.camera &&
        (code == 'no_available_camera' ||
            RegExp(
              'simulator|emulator|not available|no camera|unavailable',
              caseSensitive: false,
            ).hasMatch('${e.message}'))) {
      return const PhotoFailed(
        "The camera isn't available on this device. "
        'Choose a photo from your library instead.',
      );
    }
    return PhotoFailed(_genericMessage(source));
  }

  static String _genericMessage(PhotoSource source) =>
      source == PhotoSource.camera
      ? "Couldn't open the camera. Please try again, "
            'or choose a photo from your library.'
      : "Couldn't open your photo library. Please try again.";
}
