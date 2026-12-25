import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:divvy/data/repositories/browser_receipt_storage.dart';
import 'package:divvy/features/bills/domain/receipt_storage.dart';
import 'package:divvy/features/receipt_scanning/presentation/receipt_image.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idb_shim/idb_client_memory.dart';

import '../support/flow_helpers.dart';

/// The one image provider every stored receipt goes through, on both platforms.
void main() {
  late BrowserReceiptStorage storage;
  late Uint8List jpeg;

  setUp(() {
    storage = BrowserReceiptStorage(newIdbFactoryMemory());
    jpeg = File(receiptPhoto).readAsBytesSync();
  });

  /// Resolves [provider] and returns the decoded size, off the fake clock so
  /// the real codec can finish.
  Future<ui.Image> decode(WidgetTester tester, ImageProvider provider) async {
    return (await tester.runAsync(() async {
      final completer = Completer<ui.Image>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          completer.complete(info.image.clone());
          stream.removeListener(listener);
        },
        onError: (e, s) {
          completer.completeError(e, s);
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      return completer.future.timeout(const Duration(seconds: 10));
    }))!;
  }

  testWidgets('decodes a stored receipt from its bytes', (tester) async {
    final key = await tester.runAsync(
      () => storage.save(
        photo: ReceiptPhoto(path: 'blob:x', bytes: jpeg),
        billId: 'b1',
      ),
    );

    final image = await decode(tester, StoredReceiptProvider(storage, key!));

    expect(image.width, greaterThan(0));
    expect(image.height, greaterThan(0));
  });

  testWidgets('a thumbnail is decoded at thumbnail size, not full size', (
    tester,
  ) async {
    final key = await tester.runAsync(
      () => storage.save(
        photo: ReceiptPhoto(path: 'blob:x', bytes: jpeg),
        billId: 'b1',
      ),
    );
    final provider = StoredReceiptProvider(storage, key!);

    final full = await decode(tester, provider);
    final thumb = await decode(tester, ResizeImage(provider, width: 132));

    // Measured, not assumed: the thumbnail is 132 px wide and the same
    // proportions, while the full image is much larger.
    expect(thumb.width, 132);
    expect(full.width, greaterThan(thumb.width));
    expect(thumb.height / thumb.width, closeTo(full.height / full.width, 0.02));
  });

  /// Resolves [provider] expecting it to fail, and returns what it failed with.
  /// The error is caught where it happens, in the real-async zone, so the test
  /// framework does not also see it as an uncaught exception.
  Future<Object?> failure(WidgetTester tester, ImageProvider provider) async {
    return tester.runAsync(() async {
      final completer = Completer<Object?>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late ImageStreamListener listener;
      listener = ImageStreamListener(
        (info, _) {
          completer.complete(null);
          stream.removeListener(listener);
        },
        onError: (e, s) {
          completer.complete(e);
          stream.removeListener(listener);
        },
      );
      stream.addListener(listener);
      return completer.future.timeout(const Duration(seconds: 10));
    });
  }

  testWidgets('a receipt that is not there is an error, not a hang', (
    tester,
  ) async {
    final error = await failure(
      tester,
      StoredReceiptProvider(storage, 'receipts/gone.jpg'),
    );
    expect(error, isA<StateError>());
  });

  testWidgets('bytes that are not an image are an error, not a crash', (
    tester,
  ) async {
    final key = await tester.runAsync(
      () => storage.save(
        photo: ReceiptPhoto(
          path: 'blob:x',
          bytes: Uint8List.fromList([1, 2, 3, 4]),
        ),
        billId: 'bad',
      ),
    );

    final error = await failure(tester, StoredReceiptProvider(storage, key!));
    expect(error, isNotNull);
  });

  test('the cache key is the storage and the path', () {
    final other = BrowserReceiptStorage(newIdbFactoryMemory());
    expect(
      StoredReceiptProvider(storage, 'receipts/a.jpg'),
      StoredReceiptProvider(storage, 'receipts/a.jpg'),
    );
    expect(
      StoredReceiptProvider(storage, 'receipts/a.jpg'),
      isNot(StoredReceiptProvider(storage, 'receipts/b.jpg')),
    );
    expect(
      StoredReceiptProvider(storage, 'receipts/a.jpg'),
      isNot(StoredReceiptProvider(other, 'receipts/a.jpg')),
    );
    expect(
      StoredReceiptProvider(storage, 'receipts/a.jpg').hashCode,
      StoredReceiptProvider(storage, 'receipts/a.jpg').hashCode,
    );
  });

  test('a draft photo with bytes never touches the filesystem', () {
    // With bytes, the provider is built from memory: no dart:io, no path.
    final provider = draftPhotoProvider(
      path: 'blob:http://localhost:5000/abc',
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    expect(provider, isA<MemoryImage>());
  });
}
