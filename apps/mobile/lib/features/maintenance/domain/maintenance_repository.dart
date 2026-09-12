import 'maintenance.dart';

/// Port for schedules, the work they produce, and the history that work leaves.
///
/// Dates are date-only on purpose: a maintenance day is a calendar day in the
/// home's own timezone, and converting it through an instant would move it.
abstract interface class MaintenanceRepository {
  Future<List<MaintenanceTask>> tasks(
    String homeId, {
    TaskStatus? status,
    DateTime? until,
  });

  Future<List<MaintenancePlan>> plans(String homeId, {String? assetId});

  Future<List<MaintenanceEvent>> history(String homeId, String assetId);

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
  });

  Future<void> deactivatePlan(String homeId, MaintenancePlan plan);

  /// Materialises occurrences up to [horizonDays]. Repeating the call is safe;
  /// it returns how many new tasks appeared.
  Future<int> generateTasks(
    String homeId,
    MaintenancePlan plan, {
    int horizonDays,
  });

  Future<void> createManualTask(
    String homeId, {
    required String assetId,
    required String title,
    required DateTime dueOn,
    required bool safetyRequired,
    required String key,
  });

  Future<void> completeTask(
    String homeId,
    MaintenanceTask task, {
    required DateTime performedOn,
    required String key,
    String? notes,
    String? performedByLabel,
  });

  /// A skip always carries a reason; the server rejects an empty one.
  Future<void> skipTask(
    String homeId,
    MaintenanceTask task, {
    required String reason,
    required String key,
  });
}
