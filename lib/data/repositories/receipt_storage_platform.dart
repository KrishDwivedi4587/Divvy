/// Which receipt storage this build uses, chosen at compile time, like the
/// database in `database_platform.dart`.
///
/// - Android (and anywhere else without `dart:js_interop`): files in the app's
///   documents folder.
/// - Browser: IndexedDB.
///
/// Only the web file imports the IndexedDB factory and only the native file
/// imports `path_provider`, so neither build includes the other's code.
library;

export 'receipt_storage_platform_native.dart'
    if (dart.library.js_interop) 'receipt_storage_platform_web.dart';
