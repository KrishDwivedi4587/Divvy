import 'dart:typed_data';

import 'package:divvy/data/repositories/browser_receipt_storage.dart';
import 'package:divvy/data/repositories/sqlite_bill_repository.dart';
import 'package:divvy/features/bills/application/bill_service.dart';
import 'package:divvy/features/bills/domain/receipt_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';

import '../support/draft_builders.dart';
import '../support/test_database.dart';

/// The browser's receipt storage, run against idb_shim's in-memory IndexedDB.
///
/// This proves the storage logic (keys, safety, limits, deleting). It does not
/// prove the real browser factory: that is exercised by hand in Chrome.
void main() {
  late BrowserReceiptStorage storage;

  setUp(() => storage = BrowserReceiptStorage(newIdbFactoryMemory()));

  Uint8List bytes(List<int> v) => Uint8List.fromList(v);
  ReceiptPhoto photo(List<int> v) =>
      ReceiptPhoto(path: 'blob:http://localhost:5000/abc', bytes: bytes(v));

  test('keeps a photo and gives it back byte for byte', () async {
    final key = await storage.save(photo: photo([9, 8, 7, 6]), billId: 'b1');

    expect(key, 'receipts/b1.jpg');
    expect(await storage.read(key), [9, 8, 7, 6]);
  });

  test(
    'uses the same relative path as the phone, whatever the source',
    () async {
      // The database stores this string, so it must mean the same on every
      // platform: nothing browser-specific (a blob URL) may leak into it.
      final key = await storage.save(
        photo: ReceiptPhoto(path: 'blob:x/y.png', bytes: bytes([1])),
        billId: 'b2',
      );
      expect(isSafeReceiptPath(key), isTrue);
      expect(key, isNot(contains('blob')));
    },
  );

  test('a photo is still there after the storage is opened again', () async {
    // The same factory stands in for the browser: a refresh opens a new
    // database connection on the same IndexedDB data.
    final factory = newIdbFactoryMemory();
    final key = await BrowserReceiptStorage(factory)
        .save(photo: photo([1, 2, 3]), billId: 'b');

    final reopened = BrowserReceiptStorage(factory);
    expect(await reopened.read(key), [1, 2, 3]);
  });

  test('saving again for the same bill replaces the photo', () async {
    await storage.save(photo: photo([1]), billId: 'b');
    final key = await storage.save(photo: photo([2, 2]), billId: 'b');
    expect(await storage.read(key), [2, 2]);
  });

  test('reading a photo that is not there is null, not an error', () async {
    expect(await storage.read('receipts/missing.jpg'), isNull);
  });

  group('refuses to store what it cannot show', () {
    test('a photo with no bytes (there is no file to fall back on)', () async {
      await expectLater(
        storage.save(
          photo: const ReceiptPhoto(path: 'blob:abc'),
          billId: 'b',
        ),
        throwsA(isA<ReceiptStorageException>()),
      );
    });

    test('an empty photo', () async {
      await expectLater(
        storage.save(photo: photo(const []), billId: 'b'),
        throwsA(isA<ReceiptStorageException>()),
      );
    });

    test('a photo larger than the limit', () async {
      final huge = Uint8List(BrowserReceiptStorage.maxPhotoBytes + 1);
      await expectLater(
        storage.save(
          photo: ReceiptPhoto(path: 'blob:abc', bytes: huge),
          billId: 'b',
        ),
        throwsA(
          isA<ReceiptStorageException>().having(
            (e) => e.message,
            'message',
            contains('too large'),
          ),
        ),
      );
      expect(await storage.read('receipts/b.jpg'), isNull);
    });

    test('one at exactly the limit is fine', () async {
      final atLimit = Uint8List(BrowserReceiptStorage.maxPhotoBytes);
      final key = await storage.save(
        photo: ReceiptPhoto(path: 'blob:abc', bytes: atLimit),
        billId: 'b',
      );
      expect((await storage.read(key))!.length, atLimit.length);
    });
  });

  group('refuses unsafe paths', () {
    const unsafe = [
      '',
      '/etc/passwd',
      'C:/Windows/win.ini',
      '..\\outside.jpg',
      '../outside.jpg',
      'receipts/../../outside.jpg',
      'other/bill.jpg',
      'receipts//bill.jpg',
      'receipts',
    ];
    for (final path in unsafe) {
      test('"$path"', () async {
        await storage.save(photo: photo([1]), billId: 'real');
        expect(await storage.read(path), isNull);
        expect(await storage.delete(path), isFalse);
        expect(await storage.read('receipts/real.jpg'), [1]);
      });
    }
  });

  test('deletes a photo, and deleting twice is harmless', () async {
    final key = await storage.save(photo: photo([1]), billId: 'b');
    expect(await storage.delete(key), isTrue);
    expect(await storage.read(key), isNull);
    expect(await storage.delete(key), isFalse);
  });

  test('deleteAll removes every photo, and is fine when empty', () async {
    final a = await storage.save(photo: photo([1]), billId: 'a');
    final b = await storage.save(photo: photo([2]), billId: 'b');
    await storage.deleteAll();
    expect(await storage.read(a), isNull);
    expect(await storage.read(b), isNull);
    await storage.deleteAll();
  });

  group('with the real bill service and database', () {
    test(
      'a bill with a photo keeps the photo and a relative reference',
      () async {
        final app = await openTestDatabase();
        addTearDown(app.close);
        final service = BillService(
          bills: SqliteBillRepository(app.db),
          storage: storage,
          clock: fixedClock(now),
          newId: sequentialIds('bill'),
        );

        final record = await service.save(
          goldenDraft().copyWith(
            imagePath: 'blob:http://localhost:5000/abc',
            imageBytes: bytes([5, 4, 3]),
          ),
        );

        expect(record.receiptPath, 'receipts/bill-1.jpg');
        final back = await SqliteBillRepository(app.db).byId(record.id);
        expect(back!.receiptPath, 'receipts/bill-1.jpg');
        expect(await storage.read(back.receiptPath!), [5, 4, 3]);
      },
    );

    test('a bill with no photo saves without touching the storage', () async {
      final app = await openTestDatabase();
      addTearDown(app.close);
      final service = BillService(
        bills: SqliteBillRepository(app.db),
        storage: storage,
        clock: fixedClock(now),
        newId: sequentialIds('bill'),
      );

      final record = await service.save(goldenDraft());

      expect(record.receiptPath, isNull);
      expect(await app.db.query('bills'), hasLength(1));
    });

    test(
      'a photo the browser cannot keep fails the save and writes nothing',
      () async {
        final app = await openTestDatabase();
        addTearDown(app.close);
        final service = BillService(
          bills: SqliteBillRepository(app.db),
          storage: storage,
          clock: fixedClock(now),
          newId: sequentialIds('bill'),
        );

        await expectLater(
          service.save(goldenDraft().copyWith(imagePath: 'blob:abc')),
          throwsA(isA<ReceiptStorageException>()),
        );

        expect(await app.db.query('bills'), isEmpty);
        expect(await app.db.query('bill_items'), isEmpty);
      },
    );

    test('deleting the bill deletes its photo', () async {
      final app = await openTestDatabase();
      addTearDown(app.close);
      final service = BillService(
        bills: SqliteBillRepository(app.db),
        storage: storage,
        clock: fixedClock(now),
        newId: sequentialIds('bill'),
      );
      final record = await service.save(
        goldenDraft().copyWith(imagePath: 'blob:abc', imageBytes: bytes([1])),
      );

      await service.delete(record.id);

      expect(await storage.read(record.receiptPath!), isNull);
    });
  });
}
