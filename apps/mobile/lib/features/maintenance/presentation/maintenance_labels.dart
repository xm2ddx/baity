import '../../../l10n/maintenance_text.dart';
import '../domain/maintenance.dart';

String originLabel(RecommendationOrigin origin) => switch (origin) {
  RecommendationOrigin.manufacturer => MaintenanceText.originManufacturer,
  RecommendationOrigin.user => MaintenanceText.originUser,
  RecommendationOrigin.system => MaintenanceText.originSystem,
  RecommendationOrigin.unknown => MaintenanceText.originUnknown,
};

/// Reads the schedule back in words, so a user can check the plan without
/// decoding "month / 3".
String recurrenceLabel(MaintenancePlan plan) => switch (plan.recurrence) {
  RecurrenceKind.once => MaintenanceText.recurrenceOnce,
  RecurrenceKind.day => 'كل ${plan.intervalCount} يوم',
  RecurrenceKind.month => 'كل ${plan.intervalCount} شهر',
  RecurrenceKind.unknown => MaintenanceText.recurrenceUnknown,
};

String eventKindLabel(MaintenanceEventKind kind) => switch (kind) {
  MaintenanceEventKind.completed => MaintenanceText.eventCompleted,
  MaintenanceEventKind.skipped => MaintenanceText.eventSkipped,
  MaintenanceEventKind.repair => MaintenanceText.eventRepair,
  MaintenanceEventKind.replacement => MaintenanceText.eventReplacement,
  MaintenanceEventKind.note => MaintenanceText.eventNote,
  MaintenanceEventKind.unknown => MaintenanceText.originUnknown,
};

String maintenanceDate(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
