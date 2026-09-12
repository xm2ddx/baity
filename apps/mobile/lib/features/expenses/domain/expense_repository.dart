import '../../../core/money.dart';
import 'expense.dart';

/// Port for the household ledger.
///
/// Amounts cross this boundary as [Money], never as a number, so no layer can
/// accidentally hand a double to the server or to the screen.
abstract interface class ExpenseRepository {
  Future<List<Expense>> list(
    String homeId, {
    String? assetId,
    DateTime? from,
    DateTime? to,
  });

  /// Totals per currency and kind. Never one merged figure.
  Future<List<ExpenseTotal>> totals(
    String homeId, {
    DateTime? from,
    DateTime? to,
  });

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
  });

  Future<void> delete(String homeId, Expense expense);
}
