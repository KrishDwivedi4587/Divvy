import 'package:divvy/features/receipt_scanning/domain/parsed_receipt.dart';
import 'package:divvy/features/receipt_scanning/domain/receipt_parser.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/parse_helpers.dart';
import '../../support/real_receipt_fixtures.dart';

/// Two real receipts, photographed on a phone and read by Google ML Kit on an
/// Android emulator. The fixtures are exactly what the recogniser returned: each
/// line's text and its four corners, so these tests exercise the parser on the
/// geometry a real photo produces, not on tidy synthetic rows.
///
/// They exist because the first real receipts the parser ever saw exposed bugs
/// that synthetic layouts had hidden.
ParsedReceipt parseFixture(String name) =>
    const ReceiptParser().parse(loadRecognized(name), now: parserNow);

void main() {
  group('The Mad House Cafe', () {
    late ParsedReceipt r;
    setUpAll(() => r = parseFixture('mad_house_cafe'));

    test('reads the merchant and the date', () {
      expect(r.merchant, 'The Mad House Cafe');
      expect(r.date, DateTime(2026, 11, 8));
    });

    test(
      'keeps the burger whose unit price and total are printed run together',
      () {
        // The receipt prints "2  590.001180.00": 2 x 590.00 = 1,180.00.
        final burger = r.items.firstWhere(
          (i) => i.name.contains('Monster Burger'),
        );
        expect(burger.quantity, 2);
        expect(burger.lineTotal.value, 118000);
        expect(burger.unitPrice.value, 59000);
      },
    );

    test('flags the line it had to pull apart, because it is a guess', () {
      final burger = r.items.firstWhere(
        (i) => i.name.contains('Monster Burger'),
      );
      expect(burger.confidence, lessThan(0.7));
    });

    test('joins the wrapped name "(Pork)" to the burger', () {
      expect(r.items.map((i) => i.name), contains('Monster Burger (Pork)'));
    });

    test('reads 3 x 66.67 = 200.00 as a quantity of 3, despite rounding', () {
      final coke = r.items.firstWhere((i) => i.name.startsWith('Coke Can'));
      expect(coke.name, 'Coke Can');
      expect(coke.quantity, 3);
      expect(coke.lineTotal.value, 20000);
    });

    test('names each "Extra" by what the line under it says', () {
      expect(
        r.items.map((i) => i.name),
        containsAll([
          'Extra: Grilled Chicken',
          'Extra: Sourdough',
          'Extra: Smoked Chill Sauce',
        ]),
      );
    });

    test('has all six items and no invented ones', () {
      expect(itemSummary(r), [
        ('Monster Burger (Pork)', 2, 118000),
        ('Extra: Grilled Chicken', 1, 20000),
        ('Extra: Sourdough', 1, 10000),
        ('Hashbrowns', 1, 16000),
        ('Coke Can', 3, 20000),
        ('Extra: Smoked Chill Sauce', 1, 4000),
      ]);
    });

    test(
      'items add up to the printed subtotal, charges to the printed total',
      () {
        expect(r.subtotal!.value, 188000);
        expect(r.itemsSum.value, 188000);
        expect(chargeSummary(r), [('tax', 500), ('tax', 500)]);
        expect(r.total!.value, 189000);
        expect(r.itemsSum + r.chargesSum, r.total);
      },
    );

    test('warns only about the genuinely ambiguous date', () {
      expect(r.warnings, [ParseWarning.dateAmbiguous]);
    });
  });

  group('Pari the Space', () {
    late ParsedReceipt r;
    setUpAll(() => r = parseFixture('pari_the_space'));

    test('reads the merchant and the date', () {
      expect(r.merchant, 'Pari the Space-657');
      expect(r.date, DateTime(2026, 11, 8));
    });

    test('does not count the subtotal as an item', () {
      expect(r.items.map((i) => i.name), isNot(contains('Total Qty: 2')));
      expect(r.items, hasLength(2));
    });

    test('joins the wrapped name "Cheesecake" to its item', () {
      expect(itemSummary(r), [
        ('Iced Americano', 1, 17000),
        ('Burnt Basque Cheesecake', 1, 30000),
      ]);
    });

    test('takes the 470.00 beside "Total Qty" as the subtotal', () {
      expect(r.subtotal!.value, 47000);
      expect(r.itemsSum.value, 47000);
    });

    test('reads the two GSTs and the round-off, and the printed total', () {
      expect(chargeSummary(r), [('tax', 1175), ('tax', 1175), ('other', 50)]);
      expect(r.total!.value, 49400);
      expect(r.itemsSum + r.chargesSum, r.total);
    });

    test('warns only about the genuinely ambiguous date', () {
      expect(r.warnings, [ParseWarning.dateAmbiguous]);
    });
  });
}
