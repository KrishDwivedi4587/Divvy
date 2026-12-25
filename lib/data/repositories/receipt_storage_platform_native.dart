import 'package:path_provider/path_provider.dart';

import '../../features/bills/domain/receipt_storage.dart';
import 'local_receipt_storage.dart';

/// Photos live in the app's documents folder, which is private to the app and
/// survives restarts and updates.
Future<ReceiptStorage> openPlatformReceiptStorage() async =>
    LocalReceiptStorage(await getApplicationDocumentsDirectory());
