import 'package:bayti/features/maintenance/domain/maintenance.dart';
import 'package:bayti/features/maintenance/domain/maintenance_repository.dart';

/// In-memory schedule. `overdue` is stored, never derived from the device clock,
/// mirroring the server which decides it against its own date.
class FakeMaintenanceRepository implements MaintenanceRepository {
  final List<MaintenanceTask> taskRows = [];
  final List<MaintenancePlan> planRows = [];
  final List<MaintenanceEvent> eventRows = [];
  final List<String> completeKeys = [];
  final List<String> skipKeys = [];
  final List<String> planKeys = [];

  int failuresRemaining = 0;
  Object? failure;
  int generated = 0;
  String? lastSkipReason;
  DateTime? lastPerformedOn;
  String? lastEvidenceSourceId;
  MaintenancePlan? deactivated;

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<List<MaintenanceTask>> tasks(
    String homeId, {
    TaskStatus? status,
    DateTime? until,
  }) => _maybeFail(
    () => List.unmodifiable(
      taskRows.where((task) => status == null || task.status == status),
    ),
  );

  @override
  Future<List<MaintenancePlan>> plans(String homeId, {String? assetId}) =>
      _maybeFail(
        () => List.unmodifiable(
          planRows.where((plan) => assetId == null || plan.assetId == assetId),
        ),
      );

  @override
  Future<List<MaintenanceEvent>> history(String homeId, String assetId) =>
      _maybeFail(() => List.unmodifiable(eventRows));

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
  }) => _maybeFail(() {
    planKeys.add(key);
    lastEvidenceSourceId = evidenceSourceId;
    planRows.add(
      MaintenancePlan(
        id: existing?.id ?? 'plan-${planRows.length + 1}',
        assetId: assetId,
        title: title,
        origin: origin,
        hasEvidence: evidenceSourceId != null,
        recurrence: recurrence,
        intervalCount: intervalCount,
        anchorDate: anchorDate,
        scheduleVersion: 'schedule-v1',
        safetyRequired: safetyRequired,
        active: true,
        revision: (existing?.revision ?? 0) + 1,
      ),
    );
  });

  @override
  Future<void> deactivatePlan(String homeId, MaintenancePlan plan) =>
      _maybeFail(() => deactivated = plan);

  @override
  Future<int> generateTasks(
    String homeId,
    MaintenancePlan plan, {
    int horizonDays = 180,
  }) => _maybeFail(() => generated);

  @override
  Future<void> createManualTask(
    String homeId, {
    required String assetId,
    required String title,
    required DateTime dueOn,
    required bool safetyRequired,
    required String key,
  }) => _maybeFail(() {});

  @override
  Future<void> completeTask(
    String homeId,
    MaintenanceTask task, {
    required DateTime performedOn,
    required String key,
    String? notes,
    String? performedByLabel,
  }) => _maybeFail(() {
    completeKeys.add(key);
    lastPerformedOn = performedOn;
    taskRows.removeWhere((row) => row.id == task.id);
    eventRows.insert(
      0,
      MaintenanceEvent(
        id: 'event-${eventRows.length + 1}',
        kind: MaintenanceEventKind.completed,
        performedOn: performedOn,
        taskId: task.id,
        performedByLabel: performedByLabel,
        notes: notes,
      ),
    );
  });

  @override
  Future<void> skipTask(
    String homeId,
    MaintenanceTask task, {
    required String reason,
    required String key,
  }) => _maybeFail(() {
    skipKeys.add(key);
    lastSkipReason = reason;
    taskRows.removeWhere((row) => row.id == task.id);
    eventRows.insert(
      0,
      MaintenanceEvent(
        id: 'event-${eventRows.length + 1}',
        kind: MaintenanceEventKind.skipped,
        performedOn: DateTime.now(),
        taskId: task.id,
        skippedReason: reason,
      ),
    );
  });
}

MaintenanceTask fakeTask(
  String id, {
  String title = 'تنظيف الفلتر',
  bool overdue = false,
  bool safety = false,
  DateTime? dueOn,
  String assetId = 'asset-1',
}) => MaintenanceTask(
  id: id,
  assetId: assetId,
  title: title,
  dueOn: dueOn ?? DateTime(2026, 9, 30),
  status: TaskStatus.open,
  safetyRequired: safety,
  revision: 1,
  overdue: overdue,
);

MaintenancePlan fakePlan(
  String id, {
  String title = 'خطة',
  RecommendationOrigin origin = RecommendationOrigin.user,
  bool hasEvidence = false,
  bool active = true,
  RecurrenceKind recurrence = RecurrenceKind.month,
  int? intervalCount = 3,
  String assetId = 'asset-1',
}) => MaintenancePlan(
  id: id,
  assetId: assetId,
  title: title,
  origin: origin,
  hasEvidence: hasEvidence,
  recurrence: recurrence,
  intervalCount: intervalCount,
  anchorDate: DateTime(2026, 1, 31),
  scheduleVersion: 'schedule-v1',
  safetyRequired: false,
  active: active,
  revision: 1,
);
