import 'package:divvy/features/bills/application/bill_draft_notifier.dart';
import 'package:divvy/features/receipt_scanning/application/scan_notifier.dart';
import 'package:divvy/features/receipt_scanning/data/unavailable_text_recognizer.dart';
import 'package:divvy/features/receipt_scanning/domain/text_recognizer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_container.dart';
import '../../support/receipt_fixtures.dart';

/// Where nothing can read a receipt (the browser, which has no Google ML Kit):
/// the app says so and the bill is entered by hand. It never pretends to read.
void main() {
  test(
    'the browser recogniser reports itself unavailable and reads nothing',
    () {
      const recognizer = UnavailableTextRecognizer();
      expect(recognizer.isAvailable, isFalse);
      expect(
        () => recognizer.recognize('blob:abc'),
        throwsA(isA<TextRecognitionException>()),
      );
    },
  );

  test('an unavailable recogniser is never asked to read', () async {
    final app = await makeApp(
      recognizer: FakeTextRecognizer(
        result: layout(spiceTable),
        available: false,
      ),
    );

    await app.container.read(scanProvider.notifier).scan('blob:abc');

    expect(app.container.read(scanProvider), isA<ScanUnavailable>());
    expect(app.recognizer.requested, isEmpty);
  });

  test(
    'and nothing is invented: the draft is left exactly as it was',
    () async {
      final app = await makeApp(
        recognizer: FakeTextRecognizer(
          result: layout(spiceTable),
          available: false,
        ),
      );
      final notifier = app.container.read(billDraftProvider.notifier);
      notifier.setMerchant('Typed by hand');
      final before = app.container.read(billDraftProvider);

      await app.container.read(scanProvider.notifier).scan('blob:abc');

      final after = app.container.read(billDraftProvider);
      expect(after.merchant, 'Typed by hand');
      expect(after.items, before.items);
      expect(after.adjustments, before.adjustments);
      expect(after.ocrText, isNull);
    },
  );

  test('an available recogniser is unaffected', () async {
    final app = await makeApp(
      recognizer: FakeTextRecognizer(result: layout(spiceTable)),
    );
    await app.container.read(scanProvider.notifier).scan('/tmp/r.jpg');
    expect(app.container.read(scanProvider), isA<ScanDone>());
  });
}
