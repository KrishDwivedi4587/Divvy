/// Which SQLite implementation this build uses, chosen at compile time.
///
/// - On iOS and Android (and anywhere else `dart:js_interop` is absent) it is
///   `sqflite`: the platform plugin, exactly as before.
/// - On the web it is `sqflite_common_ffi_web`: SQLite compiled to WebAssembly,
///   run in a shared worker and stored in the browser's IndexedDB.
///
/// Both files expose the same two functions, so the rest of the app does not
/// know or care which one it got. The web package is only ever imported by the
/// web file, so a phone build never includes it.
///
/// sqflite initialises its global `databaseFactory` only on Android, iOS and
/// macOS. Anywhere else, using that global throws "databaseFactory not
/// initialized". That is why [platformDatabaseFactory] exists: the database is
/// opened with an explicitly chosen factory, never the global.
library;

export 'database_platform_native.dart'
    if (dart.library.js_interop) 'database_platform_web.dart';
