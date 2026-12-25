import 'package:divvy/features/receipt_scanning/domain/amount_reading.dart';
import 'package:divvy/features/receipt_scanning/domain/receipt_keywords.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/parse_helpers.dart';

/// The individual rules behind the two real receipts (see
/// real_receipts_test.dart), each on a few lines of text, including the cases
/// where a rule must NOT fire: gluing the wrong text onto an item is worse than
/// leaving a name short.
void main() {
  group('two amounts printed with no space between them', () {
    test('are pulled apart, and both marked as guesses', () {
      final words = analyseRow('Monster Burger 2 590.001180.00');
      // The bare "2" is read as a whole-number amount too; the parser ignores
      // those on a receipt that prints decimals, so only decimals are checked.
      final amounts = [
        for (final w in words)
          if (w.amount != null && w.amount!.hasDecimals) w.amount!,
      ];
      expect(amounts.map((a) => a.value.value), [59000, 118000]);
      expect(amounts.every((a) => a.fused && a.repaired), isTrue);
    });

    test('a normal amount is not touched', () {
      for (final s in ['1,180.00', '590.00', '1180.00', '0.50']) {
        final a = readAmount(s);
        expect(a, isNotNull, reason: s);
        expect(a!.fused, isFalse, reason: s);
      }
    });

    test('become a quantity, a unit price and a line total', () {
      final r = parseLines([
        'Cafe',
        'Monster Burger 2 590.001180.00',
        'Sub Total 1180.00',
        'Total 1180.00',
      ]);
      expect(itemSummary(r), [('Monster Burger', 2, 118000)]);
      expect(r.items.single.unitPrice.value, 59000);
    });

    test('and the item is flagged for the user to check', () {
      final r = parseLines([
        'Cafe',
        'Monster Burger 2 590.001180.00',
        'Sub Total 1180.00',
        'Total 1180.00',
      ]);
      expect(r.items.single.confidence, lessThan(0.7));
    });
  });

  group('a unit price rounded to the paisa', () {
    test('3 x 66.67 = 200.00 is still a quantity of 3', () {
      final r = parseLines([
        'Cafe',
        'Coke Can 3 66.67 200.00',
        'Sub Total 200.00',
        'Total 200.00',
      ]);
      expect(itemSummary(r), [('Coke Can', 3, 20000)]);
    });

    test('3 x 33.33 = 100.00 too, rounding the other way', () {
      final r = parseLines([
        'Cafe',
        'Lassi 3 33.33 100.00',
        'Sub Total 100.00',
        'Total 100.00',
      ]);
      expect(itemSummary(r), [('Lassi', 3, 10000)]);
    });

    test('but a real mismatch is not forgiven', () {
      final r = parseLines([
        'Cafe',
        'Tea 3 66.67 250.00',
        'Sub Total 250.00',
        'Total 250.00',
      ]);
      // 3 x 66.67 is nowhere near 250.00, so the 3 is not read as a quantity.
      expect(r.items.single.quantity, 1);
      expect(r.items.single.lineTotal.value, 25000);
    });

    test('an exact match is more certain than a rounded one', () {
      ({double exact, double rounded}) confidences() {
        double of(String line, int paise) {
          final r = parseLines([
            'Cafe',
            line,
            'Sub Total ${paise / 100}',
            'Total ${paise / 100}',
          ]);
          return r.items.single.confidence;
        }

        return (
          exact: of('Coke Can 3 66.00 198.00', 19800),
          rounded: of('Coke Can 3 66.67 200.00', 20000),
        );
      }

      final c = confidences();
      expect(c.rounded, lessThan(c.exact));
    });
  });

  group('a "Total Qty" row is a count, never an item', () {
    test('is classified as such', () {
      expect(classifyLabel('Total Qty: 9'), RowKind.itemCount);
      expect(classifyLabel('Total Qty 2'), RowKind.itemCount);
      expect(classifyLabel('Total Items 4'), RowKind.itemCount);
      expect(classifyLabel('No. of items 3'), RowKind.itemCount);
    });

    test('and the totals are still totals', () {
      expect(classifyLabel('Grand Total'), RowKind.total);
      expect(classifyLabel('Total'), RowKind.total);
      expect(classifyLabel('Total Amount'), RowKind.total);
      expect(classifyLabel('Sub Total'), RowKind.subtotal);
    });

    test('its amount stands in for a subtotal split over two lines', () {
      final r = parseLines([
        'Cafe',
        'Iced Americano 1 170.00 170.00',
        'Burnt Basque 1 300.00 300.00',
        'Sub',
        'Total Qty: 2 470.00',
        'Total',
        'CGST 2.5% 11.75',
        'SGST 2.5% 11.75',
        'Grand Total 494.00',
      ]);
      expect(r.items, hasLength(2));
      expect(r.subtotal!.value, 47000);
      expect(r.itemsSum.value, 47000);
    });

    test('but a labelled subtotal found first is not overridden', () {
      final r = parseLines([
        'Cafe',
        'Tea 1 100.00 100.00',
        'Sub Total 100.00',
        'Total Qty: 1 999.00',
        'Total 100.00',
      ]);
      expect(r.subtotal!.value, 10000);
    });

    test('with no amount it is simply ignored', () {
      final r = parseLines([
        'Cafe',
        'Tea 1 100.00 100.00',
        'Total Items 1',
        'Sub Total 100.00',
        'Total 100.00',
      ]);
      expect(itemSummary(r), [('Tea', 1, 10000)]);
    });
  });

  group('a name wrapped onto a second line', () {
    test('is joined to its item', () {
      final r = parseLines([
        'Cafe',
        'Burnt Basque 1 300.00 300.00',
        'Cheesecake',
        'Sub Total 300.00',
        'Total 300.00',
      ]);
      expect(itemSummary(r), [('Burnt Basque Cheesecake', 1, 30000)]);
    });

    test('with brackets too', () {
      final r = parseLines([
        'Cafe',
        'Monster Burger 2 590.00 1180.00',
        '(Pork)',
        'Sub Total 1180.00',
        'Total 1180.00',
      ]);
      expect(r.items.single.name, 'Monster Burger (Pork)');
    });

    test('but only one line is joined, not a run of them', () {
      final r = parseLines([
        'Cafe',
        'Tea 1 60.00 60.00',
        'Hot',
        'Masala',
        'Sub Total 60.00',
        'Total 60.00',
      ]);
      expect(r.items.single.name, 'Tea Hot');
    });

    test('and a name printed ABOVE its price is left alone', () {
      // Here "Dal Makhani" is the next item, whose price is on the line after.
      // Gluing it onto "Paneer Tikka" would corrupt a correct item.
      final r = parseLines([
        'Cafe',
        'Paneer Tikka 340.00',
        'Dal Makhani',
        '280.00',
        'Sub Total 620.00',
        'Total 620.00',
      ]);
      expect(r.items.first.name, 'Paneer Tikka');
    });

    test('and the start of the totals is never joined to an item', () {
      for (final fragment in ['Sub', 'Total', 'CGST', 'Grand', 'Round off']) {
        final r = parseLines([
          'Cafe',
          'Tea 1 60.00 60.00',
          fragment,
          'Sub Total 60.00',
          'Total 60.00',
        ]);
        expect(r.items.single.name, 'Tea', reason: fragment);
      }
    });

    test('and nothing is joined before the first item', () {
      final r = parseLines([
        'Cafe',
        'Opposite the bus stop',
        'Tea 1 60.00 60.00',
        'Sub Total 60.00',
        'Total 60.00',
      ]);
      expect(r.items.single.name, 'Tea');
    });

    test('and a joined name that would be absurdly long is refused', () {
      final long = 'Extra long wrapped description ' * 4;
      final r = parseLines([
        'Cafe',
        'Tea 1 60.00 60.00',
        long,
        'Sub Total 60.00',
        'Total 60.00',
      ]);
      expect(r.items.single.name, 'Tea');
    });
  });

  group('"Extras:" detail lines under an item', () {
    test(
      'name the item, and drop the quantity and price already on its row',
      () {
        final r = parseLines([
          'Cafe',
          'Extra 1 200.00 200.00',
          'Extras: Grilled Chicken - 2x100 =',
          '200',
          'Extra 1 100.00 100.00',
          'Extras: Sourdough - 2x50 = 100',
          'Sub Total 300.00',
          'Total 300.00',
        ]);
        expect(itemSummary(r), [
          ('Extra: Grilled Chicken', 1, 20000),
          ('Extra: Sourdough', 1, 10000),
        ]);
      },
    );

    test('work without a quantity tail', () {
      final r = parseLines([
        'Cafe',
        'Extra 1 40.00 40.00',
        'Extras: Smoked Chilli Sauce',
        '1x40 = 40',
        'Sub Total 40.00',
        'Total 40.00',
      ]);
      expect(r.items.single.name, 'Extra: Smoked Chilli Sauce');
    });

    test('and the original rows are kept for checking', () {
      final r = parseLines([
        'Cafe',
        'Extra 1 200.00 200.00',
        'Extras: Grilled Chicken - 2x100 =',
        'Sub Total 200.00',
        'Total 200.00',
      ]);
      expect(r.items.single.sourceText, contains('Extra 1 200.00 200.00'));
      expect(r.items.single.sourceText, contains('Grilled Chicken'));
    });
  });
}
