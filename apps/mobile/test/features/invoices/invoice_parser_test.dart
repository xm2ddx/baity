import 'package:bayti/features/invoices/domain/invoice_reading.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = DateTime(2026, 9, 13);
  InvoiceSuggestions parse(List<String> lines) =>
      InvoiceParser.parse(lines, today: today);

  group('amount', () {
    test(
      'the grand total wins over the subtotal, with its currency and line',
      () {
        final result = parse([
          'ACME AIR CONDITIONING',
          'Subtotal 1,200.00',
          'VAT 15% 180.00',
          'Grand Total SAR 1,380.00',
        ]);
        expect(result.amount!.amount, '1380.00');
        expect(result.amount!.currency, 'SAR');
        expect(result.amount!.sourceLine, 'Grand Total SAR 1,380.00');
      },
    );

    test('a label on its own line takes the figure below it', () {
      final result = parse(['Amount Due', r'$ 249.9']);
      expect(result.amount!.amount, '249.9');
      expect(result.amount!.currency, 'USD');
    });

    test('SR is riyals, and a total without a currency keeps none', () {
      expect(parse(['TOTAL 75 SR']).amount!.currency, 'SAR');
      final plain = parse(['Total: 99.50']);
      expect(plain.amount!.amount, '99.50');
      expect(plain.amount!.currency, isNull);
    });

    test('subtotal alone is not a total', () {
      expect(parse(['Subtotal 50.00']).amount, isNull);
      expect(parse(['Sub Total 50.00']).amount, isNull);
    });

    test('European grouping and three decimals are refused, not misread', () {
      expect(parse(['Total 1.234,50 EUR']).amount, isNull);
      expect(parse(['Total 12.345']).amount, isNull);
    });

    test('no total line means no suggestion', () {
      expect(
        parse(['Thank you for your business', 'Item 12.00']).amount,
        isNull,
      );
    });
  });

  group('date', () {
    test('ISO, day-month-name and month-name-day forms are read exactly', () {
      expect(parse(['Date: 2026-09-01']).date!.date, DateTime(2026, 9, 1));
      expect(
        parse(['Invoice date 5 Sep 2026']).date!.date,
        DateTime(2026, 9, 5),
      );
      expect(parse(['September 7th, 2026']).date!.date, DateTime(2026, 9, 7));
    });

    test(
      'a numeric date is read only when day and month cannot be swapped',
      () {
        expect(parse(['Date 25/08/2026']).date!.date, DateTime(2026, 8, 25));
        expect(parse(['Date 08/25/2026']).date!.date, DateTime(2026, 8, 25));
        expect(parse(['Date 04/04/2026']).date!.date, DateTime(2026, 4, 4));
      },
    );

    test('03/04/2026 is not guessed: no date, and the line is reported', () {
      final result = parse(['Date 03/04/2026']);
      expect(result.date, isNull);
      expect(result.ambiguousDateLine, 'Date 03/04/2026');
    });

    test('impossible or future days are refused', () {
      expect(parse(['Date 2026-02-30']).date, isNull);
      expect(parse(['Date 2026-12-01']).date, isNull);
    });

    test('a line naming the date is preferred over other dates', () {
      final result = parse(['Printed 2026-09-12', 'Invoice Date: 2026-09-02']);
      expect(result.date!.date, DateTime(2026, 9, 2));
      expect(result.date!.sourceLine, 'Invoice Date: 2026-09-02');
    });
  });
}
