import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/attention.dart';

class SupabaseAttentionRepository implements AttentionRepository {
  SupabaseAttentionRepository(this.client);
  final SupabaseClient client;

  @override
  Future<List<HomeAttention>> list(String homeId) async {
    try {
      final rows = await client
          .rpc('list_home_attention', params: {'p_home': homeId})
          .timeout(const Duration(seconds: 15));
      return (rows as List)
          .map(
            (row) => HomeAttention(
              kind: AttentionKind.values.byName(row['source_kind'] as String),
              sourceId: row['source_id'] as String,
              assetId: row['asset_id'] as String,
              assetName: row['asset_name'] as String,
              title: row['title'] as String,
              dueOn: DateTime.parse(row['due_on'] as String),
              daysRemaining: row['days_remaining'] as int,
              priority: AttentionPriority.values.byName(
                row['priority'] as String,
              ),
            ),
          )
          .toList(growable: false);
    } on PostgrestException catch (error) {
      throw AppFailure(
        error.code == '42501' ? FailureCode.denied : FailureCode.unavailable,
      );
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }
}
