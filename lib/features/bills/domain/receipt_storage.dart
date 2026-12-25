import 'dart:typed_data';

/// A receipt photo on its way into storage.
///
/// On Android [path] is the file the camera or gallery picker wrote, and
/// [bytes] is null: the file is copied, never loaded into memory. In a browser
/// there is no file, so [bytes] holds the photo and [path] is only a label.
class ReceiptPhoto {
  const ReceiptPhoto({required this.path, this.bytes});

  final String path;
  final Uint8List? bytes;
}

/// Where bill photos are kept, as the rest of the app sees it.
///
/// Two implementations exist: files in the app's documents folder on Android
/// (`LocalReceiptStorage`) and IndexedDB in a browser
/// (`BrowserReceiptStorage`). Nothing outside them knows which one it has: a
/// stored photo is addressed by a path *relative to the storage root*, such as
/// `receipts/<billId>.jpg`, and read back as bytes.
abstract interface class ReceiptStorage {
  /// Stores [photo] for [billId] and returns its relative path. Only that
  /// relative path is ever saved in the database, so it stays valid when an app
  /// folder moves or a browser profile is copied.
  ///
  /// Throws [ReceiptStorageException] if the photo cannot be stored.
  Future<String> save({required ReceiptPhoto photo, required String billId});

  /// The stored photo's bytes, or null if it is gone or the path is not a safe
  /// relative path. Never throws for a missing photo.
  Future<Uint8List?> read(String relativePath);

  /// Deletes a stored photo. A missing photo is not an error. Returns whether
  /// one was actually removed.
  Future<bool> delete(String relativePath);

  /// Deletes every stored photo.
  Future<void> deleteAll();
}

/// A photo could not be stored. [message] is plain language, safe to show.
class ReceiptStorageException implements Exception {
  const ReceiptStorageException(this.message);

  final String message;

  @override
  String toString() => 'ReceiptStorageException: $message';
}

/// The folder every stored photo lives under.
const String receiptFolder = 'receipts';

/// Whether [relative] is a plain `receipts/<name>` path.
///
/// Stored paths come from the app's own database, but a path is a path: it is
/// checked before it is used to read or delete anything, so one that is
/// absolute, climbs out with `..`, or uses a drive letter or backslash is
/// refused on every platform.
bool isSafeReceiptPath(String relative) {
  if (relative.isEmpty ||
      relative.startsWith('/') ||
      relative.contains('\\') ||
      relative.contains(':')) {
    return false;
  }
  final parts = relative.split('/');
  if (parts.any((s) => s == '..' || s == '.' || s.isEmpty)) return false;
  return parts.length >= 2 && parts.first == receiptFolder;
}
