import '../../features/bills/domain/receipt_storage.dart';

/// Receipt storage for builds that have no app folder to keep photos in (the
/// web build). It never pretends: saving fails with a clear error, and there is
/// nothing to read or delete.
///
/// A bill with no photo never calls [save], so bills entered by hand are saved
/// normally.
class UnsupportedReceiptStorage implements ReceiptStorage {
  const UnsupportedReceiptStorage();

  @override
  Future<String> save({required String sourcePath, required String billId}) {
    throw UnsupportedError(
      'Receipt photos can only be stored in the phone app, not in the web '
      'version.',
    );
  }

  @override
  Future<String?> resolve(String relativePath) async => null;

  @override
  Future<bool> delete(String relativePath) async => false;

  @override
  Future<void> deleteAll() async {}
}
