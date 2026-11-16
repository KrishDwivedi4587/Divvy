import 'package:sqflite/sqflite.dart' show DatabaseFactory;
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;

/// The browser implementation: SQLite compiled to WebAssembly, running in a
/// shared worker and persisted in IndexedDB.
///
/// It needs two files served next to `index.html`, which live in `web/`:
/// `sqlite3.wasm` and `sqflite_sw.js`. They are produced by
/// `dart run sqflite_common_ffi_web:setup` (see docs/WEB.md).
DatabaseFactory platformDatabaseFactory() => databaseFactoryFfiWeb;

/// The database's name in IndexedDB. There is no folder on the web, so this is
/// a name, not a path.
Future<String> defaultDatabasePath() async => 'divvy.db';
