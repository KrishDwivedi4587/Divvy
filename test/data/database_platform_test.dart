import 'dart:io';

import 'package:divvy/data/database/app_database.dart';
import 'package:divvy/data/database/database_platform.dart';
import 'package:divvy/data/repositories/sqlite_bill_repository.dart';
import 'package:divvy/data/repositories/unsupported_receipt_storage.dart';
import 'package:divvy/features/bills/application/bill_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/draft_builders.dart';
import '../support/test_database.dart';

/// How the app chooses its SQLite implementation.
///
/// These run on the development machine's VM, where they can show that the
/// phone code path is unchanged: it still uses sqflite's global factory, which
/// the sqflite plugin initialises on iOS and Android. The browser path is
/// exercised in Chrome, in `test/web/web_database_test.dart`. A VM test cannot
/// vouch for either platform's real behaviour.
void main() {
  tearDown(() => databaseFactory = null);

  group('the phone path (conditional import resolves to the native file)', () {
    test(
      'without an initialised sqflite factory it fails as it always did',
      () {
        // The error seen when the global factory was used on the web: sqflite
        // only initialises it on Android, iOS and macOS.
        databaseFactory = null;
        expect(
          platformDatabaseFactory,
          throwsA(
            isA<StateError>().having(
              (e) => e.message,
              'message',
              contains('databaseFactory not initialized'),
            ),
          ),
        );
      },
    );

    test('it is sqflite\'s own global factory, untouched', () {
      databaseFactory = databaseFactoryFfi;
      expect(platformDatabaseFactory(), same(databaseFactory));
    });

    test('the default location is divvy.db in the databases folder', () async {
      databaseFactory = databaseFactoryFfi;
      final path = await AppDatabase.defaultPath();
      expect(p.basename(path), 'divvy.db');
      expect(
        p.dirname(path),
        await databaseFactory.getDatabasesPath(),
        reason: 'the same folder sqflite uses, as before',
      );
    });

    test(
      'AppDatabase.open with no factory uses it, and builds the schema',
      () async {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;

        final app = await AppDatabase.open(
          path: inMemoryDatabasePath,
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
        final people = await app.db.query('people');
        expect(people.single['is_self'], 1);
      },
    );

    test(
      'an explicit factory still wins (how every other test runs)',
      () async {
        // The global is deliberately not set: opening must not touch it.
        databaseFactory = null;
        final app = await openTestDatabase();
        addTearDown(app.close);
        expect((await app.db.query('people')), hasLength(1));
      },
    );
  });

  group('nothing else reaches for the global factory', () {
    final libFiles = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    String rel(File f) => p.posix.joinAll(p.split(f.path));

    /// The file's code without comment lines, so a sentence explaining the
    /// problem is not mistaken for using it.
    String code(File f) => f
        .readAsLinesSync()
        .where((line) => !line.trimLeft().startsWith('//'))
        .join('\n');

    test('only the native platform file uses the global sqflite factory', () {
      final offenders = [
        for (final f in libFiles)
          if (!rel(f).endsWith('database_platform_native.dart') &&
              RegExp(r'\b(databaseFactory|getDatabasesPath)\b')
                  .hasMatch(code(f)))
            rel(f),
      ];
      expect(offenders, isEmpty);
    });

    test('the web package is imported by the web file alone', () {
      final importers = [
        for (final f in libFiles)
          if (RegExp(r"import\s+'package:sqflite_common_ffi_web/")
              .hasMatch(code(f)))
            rel(f),
      ];
      expect(importers, ['lib/data/database/database_platform_web.dart']);
    });

    test('the platform choice is a compile-time conditional import', () {
      final source = File('lib/data/database/database_platform.dart')
          .readAsStringSync();
      expect(source, contains("export 'database_platform_native.dart'"));
      expect(
        source,
        contains("if (dart.library.js_interop) 'database_platform_web.dart'"),
      );
    });
  });

  group('web builds have no folder for receipt photos', () {
    test('saving a photo says so instead of pretending', () {
      expect(
        () => const UnsupportedReceiptStorage().save(
          sourcePath: 'blob:http://localhost/abc',
          billId: 'b1',
        ),
        throwsA(isA<UnsupportedError>()),
      );
    });

    test('there is nothing to read or delete', () async {
      const storage = UnsupportedReceiptStorage();
      expect(await storage.resolve('receipts/b1.jpg'), isNull);
      expect(await storage.delete('receipts/b1.jpg'), isFalse);
      await storage.deleteAll();
    });

    test('a bill entered by hand still saves, to the real schema', () async {
      final app = await openTestDatabase();
      addTearDown(app.close);
      final service = BillService(
        bills: SqliteBillRepository(app.db),
        storage: const UnsupportedReceiptStorage(),
        clock: fixedClock(now),
        newId: sequentialIds('bill'),
      );

      final record = await service.save(goldenDraft());

      final rows = await app.db.query('bills');
      expect(rows.single['id'], record.id);
      expect(rows.single['receipt_path'], isNull);
      expect(await app.db.query('bill_participants'), hasLength(3));
    });

    test('a bill with a photo fails cleanly and leaves no rows', () async {
      final app = await openTestDatabase();
      addTearDown(app.close);
      final service = BillService(
        bills: SqliteBillRepository(app.db),
        storage: const UnsupportedReceiptStorage(),
        clock: fixedClock(now),
        newId: sequentialIds('bill'),
      );

      await expectLater(
        service.save(goldenDraft().copyWith(imagePath: 'blob:abc')),
        throwsA(isA<UnsupportedError>()),
      );

      expect(await app.db.query('bills'), isEmpty);
      expect(await app.db.query('bill_items'), isEmpty);
    });
  });
}
