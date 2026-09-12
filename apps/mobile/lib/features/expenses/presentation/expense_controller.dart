import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../../core/money.dart';
import '../../homes/domain/home.dart';
import '../domain/expense.dart';
import '../domain/expense_repository.dart';

/// The ledger for one home, optionally narrowed to one appliance.
///
/// Amounts are validated here as decimal text before anything is sent, so a
/// mistyped figure is refused where the user can still see what they typed.
class ExpenseController extends ChangeNotifier {
  ExpenseController({
    required this.repository,
    required this.home,
    this.assetId,
  });

  final ExpenseRepository repository;
  final Home home;
  final String? assetId;

  List<Expense> expenses = const [];
  List<ExpenseTotal> totals = const [];
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;
  final _saveKey = IdempotencyKey();

  bool get canRecord =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  /// Deleting spending removes history, so it stays with the owner and admin.
  bool get canDelete =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;

  Future<bool> load() => _run(() async {});

  Future<bool> save({
    required String amount,
    required String currency,
    required DateTime occurredOn,
    required ExpenseKind kind,
    String? maintenanceEventId,
    String? notes,
    Expense? existing,
    int minorUnits = 2,
  }) => _run(() async {
    if (!canRecord) throw const AppFailure(FailureCode.denied);
    if (kind == ExpenseKind.unknown) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final today = DateTime.now();
    if (DateTime(
      occurredOn.year,
      occurredOn.month,
      occurredOn.day,
    ).isAfter(DateTime(today.year, today.month, today.day))) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    // Money.parse throws on anything the server would reject.
    final money = Money.parse(amount, currency, minorUnits: minorUnits);
    await repository.save(
      home.id,
      money: money,
      occurredOn: occurredOn,
      kind: kind,
      assetId: assetId,
      maintenanceEventId: maintenanceEventId,
      notes: (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      existing: existing,
      key: _saveKey.forPayload(
        jsonEncode([
          home.id,
          assetId,
          money.amount,
          money.currency,
          occurredOn.toIso8601String(),
          kind.code,
          existing?.id,
          existing?.revision,
        ]),
      ),
    );
    _saveKey.completed();
  });

  Future<bool> delete(Expense expense) => _run(() async {
    if (!canDelete) throw const AppFailure(FailureCode.denied);
    await repository.delete(home.id, expense);
  });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      expenses = await repository.list(home.id, assetId: assetId);
      totals = await repository.totals(home.id);
      loaded = true;
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
