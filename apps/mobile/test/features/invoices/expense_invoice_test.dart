import 'package:bayti/features/expenses/presentation/expense_labels.dart';
import 'package:bayti/features/expenses/presentation/expenses_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/expense_fake.dart';
import '../../support/invoice_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'reading an invoice fills the amount and date, and nothing is saved until the user saves',
    (tester) async {
      final expenses = FakeExpenseRepository();
      final fake = fakeInvoiceServices();
      fake.reader.lines = [
        'Invoice Date: 2026-09-01',
        'Grand Total SAR 1,380.00',
      ];
      await pumpScreen(
        tester,
        ExpensesPage(
          scope: testScope(expenses: expenses, invoiceReading: fake.services),
        ),
      );
      final before = expenses.rows.length;

      await tester.tap(find.byKey(const Key('expense-add')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('expense-read-invoice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('invoice-gallery')));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.byKey(const Key('invoice-use')));

      final amount = tester.widget<TextField>(
        find.byKey(const Key('expense-amount')),
      );
      expect(amount.controller!.text, '1380.00');
      expect(
        find.textContaining(expenseDate(DateTime(2026, 9, 1))),
        findsOneWidget,
      );
      expect(
        expenses.rows.length,
        before,
        reason: 'suggestions only fill the form',
      );
      expect(fake.photos.discarded, ['/cache/invoice.jpg']);
    },
  );

  testWidgets('a build without invoice reading shows no button', (
    tester,
  ) async {
    await pumpScreen(tester, ExpensesPage(scope: testScope()));
    await tester.tap(find.byKey(const Key('expense-add')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('expense-read-invoice')), findsNothing);
    expect(find.byKey(const Key('expense-amount')), findsOneWidget);
  });
}
