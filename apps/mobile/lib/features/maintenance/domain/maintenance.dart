/// Where a schedule came from. The three origins never blend: a general
/// suggestion must not appear as something the manufacturer asked for (§7).
enum RecommendationOrigin {
  manufacturer,
  user,
  system,
  unknown;

  static RecommendationOrigin fromCode(Object? code) => switch (code) {
    'MANUFACTURER_RECOMMENDED' => RecommendationOrigin.manufacturer,
    'USER_DEFINED' => RecommendationOrigin.user,
    'SYSTEM_SUGGESTED' => RecommendationOrigin.system,
    _ => RecommendationOrigin.unknown,
  };

  String? get code => switch (this) {
    RecommendationOrigin.manufacturer => 'MANUFACTURER_RECOMMENDED',
    RecommendationOrigin.user => 'USER_DEFINED',
    RecommendationOrigin.system => 'SYSTEM_SUGGESTED',
    RecommendationOrigin.unknown => null,
  };

  /// The server refuses this origin without a source, so the form must collect one.
  bool get requiresEvidence => this == RecommendationOrigin.manufacturer;
}

enum RecurrenceKind {
  once,
  day,
  month,
  unknown;

  static RecurrenceKind fromCode(Object? code) => switch (code) {
    'once' => RecurrenceKind.once,
    'day' => RecurrenceKind.day,
    'month' => RecurrenceKind.month,
    _ => RecurrenceKind.unknown,
  };

  String? get code => this == RecurrenceKind.unknown ? null : name;

  bool get repeats =>
      this == RecurrenceKind.day || this == RecurrenceKind.month;
}

enum TaskStatus {
  open,
  completed,
  skipped,
  cancelled,
  unknown;

  static TaskStatus fromCode(Object? code) => switch (code) {
    'open' => TaskStatus.open,
    'completed' => TaskStatus.completed,
    'skipped' => TaskStatus.skipped,
    'cancelled' => TaskStatus.cancelled,
    _ => TaskStatus.unknown,
  };

  String? get code => this == TaskStatus.unknown ? null : name;
}

enum MaintenanceEventKind {
  completed,
  skipped,
  repair,
  replacement,
  note,
  unknown;

  static MaintenanceEventKind fromCode(Object? code) => switch (code) {
    'completed' => MaintenanceEventKind.completed,
    'skipped' => MaintenanceEventKind.skipped,
    'repair' => MaintenanceEventKind.repair,
    'replacement' => MaintenanceEventKind.replacement,
    'note' => MaintenanceEventKind.note,
    _ => MaintenanceEventKind.unknown,
  };
}

class MaintenancePlan {
  const MaintenancePlan({
    required this.id,
    required this.assetId,
    required this.title,
    required this.origin,
    required this.hasEvidence,
    required this.recurrence,
    required this.anchorDate,
    required this.scheduleVersion,
    required this.safetyRequired,
    required this.active,
    required this.revision,
    this.intervalCount,
  });

  final String id;
  final String assetId;
  final String title;
  final RecommendationOrigin origin;

  /// Whether a source is attached. A manufacturer plan without one cannot exist,
  /// so this doubles as the badge the list shows.
  final bool hasEvidence;
  final RecurrenceKind recurrence;
  final int? intervalCount;
  final DateTime anchorDate;

  /// The rule set that produced the dates. History keeps the version it was
  /// generated under, so changing the rules later never rewrites the past.
  final String scheduleVersion;
  final bool safetyRequired;
  final bool active;
  final int revision;
}

class MaintenanceTask {
  const MaintenanceTask({
    required this.id,
    required this.assetId,
    required this.title,
    required this.dueOn,
    required this.status,
    required this.safetyRequired,
    required this.revision,
    required this.overdue,
    this.planId,
  });

  final String id;
  final String? planId;
  final String assetId;
  final String title;
  final DateTime dueOn;
  final TaskStatus status;
  final bool safetyRequired;
  final int revision;

  /// Decided by the server against its own clock, never by the device's.
  final bool overdue;

  bool get isOpen => status == TaskStatus.open;
}

class MaintenanceEvent {
  const MaintenanceEvent({
    required this.id,
    required this.kind,
    required this.performedOn,
    this.taskId,
    this.performedByLabel,
    this.notes,
    this.skippedReason,
  });

  final String id;
  final String? taskId;
  final MaintenanceEventKind kind;
  final DateTime performedOn;
  final String? performedByLabel;
  final String? notes;

  /// Present only on a skip, and required there: a skip without a reason is not
  /// recorded at all.
  final String? skippedReason;
}
