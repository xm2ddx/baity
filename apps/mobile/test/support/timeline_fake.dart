import 'package:bayti/core/money.dart';
import 'package:bayti/features/timeline/domain/timeline.dart';

/// In-memory timeline that pages with the same (date, key, id) cursor rule as
/// `list_home_timeline`, so paging bugs show up in widget tests.
class FakeTimelineRepository implements TimelineRepository {
  final List<TimelineEvent> rows = [];
  final requests = <TimelineCursor?>[];
  Object? failure;

  @override
  Future<List<TimelineEvent>> list(
    String homeId, {
    TimelineCursor? after,
    int limit = 60,
  }) async {
    requests.add(after);
    final pending = failure;
    if (pending != null) throw pending;
    final sorted = [...rows]..sort(_newestFirst);
    final visible = after == null
        ? sorted
        : sorted.where((row) => _newestFirst(row, _asEvent(after)) > 0);
    return visible.take(limit).toList(growable: false);
  }

  static TimelineEvent _asEvent(TimelineCursor cursor) => TimelineEvent(
    kind: TimelineKind.unknown,
    subkind: '',
    occurredOn: cursor.before,
    sortKey: cursor.beforeKey,
    sourceId: cursor.beforeId,
  );

  static int _newestFirst(TimelineEvent a, TimelineEvent b) {
    final byDate = b.occurredOn.compareTo(a.occurredOn);
    if (byDate != 0) return byDate;
    final byKey = b.sortKey.compareTo(a.sortKey);
    if (byKey != 0) return byKey;
    return b.sourceId.compareTo(a.sourceId);
  }
}

TimelineEvent fakeTimelineEvent(
  String id, {
  TimelineKind kind = TimelineKind.expense,
  String subkind = 'maintenance',
  DateTime? on,
  String? assetName,
  String? title,
  String? amount = '450.0000',
}) => TimelineEvent(
  kind: kind,
  subkind: subkind,
  occurredOn: on ?? DateTime(2026, 9, 1),
  sortKey: (on ?? DateTime(2026, 9, 1)).add(const Duration(hours: 10)),
  sourceId: id,
  assetName: assetName,
  title: title,
  money: kind == TimelineKind.expense && amount != null
      ? Money.fromServer(amount, 'SAR')
      : null,
);
