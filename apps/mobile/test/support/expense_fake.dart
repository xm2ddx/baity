import 'package:bayti/core/money.dart';
import 'package:bayti/features/expenses/domain/expense.dart';
import 'package:bayti/features/expenses/domain/expense_repository.dart';

/// In-memory ledger. Totals are grouped the way the server groups them — per
/// currency and kind — so a test can prove the app never merges currencies.
class FakeExpenseRepository implements ExpenseRepository {
  final List<Expense> rows = [];
  final List<String> saveKeys = [];
  final List<String> deleted = [];

  int failuresRemaining = 0;
  Object? failure;
  Money? lastAmount;
  ExpenseKind? lastKind;

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<List<Expense>> list(
    String homeId, {
    String? assetId,
    DateTime? from,
    DateTime? to,
  }) => _maybeFail(
    () => List.unmodifiable(
      rows.where((row) => assetId == null || row.assetId == assetId),
    ),
  );

  @override
  Future<List<ExpenseTotal>> totals(
    String homeId, {
    DateTime? from,
    DateTime? to,
  }) => _maybeFail(() {
    final grouped = <String, ExpenseTotal>{};
    for (final row in rows) {
      final groupKey = '${row.money.currency}:${row.kind.name}';
      final existing = grouped[groupKey];
      grouped[groupKey] = ExpenseTotal(
        money: Money.fromServer(
          _unscale(
            _scale(row.money.amount) +
                (existing == null
                    ? BigInt.zero
                    : _scale(existing.money.amount)),
          ),
          row.money.currency,
        ),
        kind: row.kind,
        entries: (existing?.entries ?? 0) + 1,
      );
    }
    return List.unmodifiable(grouped.values);
  });

  @override
  Future<void> save(
    String homeId, {
    required Money money,
    required DateTime occurredOn,
    required ExpenseKind kind,
    required String key,
    String? assetId,
    String? maintenanceEventId,
    String? notes,
    Expense? existing,
  }) {
    // Recorded before the call can fail, so a test can prove that retrying the
    // same payload reuses one key instead of charging the household twice.
    saveKeys.add(key);
    return _maybeFail(() {
      lastAmount = money;
      lastKind = kind;
      rows.removeWhere((row) => row.id == existing?.id);
      rows.add(
        Expense(
          id: existing?.id ?? 'expense-${rows.length + 1}',
          assetId: assetId,
          maintenanceEventId: maintenanceEventId,
          money: money,
          occurredOn: occurredOn,
          kind: kind,
          notes: notes,
          revision: (existing?.revision ?? 0) + 1,
        ),
      );
    });
  }

  @override
  Future<void> delete(String homeId, Expense expense) => _maybeFail(() {
    deleted.add(expense.id);
    rows.removeWhere((row) => row.id == expense.id);
  });
}

/// Money is summed in exact minor units here too: a fake that adds doubles
/// could make a drifting total look correct.
BigInt _scale(String amount) {
  final parts = amount.split('.');
  final fraction = (parts.length > 1 ? parts[1] : '').padRight(4, '0');
  return BigInt.parse('${parts[0]}$fraction');
}

String _unscale(BigInt value) {
  final digits = value.toString().padLeft(5, '0');
  final cut = digits.length - 4;
  return '${digits.substring(0, cut)}.${digits.substring(cut)}';
}

Expense fakeExpense(
  String id, {
  String amount = '450.0000',
  String currency = 'SAR',
  ExpenseKind kind = ExpenseKind.maintenance,
  String? assetId,
  String? maintenanceEventId,
  String? notes,
}) => Expense(
  id: id,
  assetId: assetId,
  maintenanceEventId: maintenanceEventId,
  money: Money.fromServer(amount, currency),
  occurredOn: DateTime(2026, 9, 1),
  kind: kind,
  notes: notes,
  revision: 1,
);
