import 'package:bayti/features/expenses/presentation/expenses_page.dart';
import 'package:bayti/features/homes/presentation/home_detail_page.dart';
import 'package:bayti/l10n/expense_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/expense_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

/// The ledger is only useful if it can be reached. These cover the wiring, not
/// the screen: a tile that opens nothing is the failure this catches.
void main() {
  testWidgets('the home screen opens the household ledger', (tester) async {
    final expenses = FakeExpenseRepository()
      ..rows.add(fakeExpense('expense-1'));
    await pumpScreen(
      tester,
      HomeDetailPage(scope: testScope(expenses: expenses)),
    );

    final tile = find.byKey(const Key('home-expenses'));
    expect(tile, findsOneWidget);

    // The dashboard header pushed this tile below the fold. The first jump lays
    // out the rest of the list, whose extent was only estimated, and stops
    // short; the second one lands on the tile.
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();

    expect(find.byType(ExpensesPage), findsOneWidget);
    expect(find.text(ExpenseText.title), findsWidgets);
    // The household ledger is not filtered to one appliance.
    expect(
      tester.widget<ExpensesPage>(find.byType(ExpensesPage)).assetId,
      isNull,
    );
  });
}
