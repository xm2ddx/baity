import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/maintenance.dart';
import '../domain/maintenance_repository.dart';

/// Date-only values cross the wire as `YYYY-MM-DD`. Sending an instant would let
/// a timezone shift move a maintenance day by one, which is how a task starts
/// looking overdue a day early.
String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';

DateTime _parseDate(Object? value) =>
    DateTime.tryParse('$value') ?? DateTime.fromMillisecondsSinceEpoch(0);

class SupabaseMaintenanceRepository implements MaintenanceRepository {
  SupabaseMaintenanceRepository(this.client);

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
        '22023' || '23514' || '23502' || '23505' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  @override
  Future<List<MaintenanceTask>> tasks(
    String homeId, {
    TaskStatus? status,
    DateTime? until,
  }) => _guard(() async {
    final rows = await client.rpc(
      'list_maintenance_tasks',
      params: {
        'p_home': homeId,
        'p_status': status?.code,
        'p_until': until == null ? null : _date(until),
      },
    ) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => MaintenanceTask(
            id: row['id'] as String,
            planId: row['plan_id'] as String?,
            assetId: row['asset_id'] as String,
            title: row['title'] as String,
            dueOn: _parseDate(row['due_on']),
            status: TaskStatus.fromCode(row['status']),
            safetyRequired: row['safety_required'] as bool? ?? false,
            revision: (row['revision'] as num).toInt(),
            overdue: row['overdue'] as bool? ?? false,
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<MaintenancePlan>> plans(String homeId, {String? assetId}) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_maintenance_plans',
          params: {'p_home': homeId, 'p_asset': assetId},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(
              (row) => MaintenancePlan(
                id: row['id'] as String,
                assetId: row['asset_id'] as String,
                title: row['title'] as String,
                origin: RecommendationOrigin.fromCode(
                  row['recommendation_type'],
                ),
                hasEvidence: row['has_evidence'] as bool? ?? false,
                recurrence: RecurrenceKind.fromCode(row['recurrence_kind']),
                intervalCount: (row['interval_count'] as num?)?.toInt(),
                anchorDate: _parseDate(row['anchor_date']),
                scheduleVersion: row['schedule_version'] as String,
                safetyRequired: row['safety_required'] as bool? ?? false,
                active: row['active'] as bool? ?? false,
                revision: (row['revision'] as num).toInt(),
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<List<MaintenanceEvent>> history(String homeId, String assetId) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_maintenance_events',
          params: {'p_home': homeId, 'p_asset': assetId},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(
              (row) => MaintenanceEvent(
                id: row['id'] as String,
                taskId: row['task_id'] as String?,
                kind: MaintenanceEventKind.fromCode(row['event_kind']),
                performedOn: _parseDate(row['performed_on']),
                performedByLabel: row['performed_by_label'] as String?,
                notes: row['notes'] as String?,
                skippedReason: row['skipped_reason'] as String?,
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<void> savePlan(
    String homeId, {
    required String assetId,
    required String title,
    required RecommendationOrigin origin,
    required RecurrenceKind recurrence,
    required DateTime anchorDate,
    required bool safetyRequired,
    required String key,
    int? intervalCount,
    String? evidenceSourceId,
    MaintenancePlan? existing,
  }) => _guard(() async {
    await client.rpc(
      'save_maintenance_plan',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_title': title,
        'p_type': origin.code,
        'p_evidence': evidenceSourceId,
        'p_kind': recurrence.code,
        'p_interval': intervalCount,
        'p_anchor': _date(anchorDate),
        'p_safety': safetyRequired,
        'p_plan': existing?.id,
        'p_revision': existing?.revision,
        'p_key': key,
      },
    );
  });

  @override
  Future<void> deactivatePlan(String homeId, MaintenancePlan plan) =>
      _guard(() async {
        await client.rpc(
          'deactivate_maintenance_plan',
          params: {
            'p_home': homeId,
            'p_plan': plan.id,
            'p_revision': plan.revision,
          },
        );
      });

  @override
  Future<int> generateTasks(
    String homeId,
    MaintenancePlan plan, {
    int horizonDays = 180,
  }) => _guard(() async {
    final created = await client.rpc(
      'generate_maintenance_tasks',
      params: {
        'p_home': homeId,
        'p_plan': plan.id,
        'p_horizon_days': horizonDays,
      },
    );
    return (created as num?)?.toInt() ?? 0;
  });

  @override
  Future<void> createManualTask(
    String homeId, {
    required String assetId,
    required String title,
    required DateTime dueOn,
    required bool safetyRequired,
    required String key,
  }) => _guard(() async {
    await client.rpc(
      'create_manual_task',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_title': title,
        'p_due_on': _date(dueOn),
        'p_safety': safetyRequired,
        'p_key': key,
      },
    );
  });

  @override
  Future<void> completeTask(
    String homeId,
    MaintenanceTask task, {
    required DateTime performedOn,
    required String key,
    String? notes,
    String? performedByLabel,
  }) => _guard(() async {
    await client.rpc(
      'complete_task',
      params: {
        'p_home': homeId,
        'p_task': task.id,
        'p_performed_on': _date(performedOn),
        'p_notes': notes,
        'p_performed_by_label': performedByLabel,
        'p_revision': task.revision,
        'p_key': key,
      },
    );
  });

  @override
  Future<void> skipTask(
    String homeId,
    MaintenanceTask task, {
    required String reason,
    required String key,
  }) => _guard(() async {
    await client.rpc(
      'skip_task',
      params: {
        'p_home': homeId,
        'p_task': task.id,
        'p_reason': reason,
        'p_revision': task.revision,
        'p_key': key,
      },
    );
  });
}
