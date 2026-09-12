import 'package:bayti/features/expenses/domain/expense.dart';
import 'package:bayti/features/expenses/presentation/expenses_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/expense_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/expense_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeExpenseRepository expenses;

  setUp(() => expenses = FakeExpenseRepository());

  Future<void> pumpLedger(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
    String? assetId,
    String? assetName,
    double scale = 1,
  }) => pumpScreen(
    tester,
    ExpensesPage(
      scope: testScope(role: role, expenses: expenses),
      assetId: assetId,
      assetName: assetName,
    ),
    textScale: scale,
  );

  testWidgets('an empty ledger explains what it is for', (tester) async {
    await pumpLedger(tester);
    expect(find.text(ExpenseText.emptyTitle), findsOneWidget);
    expect(find.text(ExpenseText.totals), findsNothing);
  });

  testWidgets('an amount is shown as recorded, with its currency', (
    tester,
  ) async {
    expenses.rows.add(fakeExpense('expense-1', amount: '1234.5600'));
    await pumpLedger(tester);
    // Trailing database zeros are trimmed for reading; the digits are not.
    expect(find.text('1234.56 SAR'), findsWidgets);
  });

  testWidgets('two currencies are never added into one figure', (tester) async {
    expenses.rows.addAll([
      fakeExpense('expense-1', amount: '100.00'),
      fakeExpense('expense-2', amount: '50.00', currency: 'USD'),
    ]);
    await pumpLedger(tester);

    expect(find.text('100 SAR'), findsWidgets);
    expect(find.text('50 USD'), findsWidgets);
    expect(find.text('150 SAR'), findsNothing);
    expect(find.text(ExpenseText.totalsPerCurrency), findsOneWidget);
  });

  testWidgets('a refund keeps its own line instead of being netted off', (
    tester,
  ) async {
    expenses.rows.addAll([
      fakeExpense('expense-1', amount: '300.00'),
      fakeExpense('expense-2', amount: '120.00', kind: ExpenseKind.refund),
    ]);
    await pumpLedger(tester);

    expect(find.text('300 SAR'), findsWidgets);
    expect(find.text('120 SAR'), findsWidgets);
    expect(find.text('180 SAR'), findsNothing);
    expect(find.textContaining(ExpenseText.kindRefund), findsWidgets);
    expect(find.text(ExpenseText.refundSeparate), findsWidgets);
  });

  testWidgets('a viewer is offered no way to record or delete', (tester) async {
    expenses.rows.add(fakeExpense('expense-1'));
    await pumpLedger(tester, role: HomeRole.viewer);

    expect(find.byKey(const Key('expense-add')), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('a member records but is shown no delete control', (
    tester,
  ) async {
    expenses.rows.add(fakeExpense('expense-1'));
    await pumpLedger(tester, role: HomeRole.member);

    expect(find.byKey(const Key('expense-add')), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline), findsNothing);
  });

  testWidgets('recording sends the digits typed, not a rounded number', (
    tester,
  ) async {
    await pumpLedger(tester);
    await tester.tap(find.byKey(const Key('expense-add')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('expense-amount')), '0.10');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('expense-submit')));
    await tester.pumpAndSettle();

    expect(expenses.lastAmount?.amount, '0.10');
    expect(expenses.rows.single.money.currency, 'SAR');
  });

  testWidgets('a malformed amount cannot be submitted', (tester) async {
    await pumpLedger(tester);
    await tester.tap(find.byKey(const Key('expense-add')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('expense-amount')), '٤٥٠');
    await tester.pumpAndSettle();
    expect(find.text(ExpenseText.amountInvalid), findsOneWidget);

    final submit = tester.widget<FilledButton>(
      find.byKey(const Key('expense-submit')),
    );
    expect(submit.onPressed, isNull);
    expect(expenses.rows, isEmpty);
  });

  testWidgets('deleting spending warns that history is lost', (tester) async {
    expenses.rows.add(fakeExpense('expense-1'));
    await pumpLedger(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text(ExpenseText.removeWarning), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(expenses.deleted, isEmpty);
    expect(expenses.rows, hasLength(1));
  });

  testWidgets('an appliance ledger names the appliance it is filtered to', (
    tester,
  ) async {
    expenses.rows.add(fakeExpense('expense-1', assetId: 'asset-1'));
    await pumpLedger(tester, assetId: 'asset-1', assetName: 'مكيف الصالة');

    expect(find.text(ExpenseText.assetExpenses), findsWidgets);
    expect(find.text('مكيف الصالة'), findsOneWidget);
  });

  testWidgets('the ledger survives the largest font setting', (tester) async {
    expenses.rows.addAll([
      fakeExpense('expense-1', notes: 'تغيير كمبروسر المكيف'),
      fakeExpense('expense-2', amount: '120.00', kind: ExpenseKind.refund),
    ]);
    await pumpLedger(tester, scale: 2);

    expect(tester.takeException(), isNull);
    expect(find.text(ExpenseText.totals), findsOneWidget);
  });
}
