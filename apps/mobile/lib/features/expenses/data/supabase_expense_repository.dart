import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../../../core/money.dart';
import '../domain/expense.dart';
import '../domain/expense_repository.dart';

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

class SupabaseExpenseRepository implements ExpenseRepository {
  SupabaseExpenseRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '23503' => FailureCode.conflict,
        '22023' || '23514' || '23502' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  @override
  Future<List<Expense>> list(
    String homeId, {
    String? assetId,
    DateTime? from,
    DateTime? to,
  }) => _guard(() async {
    final rows = await client.rpc(
      'list_expenses',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_from': from == null ? null : _date(from),
        'p_to': to == null ? null : _date(to),
      },
    ) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => Expense(
            id: row['id'] as String,
            assetId: row['asset_id'] as String?,
            maintenanceEventId: row['maintenance_event_id'] as String?,
            // The server sends a decimal string; it is never parsed to a double.
            money: Money.fromServer(
              '${row['amount']}',
              '${row['currency_code']}',
            ),
            occurredOn:
                DateTime.tryParse('${row['occurred_on']}') ??
                DateTime.fromMillisecondsSinceEpoch(0),
            kind: ExpenseKind.fromCode(row['expense_kind']),
            notes: row['notes'] as String?,
            revision: (row['revision'] as num).toInt(),
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<ExpenseTotal>> totals(
    String homeId, {
    DateTime? from,
    DateTime? to,
  }) => _guard(() async {
    final rows = await client.rpc(
      'expense_totals',
      params: {
        'p_home': homeId,
        'p_from': from == null ? null : _date(from),
        'p_to': to == null ? null : _date(to),
      },
    ) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => ExpenseTotal(
            money: Money.fromServer(
              '${row['total']}',
              '${row['currency_code']}',
            ),
            kind: ExpenseKind.fromCode(row['expense_kind']),
            entries: (row['entries'] as num).toInt(),
          ),
        )
        .toList(growable: false);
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
  }) => _guard(() async {
    await client.rpc(
      'save_expense',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_event': maintenanceEventId,
        'p_amount': money.amount,
        'p_currency': money.currency,
        'p_occurred_on': _date(occurredOn),
        'p_kind': kind.code,
        'p_notes': notes,
        'p_expense': existing?.id,
        'p_revision': existing?.revision,
        'p_key': key,
      },
    );
  });

  @override
  Future<void> delete(String homeId, Expense expense) => _guard(() async {
    await client.rpc(
      'delete_expense',
      params: {
        'p_home': homeId,
        'p_expense': expense.id,
        'p_revision': expense.revision,
      },
    );
  });
}
