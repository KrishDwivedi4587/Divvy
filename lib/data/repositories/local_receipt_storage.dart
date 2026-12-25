import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../../features/bills/domain/receipt_storage.dart';

/// Keeps bill photos as files under `<root>/receipts/`: the Android
/// implementation. The photo the picker wrote is copied, never loaded into
/// memory.
class LocalReceiptStorage implements ReceiptStorage {
  LocalReceiptStorage(this._root);

  final Directory _root;

  static const String folder = receiptFolder;

  Directory get _receipts => Directory(p.join(_root.path, folder));

  /// A relative path is only used if it is a plain `receipts/<name>` path
  /// (see [isSafeReceiptPath]) and is not absolute on this platform either.
  bool _isSafe(String relative) =>
      isSafeReceiptPath(relative) && !p.isAbsolute(relative);

  File _fileFor(String relative) =>
      File(p.joinAll([_root.path, ...relative.split('/')]));

  @override
  Future<String> save({
    required ReceiptPhoto photo,
    required String billId,
  }) async {
    final source = File(photo.path);
    if (!await source.exists()) {
      throw FileSystemException('Photo not found', photo.path);
    }
    await _receipts.create(recursive: true);

    final extension = p.extension(photo.path).toLowerCase();
    final name = '$billId${extension.isEmpty ? '.jpg' : extension}';
    final target = File(p.join(_receipts.path, name));

    // Copy to a temporary name first, then rename, so a crash mid-copy never
    // leaves a half-written photo under a name the database will point at.
    final partial = File('${target.path}.part');
    await source.copy(partial.path);
    await partial.rename(target.path);
    return '$folder/$name';
  }

  /// The absolute path of a stored photo, or null if it is gone or the path is
  /// not safe. Specific to files: a browser has no such path.
  Future<String?> resolve(String relativePath) async {
    if (!_isSafe(relativePath)) return null;
    final file = _fileFor(relativePath);
    return await file.exists() ? file.path : null;
  }

  @override
  Future<Uint8List?> read(String relativePath) async {
    if (!_isSafe(relativePath)) return null;
    final file = _fileFor(relativePath);
    try {
      return await file.readAsBytes();
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<bool> delete(String relativePath) async {
    if (!_isSafe(relativePath)) return false;
    final file = _fileFor(relativePath);
    if (!await file.exists()) return false;
    await file.delete();
    return true;
  }

  @override
  Future<void> deleteAll() async {
    if (await _receipts.exists()) await _receipts.delete(recursive: true);
  }
}
