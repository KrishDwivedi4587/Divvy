import 'dart:typed_data';

import 'package:idb_shim/idb.dart';

import '../../features/bills/domain/receipt_storage.dart';

/// Keeps bill photos in the browser's IndexedDB: the Chrome implementation.
///
/// A browser has no app folder, and the picker hands over an in-memory blob that
/// is gone after a refresh, so the photo's bytes are copied into IndexedDB when
/// the bill is saved. It survives refreshes and restarts, like the SQLite
/// database next to it, and is addressed by the same relative path
/// (`receipts/<billId>.jpg`) the database stores on every platform.
///
/// This class only uses the portable `idb_shim` API, so it is tested on the VM
/// with an in-memory factory. Only the choice of the real browser factory is
/// web-specific (see `receipt_storage_platform_web.dart`).
class BrowserReceiptStorage implements ReceiptStorage {
  BrowserReceiptStorage(this._factory, {this._databaseName = 'divvy_receipts'});

  final IdbFactory _factory;
  final String _databaseName;

  /// The largest photo accepted, after the picker has scaled it. A photo this
  /// big means scaling did not happen (an unusual format, say), and keeping it
  /// would eat into the browser's storage quota.
  static const int maxPhotoBytes = 15 * 1024 * 1024;

  static const String _store = 'photos';

  Future<Database>? _open;

  /// Opened once, on first use. A failed open is not cached, so the next call
  /// tries again.
  Future<Database> get _db => _open ??= _factory
      .open(
        _databaseName,
        version: 1,
        onUpgradeNeeded: (e) => e.database.createObjectStore(_store),
      )
      .catchError((Object error) {
        _open = null;
        throw ReceiptStorageException(
          "This browser couldn't open its storage for receipt photos.",
        );
      });

  @override
  Future<String> save({
    required ReceiptPhoto photo,
    required String billId,
  }) async {
    final bytes = photo.bytes;
    if (bytes == null || bytes.isEmpty) {
      throw const ReceiptStorageException(
        'The photo is empty, so it could not be kept with the bill.',
      );
    }
    if (bytes.length > maxPhotoBytes) {
      throw const ReceiptStorageException(
        'That photo is too large to keep. Choose a smaller one.',
      );
    }

    final key = '$receiptFolder/$billId.jpg';
    try {
      final txn = (await _db).transaction(_store, idbModeReadWrite);
      await txn.objectStore(_store).put(bytes, key);
      await txn.completed;
    } on DatabaseException catch (e) {
      // Most often the browser's storage quota.
      throw ReceiptStorageException(
        "The browser couldn't store the photo (${e.message}). Free some "
        'space and try again.',
      );
    }
    return key;
  }

  @override
  Future<Uint8List?> read(String relativePath) async {
    if (!isSafeReceiptPath(relativePath)) return null;
    final txn = (await _db).transaction(_store, idbModeReadOnly);
    final value = await txn.objectStore(_store).getObject(relativePath);
    await txn.completed;
    return value is Uint8List ? value : null;
  }

  @override
  Future<bool> delete(String relativePath) async {
    if (!isSafeReceiptPath(relativePath)) return false;
    final txn = (await _db).transaction(_store, idbModeReadWrite);
    final store = txn.objectStore(_store);
    final existed = await store.getObject(relativePath) != null;
    if (existed) await store.delete(relativePath);
    await txn.completed;
    return existed;
  }

  @override
  Future<void> deleteAll() async {
    final txn = (await _db).transaction(_store, idbModeReadWrite);
    await txn.objectStore(_store).clear();
    await txn.completed;
  }
}
