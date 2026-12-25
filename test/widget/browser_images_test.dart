import 'dart:io';
import 'dart:typed_data';

import 'package:divvy/data/repositories/browser_receipt_storage.dart';
import 'package:divvy/features/bills/application/bill_draft_notifier.dart';
import 'package:divvy/features/receipt_scanning/domain/receipt_photo_source.dart';
import 'package:divvy/shared/providers/app_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';

import '../support/app_container.dart';
import '../support/flow_helpers.dart';
import '../support/pump_app.dart';

/// The browser's whole image path, end to end: a photo that exists only as
/// bytes (no file anywhere), a recogniser that cannot read, and receipts kept in
/// IndexedDB. The browser factory itself is stood in for by idb_shim's memory
/// one, so this proves the app's logic, not Chrome's IndexedDB: that is checked
/// by hand in Chrome.
void main() {
  late Uint8List jpeg;
  setUp(() => jpeg = File(receiptPhoto).readAsBytesSync());

  /// The photo as a browser's picker returns it: a label and the bytes.
  PhotoPicked browserPhoto(Uint8List bytes) => PhotoPicked(
    'blob:http://localhost:5000/6f0c',
    PhotoSource.gallery,
    bytes: bytes,
  );

  Future<TestApp> browserApp(
    WidgetTester tester, {
    required Uint8List photo,
    required IdbFactory factory,
    String? dbPath,
    Directory? root,
  }) async {
    return (await tester.runAsync(
      () => makeApp(
        databasePath: dbPath,
        root: root,
        photos: FakePhotoSource(gallery: browserPhoto(photo)),
        recognizer: FakeTextRecognizer(available: false),
        storage: BrowserReceiptStorage(factory),
      ),
    ))!;
  }

  /// Waits until at least [count] images on screen have really been decoded.
  Future<void> decoded(WidgetTester tester, {int count = 1}) async {
    int ready() => find
        .byType(RawImage)
        .evaluate()
        .where((e) => (e.renderObject! as RenderImage).image != null)
        .length;
    await waitUntil(tester, () => ready() >= count);
    await tester.pump(const Duration(milliseconds: 100));
    expect(ready(), greaterThanOrEqualTo(count));
  }

  testWidgets(
    'photo bytes to saved bill, shown everywhere, kept after a refresh',
    (tester) async {
      final dir = Directory.systemTemp.createTempSync('divvy_web_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final dbPath = '${dir.path}/divvy.db';
      final idb = newIdbFactoryMemory();
      final app = await browserApp(
        tester,
        photo: jpeg,
        factory: idb,
        dbPath: dbPath,
        root: dir,
      );
      await openNewBill(tester, app);

      // 1. Choose a photo. It is shown from its bytes: no file, no Image.file.
      await tester.tap(find.text('Upload from gallery'));
      await settle(tester);
      expect(find.text('Check the photo'), findsOneWidget);
      await decoded(tester);
      expect(
        app.container.read(billDraftProvider).imageBytes,
        jpeg,
        reason: 'the draft holds the photo itself, as there is no file',
      );
      await screenshot(tester, 'web_preview');

      // 2. Nothing reads it, and it says so rather than pretending.
      expect(find.text('Read receipt'), findsNothing);
      expect(
        find.textContaining('cannot be read in the browser'),
        findsOneWidget,
      );
      expect(app.recognizer.requested, isEmpty);

      // 3. Continue to the review: the photo is there, with an honest notice.
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await settle(tester);
      expect(find.text('Receipts are not read here'), findsOneWidget);
      expect(find.text('Receipt photo'), findsOneWidget);
      await decoded(tester);
      await screenshot(tester, 'web_review');

      // 4. Enter the bill by hand, and finish it.
      await addItemByHand(tester, name: 'Web Thali', price: '500');
      await tapFooter(tester, 'Continue');
      await addPersonByTyping(tester, 'Aarav');
      await tapFooter(tester, 'Continue');
      await tester.tap(find.text('Equally'));
      await settle(tester);
      await tapFooter(tester, 'See summary');
      await decoded(tester); // the photo strip on the summary too
      await tester.tap(find.widgetWithText(FilledButton, 'Save bill'));
      await waitForText(tester, 'WHO OWES WHAT');

      // 5. The saved bill points at the stored photo by a relative path, and the
      //    photo itself is in storage, byte for byte.
      final record = await tester.runAsync(
        () async =>
            (await app.container.read(billRepositoryProvider).list()).single,
      );
      expect(record!.receiptPath, 'receipts/${record.id}.jpg');
      final stored = await tester.runAsync(
        () => BrowserReceiptStorage(idb).read(record.receiptPath!),
      );
      expect(stored, jpeg);

      // 6. The bill's detail shows the receipt, read back from storage.
      expect(find.text('RECEIPT'), findsOneWidget);
      await decoded(tester);
      expect(find.text("Couldn't show this photo"), findsNothing);
      await screenshot(tester, 'web_detail');

      // ---- "refresh": new app, same database and same IndexedDB ------------
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(app.db.close);
      app.container.dispose();

      final again = await browserApp(
        tester,
        photo: jpeg,
        factory: idb,
        dbPath: dbPath,
        root: dir,
      );
      await pumpApp(tester, again, location: '/history');
      await waitForText(tester, '₹500.00');

      // 7. The list shows the receipt as a thumbnail, from storage.
      await decoded(tester);
      expect(find.byIcon(Icons.broken_image_outlined), findsNothing);
      await screenshot(tester, 'web_history');

      // 8. And the bill still opens with its receipt.
      await tester.tap(find.text('₹500.00').first);
      await waitForText(tester, 'WHO OWES WHAT');
      await decoded(tester);
      expect(find.text("Couldn't show this photo"), findsNothing);
    },
  );

  testWidgets(
    'a photo that is not an image is explained, and the bill goes on',
    (tester) async {
      final app = await browserApp(
        tester,
        photo: Uint8List.fromList([1, 2, 3, 4, 5]),
        factory: newIdbFactoryMemory(),
      );
      await openNewBill(tester, app);

      await tester.tap(find.text('Upload from gallery'));
      await waitForText(tester, "Couldn't show this photo");

      // Not stuck: the way on to entering the bill by hand still works.
      expect(find.widgetWithText(FilledButton, 'Continue'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Continue'));
      await settle(tester);
      expect(find.text('Receipts are not read here'), findsOneWidget);
      expect(find.text('Add item'), findsOneWidget);
    },
  );

  testWidgets('a bill saved without a photo works the same in a browser', (
    tester,
  ) async {
    final app = await browserApp(
      tester,
      photo: jpeg,
      factory: newIdbFactoryMemory(),
    );
    await openNewBill(tester, app);
    await tester.tap(find.text('Enter details manually'));
    await settle(tester);
    await addItemByHand(tester, name: 'Tea', price: '60');
    await tapFooter(tester, 'Continue');
    await addPersonByTyping(tester, 'Aarav');
    await tapFooter(tester, 'Continue');
    await tester.tap(find.text('Equally'));
    await settle(tester);
    await tapFooter(tester, 'See summary');
    await tester.tap(find.widgetWithText(FilledButton, 'Save bill'));
    await waitForText(tester, 'WHO OWES WHAT');

    expect(find.text('RECEIPT'), findsNothing);
    expect(find.text('Bill saved'), findsOneWidget);
  });

  testWidgets('the first screen does not promise reading where there is none', (
    tester,
  ) async {
    final app = await browserApp(
      tester,
      photo: jpeg,
      factory: newIdbFactoryMemory(),
    );
    await openNewBill(tester, app);

    expect(find.textContaining('Divvy reads the items'), findsNothing);
    expect(
      find.textContaining('cannot be read in the browser'),
      findsOneWidget,
    );
    // The way in is still there, and so is manual entry.
    expect(find.text('Upload from gallery'), findsOneWidget);
    expect(find.text('Enter details manually'), findsOneWidget);
  });
}
