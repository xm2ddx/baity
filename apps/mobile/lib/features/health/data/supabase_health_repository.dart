import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/health_score.dart';
import '../domain/health_repository.dart';

class SupabaseHealthRepository implements HealthRepository {
  SupabaseHealthRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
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
  Future<HealthReport?> read(String homeId) => _guard(() async {
    final row = await client.rpc('get_home_health', params: {'p_home': homeId});
    if (row is! Map<String, dynamic>) return null;
    return HealthReport(
      version: row['version'] as String? ?? 'HHS-1',
      score: (row['score'] as num?)?.toInt(),
      status: HealthStatus.fromCode(row['status']),
      dataCoverage: double.tryParse('${row['data_coverage']}') ?? 0,
      asOf:
          DateTime.tryParse('${row['as_of']}') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      computedAt:
          DateTime.tryParse('${row['computed_at']}')?.toLocal() ??
          DateTime.fromMillisecondsSinceEpoch(0),
      stale: row['stale'] as bool? ?? false,
      components: ((row['components'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(
            (component) => HealthComponent(
              code: component['code'] as String,
              weight: (component['weight'] as num).toInt(),
              score: (component['score'] as num?)?.toDouble(),
              missingCount: (component['missing_count'] as num?)?.toInt() ?? 0,
              reasons: ((component['reasons'] as List?) ?? const [])
                  .map((reason) => '$reason')
                  .toList(growable: false),
            ),
          )
          .toList(growable: false),
    );
  });

  @override
  Future<void> refresh(String homeId) => _guard(() async {
    await client.rpc('compute_home_health', params: {'p_home': homeId});
  });
}
