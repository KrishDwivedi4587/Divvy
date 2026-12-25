/// Camera and photo-library access, as the rest of the app sees it.
///
/// Both entry points return the same [PhotoResult], so the camera and the
/// gallery feed one shared workflow (capture, preview, scan). Every
/// non-success outcome is an explicit case rather than a thrown exception, so
/// the UI can give each one a proper message instead of a blank screen.
library;

import 'dart:typed_data';

enum PhotoSource { camera, gallery }

sealed class PhotoResult {
  const PhotoResult();
}

/// A photo was chosen.
///
/// On Android [path] is a temporary file the plugin wrote, and [bytes] is null:
/// the file is read by the recogniser and copied into app storage only if the
/// bill is saved. In a browser there is no file, so [bytes] holds the photo
/// (already scaled by the picker) and [path] is only a label.
final class PhotoPicked extends PhotoResult {
  const PhotoPicked(this.path, this.source, {this.bytes});

  final String path;
  final PhotoSource source;
  final Uint8List? bytes;
}

/// The user closed the camera or picker without choosing anything.
final class PhotoCancelled extends PhotoResult {
  const PhotoCancelled();
}

/// The operating system refused camera access. After a refusal Android does
/// not always ask again, so the way back is the app's permission settings.
final class PhotoDenied extends PhotoResult {
  const PhotoDenied();
}

final class PhotoFailed extends PhotoResult {
  const PhotoFailed(this.message);

  /// Plain language, safe to show as is.
  final String message;
}

abstract interface class ReceiptPhotoSource {
  Future<PhotoResult> takePhoto();
  Future<PhotoResult> pickFromGallery();
}
