@TestOn('browser')
library;

import 'package:divvy/data/database/app_database.dart';
import 'package:divvy/core/utils/ids.dart';
import 'package:divvy/data/database/database_platform.dart';
import 'package:divvy/data/repositories/sqlite_bill_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;

import '../support/draft_builders.dart';

// Local copies of two helpers from test/support/test_database.dart, which
// imports dart:io and the FFI driver and so cannot be compiled for a browser.
IdGenerator sequentialIds() {
  var n = 0;
  return () => 'id-${++n}';
}

Clock fixedClock() =>
    () => DateTime.utc(2026, 11, 5, 9, 30);

/// Runs only in a browser: `flutter test --platform chrome test/web`.
///
/// The plain `flutter test` skips it. It opens the app's real database through
/// the web factory (SQLite as WebAssembly, in a worker, stored in IndexedDB),
/// so it needs `sqlite3.wasm` and `sqflite_sw.js` from `web/` (docs/WEB.md).
void main() {
  test('the browser build resolves to the web factory, not sqflite\'s', () {
    // The failure this guards against: using sqflite's global factory, which
    // is never initialised in a browser.
    expect(platformDatabaseFactory(), same(databaseFactoryFfiWeb));
    expect(defaultDatabasePath(), completion('divvy.db'));
  });

  test('the real schema opens and seeds the account holder', () async {
    final app = await AppDatabase.open(
      path: 'divvy_test_schema.db',
      newId: sequentialIds(),
      clock: fixedClock(),
    );
    addTearDown(app.close);

    final tables = (await app.db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    )).map((r) => r['name']).toSet();
    expect(
      tables,
      containsAll([
        'people',
        'bills',
        'bill_participants',
        'bill_items',
        'item_allocations',
        'bill_adjustments',
        'settings',
      ]),
    );
    expect(
      (await app.db.rawQuery('PRAGMA foreign_keys')).single['foreign_keys'],
      1,
    );
    expect((await app.db.query('people')).single['is_self'], 1);
  });

  test(
    'a whole bill is written and read back through the repository',
    () async {
      final app = await AppDatabase.open(
        path: 'divvy_test_bill.db',
        newId: sequentialIds(),
        clock: fixedClock(),
      );
      addTearDown(app.close);
      final bills = SqliteBillRepository(app.db);

      await bills.save(goldenDraft().toRecord(id: 'bill-1', now: now));

      final back = await bills.byId('bill-1');
      expect(back, isNotNull);
      expect(back!.participants, hasLength(3));
      expect(back.grandTotal.value, 102533);
      expect((await bills.list()).single.id, 'bill-1');
    },
  );

  test('a failed save leaves no partial rows (transactions work)', () async {
    final app = await AppDatabase.open(
      path: 'divvy_test_rollback.db',
      newId: sequentialIds(),
      clock: fixedClock(),
    );
    addTearDown(app.close);
    final bills = SqliteBillRepository(app.db);
    final record = goldenDraft().toRecord(id: 'bill-1', now: now);

    await bills.save(record);
    // The same id again violates the primary key part-way through the write.
    await expectLater(bills.save(record), throwsA(anything));

    expect(await app.db.query('bills'), hasLength(1));
    expect(await app.db.query('bill_items'), hasLength(record.items.length));
  });
}
