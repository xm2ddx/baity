import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../../../core/money.dart';
import '../domain/timeline.dart';

/// `list_home_timeline` (migration 0034). Provider errors become the closed
/// failure set; no SQL text reaches the UI.
class SupabaseTimelineRepository implements TimelineRepository {
  SupabaseTimelineRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);

  static String _date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';

  @override
  Future<List<TimelineEvent>> list(
    String homeId, {
    TimelineCursor? after,
    int limit = 60,
  }) async {
    try {
      final result = await client
          .rpc(
            'list_home_timeline',
            params: {
              'p_home': homeId,
              'p_before': after == null ? null : _date(after.before),
              'p_before_key': after?.beforeKey.toUtc().toIso8601String(),
              'p_before_id': after?.beforeId,
              'p_limit': limit,
            },
          )
          .timeout(_timeout);
      final rows = (result as List?) ?? const [];
      return [for (final raw in rows) ?_parse(raw as Map<String, dynamic>)];
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '22023' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  /// A row the app cannot read is dropped, not shown half-formed.
  static TimelineEvent? _parse(Map<String, dynamic> row) {
    final occurred = DateTime.tryParse('${row['occurred_on']}');
    final sortKey = DateTime.tryParse('${row['sort_key']}');
    final id = row['source_id'];
    if (occurred == null || sortKey == null || id is! String) return null;
    final amount = row['amount'];
    final currency = row['currency_code'];
    Money? money;
    if (amount is String && currency is String) {
      try {
        money = Money.fromServer(amount, currency.trim());
      } catch (_) {
        return null;
      }
    }
    return TimelineEvent(
      kind: TimelineKind.fromCode(row['kind']),
      subkind: '${row['subkind'] ?? ''}',
      occurredOn: DateTime(occurred.year, occurred.month, occurred.day),
      sortKey: sortKey,
      sourceId: id,
      assetName: row['asset_name'] as String?,
      title: row['title'] as String?,
      money: money,
    );
  }
}
