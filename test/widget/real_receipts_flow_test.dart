import 'package:divvy/features/bills/application/bill_draft_notifier.dart';
import 'package:divvy/features/receipt_scanning/domain/receipt_photo_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app_container.dart';
import '../support/flow_helpers.dart';
import '../support/pump_app.dart';
import '../support/real_receipt_fixtures.dart';

/// What a person sees after photographing the two real receipts that exposed the
/// parser bugs: a review that matches the paper, with no "total does not match".
void main() {
  Future<TestApp> read(WidgetTester tester, String fixture) async {
    final app = await appWith(
      tester,
      camera: PhotoPicked(receiptPhoto, PhotoSource.camera),
      recognizer: FakeTextRecognizer(result: loadRecognized(fixture)),
    );
    await openNewBill(tester, app);
    await tester.tap(find.text('Take photo'));
    await waitForText(tester, 'Review');
    await settle(tester);
    return app;
  }

  testWidgets('The Mad House Cafe: every item, and the total matches', (
    tester,
  ) async {
    final app = await read(tester, 'mad_house_cafe');

    final draft = app.container.read(billDraftProvider);
    expect(draft.items.map((i) => i.name), [
      'Monster Burger (Pork)',
      'Extra: Grilled Chicken',
      'Extra: Sourdough',
      'Hashbrowns',
      'Coke Can',
      'Extra: Smoked Chill Sauce',
    ]);
    expect(draft.itemsSubtotal.value, 188000);
    expect(draft.reviewTotals().grand.value, 189000);
    expect(draft.statedTotal!.value, 189000);

    // The warnings that were here before the fix are gone...
    expect(find.text('Total does not match'), findsNothing);
    expect(find.textContaining("don't add up to the subtotal"), findsNothing);
    // ...and the one that is left is honest: 08/11 really could be either way.
    expect(find.textContaining('day/month or month/day'), findsOneWidget);
    await screenshot(tester, 'real_mad_house_cafe');
  });

  testWidgets('Pari the Space: two items, no invented third, total matches', (
    tester,
  ) async {
    final app = await read(tester, 'pari_the_space');

    final draft = app.container.read(billDraftProvider);
    expect(draft.items.map((i) => i.name), [
      'Iced Americano',
      'Burnt Basque Cheesecake',
    ]);
    expect(draft.itemsSubtotal.value, 47000);
    expect(draft.reviewTotals().grand.value, 49400);
    expect(draft.statedTotal!.value, 49400);

    expect(find.text('Total does not match'), findsNothing);
    expect(find.text('Total Qty: 2'), findsNothing);
    await screenshot(tester, 'real_pari_the_space');
  });
}
