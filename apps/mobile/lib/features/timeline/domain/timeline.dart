import '../../../core/money.dart';

/// What happened in a home, newest first: maintenance done or skipped, money
/// spent, inspections closed. Read-only; each entry points at its own record.
enum TimelineKind {
  maintenance,
  expense,
  inspection,
  unknown;

  static TimelineKind fromCode(Object? code) => switch (code) {
    'maintenance' => TimelineKind.maintenance,
    'expense' => TimelineKind.expense,
    'inspection' => TimelineKind.inspection,
    _ => TimelineKind.unknown,
  };
}

class TimelineEvent {
  const TimelineEvent({
    required this.kind,
    required this.subkind,
    required this.occurredOn,
    required this.sortKey,
    required this.sourceId,
    this.assetName,
    this.title,
    this.money,
  });

  final TimelineKind kind;

  /// The server's own code inside the kind (`completed`, `purchase`,
  /// `move_in`…). Labels come from the app; an unknown code shows as generic.
  final String subkind;
  final DateTime occurredOn;
  final DateTime sortKey;
  final String sourceId;
  final String? assetName;
  final String? title;
  final Money? money;
}

/// The position after the last entry shown, for loading older ones.
class TimelineCursor {
  const TimelineCursor({
    required this.before,
    required this.beforeKey,
    required this.beforeId,
  });

  TimelineCursor.after(TimelineEvent event)
    : before = event.occurredOn,
      beforeKey = event.sortKey,
      beforeId = event.sourceId;

  final DateTime before;
  final DateTime beforeKey;
  final String beforeId;
}

abstract interface class TimelineRepository {
  Future<List<TimelineEvent>> list(
    String homeId, {
    TimelineCursor? after,
    int limit = 60,
  });
}
