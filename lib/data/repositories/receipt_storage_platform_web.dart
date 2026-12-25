import 'package:idb_shim/idb_client_native.dart' show idbFactoryNative;

import '../../features/bills/domain/receipt_storage.dart';
import 'browser_receipt_storage.dart';

/// Photos live in the browser's IndexedDB.
///
/// This uses the native IndexedDB factory directly, not `idbFactoryBrowser`:
/// that one quietly falls back to memory when IndexedDB is unavailable, and
/// photos that vanish on refresh with no warning are worse than an error.
Future<ReceiptStorage> openPlatformReceiptStorage() async =>
    BrowserReceiptStorage(idbFactoryNative);
