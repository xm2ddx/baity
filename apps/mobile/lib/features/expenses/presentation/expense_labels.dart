import '../../../l10n/expense_text.dart';
import '../domain/expense.dart';

String expenseKindLabel(ExpenseKind kind) => switch (kind) {
  ExpenseKind.purchase => ExpenseText.kindPurchase,
  ExpenseKind.installation => ExpenseText.kindInstallation,
  ExpenseKind.maintenance => ExpenseText.kindMaintenance,
  ExpenseKind.repair => ExpenseText.kindRepair,
  ExpenseKind.replacement => ExpenseText.kindReplacement,
  ExpenseKind.refund => ExpenseText.kindRefund,
  ExpenseKind.other => ExpenseText.kindOther,
  ExpenseKind.unknown => ExpenseText.kindUnknown,
};

String expenseDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
