import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' as sqflite;

/// The phone implementation: sqflite's own factory, unchanged.
///
/// This is the same global factory and the same database folder the app used
/// before the web build existed, so a phone behaves exactly as it did.
sqflite.DatabaseFactory platformDatabaseFactory() => sqflite.databaseFactory;

/// Where the database file lives on a device.
Future<String> defaultDatabasePath() async =>
    p.join(await sqflite.getDatabasesPath(), 'divvy.db');
