import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';

/// In-memory inspection port with the server's rules that matter to the app:
/// revisions, finalized reports refusing change, corrections as new drafts,
/// and photos attached once per client id.
class FakeInspectionRepository implements InspectionRepository {
  /// True models a user the server gives nothing to (a viewer).
  bool denied = false;
  final reports = <String, InspectionReport>{};

  /// The rooms a new draft snapshots, in order: (id, name).
  List<(String, String)> rooms = [('room-1', 'الصالة'), ('room-2', 'المطبخ')];
  final roomNames = <String, String>{};

  /// What the server says about correcting a report once it is finalized.
  bool canCorrectFinalized = true;

  /// Report ids whose read fails, to model a compared report that is unavailable.
  final readFailures = <String>{};
  int failuresRemaining = 0;
  Object? failure;
  int _sequence = 0;

  // Requests are recorded before the call can fail.
  final startKeys = <String>[];
  final addKeys = <String>[];
  final correctionKeys = <String>[];
  final detailDrafts = <ReportDetailsDraft>[];
  final itemUpdates =
      <
        ({String itemId, ItemCondition condition, String? notes, int revision})
      >[];
  final attachRequests =
      <({String itemId, String documentId, String clientMediaId})>[];
  final removedMedia = <String>[];
  final finalized = <String>[];
  final deleted = <String>[];
  final _mediaByClientId = <String, String>{};

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  InspectionReport _draftOrThrow(String reportId) {
    final current = reports[reportId];
    if (current == null) throw const AppFailure(FailureCode.denied);
    if (current.state == InspectionState.finalized) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    return current;
  }

  @override
  Future<List<InspectionSummary>?> list(String homeId) => _maybeFail(() {
    if (denied) return null;
    final sorted = reports.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return [
      for (final report in sorted)
        InspectionSummary(
          id: report.id,
          kind: report.kind,
          state: report.state,
          createdAt: report.createdAt,
          finalizedAt: report.finalizedAt,
          correctsReportId: report.correctsReportId,
          createdByMe: report.createdByMe,
          items: report.items.length,
          notInspected: report.notInspectedCount,
          damaged: report.items.where((i) => i.condition.isDamage).length,
        ),
    ];
  });

  @override
  Future<InspectionReport?> read(String homeId, String reportId) =>
      _maybeFail(() {
        if (readFailures.contains(reportId)) throw Exception('unavailable');
        if (denied) return null;
        return reports[reportId];
      });

  @override
  Future<String> start(
    String homeId, {
    required InspectionKind kind,
    required String key,
    String? comparedReportId,
  }) {
    startKeys.add(key);
    return _maybeFail(() {
      final id = 'report-${++_sequence}';
      reports[id] = fakeReport(
        id,
        kind: kind,
        comparedReportId: comparedReportId,
        createdAt: DateTime.utc(2026, 9, 13, 8, _sequence),
        items: [
          for (var i = 0; i < rooms.length; i++)
            fakeItem('$id-item-$i', roomId: rooms[i].$1, roomName: rooms[i].$2),
        ],
      );
      return id;
    });
  }

  @override
  Future<int> updateDetails(
    String homeId,
    InspectionReport report,
    ReportDetailsDraft draft,
  ) {
    detailDrafts.add(draft);
    return _maybeFail(() {
      final current = _draftOrThrow(report.id);
      if (report.revision != current.revision) {
        throw const AppFailure(FailureCode.conflict);
      }
      reports[report.id] = rebuildReport(
        current,
        details: draft,
        revision: current.revision + 1,
      );
      return current.revision + 1;
    });
  }

  @override
  Future<String> addItem(
    String homeId,
    String reportId, {
    required String roomId,
    required String key,
    String? assetId,
  }) {
    addKeys.add(key);
    return _maybeFail(() {
      final current = _draftOrThrow(reportId);
      final id = '$reportId-added-${++_sequence}';
      reports[reportId] = rebuildReport(
        current,
        items: [
          ...current.items,
          fakeItem(id, roomId: roomId, roomName: roomNames[roomId] ?? roomId),
        ],
      );
      return id;
    });
  }

  @override
  Future<int> updateItem(
    String homeId,
    String reportId,
    InspectionItem item, {
    required ItemCondition condition,
    String? notes,
  }) {
    itemUpdates.add((
      itemId: item.id,
      condition: condition,
      notes: notes,
      revision: item.revision,
    ));
    return _maybeFail(() {
      final current = _draftOrThrow(reportId);
      final stored = current.items.firstWhere((i) => i.id == item.id);
      if (stored.revision != item.revision) {
        throw const AppFailure(FailureCode.conflict);
      }
      reports[reportId] = rebuildReport(
        current,
        items: [
          for (final existing in current.items)
            existing.id == item.id
                ? fakeItem(
                    existing.id,
                    roomId: existing.roomId,
                    roomName: existing.roomName,
                    condition: condition,
                    notes: notes,
                    revision: existing.revision + 1,
                    media: existing.media,
                  )
                : existing,
        ],
      );
      return stored.revision + 1;
    });
  }

  @override
  Future<String> attachMedia(
    String homeId,
    String reportId, {
    required String itemId,
    required String documentId,
    required String clientMediaId,
  }) {
    attachRequests.add((
      itemId: itemId,
      documentId: documentId,
      clientMediaId: clientMediaId,
    ));
    return _maybeFail(() {
      final existing = _mediaByClientId[clientMediaId];
      if (existing != null) return existing;
      final current = _draftOrThrow(reportId);
      final id = 'media-${++_sequence}';
      _mediaByClientId[clientMediaId] = id;
      reports[reportId] = rebuildReport(
        current,
        items: [
          for (final item in current.items)
            item.id == itemId
                ? fakeItem(
                    item.id,
                    roomId: item.roomId,
                    roomName: item.roomName,
                    condition: item.condition,
                    notes: item.notes,
                    revision: item.revision,
                    media: [
                      ...item.media,
                      fakeMedia(
                        id,
                        documentId: documentId,
                        state: DocumentState.quarantined,
                      ),
                    ],
                  )
                : item,
        ],
      );
      return id;
    });
  }

  @override
  Future<void> removeMedia(
    String homeId,
    String reportId,
    InspectionMedia media,
  ) {
    removedMedia.add(media.id);
    return _maybeFail(() {
      final current = _draftOrThrow(reportId);
      reports[reportId] = rebuildReport(
        current,
        items: [
          for (final item in current.items)
            fakeItem(
              item.id,
              roomId: item.roomId,
              roomName: item.roomName,
              condition: item.condition,
              notes: item.notes,
              revision: item.revision,
              media: [
                for (final kept in item.media)
                  if (kept.id != media.id) kept,
              ],
            ),
        ],
      );
    });
  }

  @override
  Future<DateTime> finalize(String homeId, InspectionReport report) {
    finalized.add(report.id);
    return _maybeFail(() {
      final current = _draftOrThrow(report.id);
      if (report.revision != current.revision) {
        throw const AppFailure(FailureCode.conflict);
      }
      if (current.items.isEmpty ||
          current.pendingMediaCount > 0 ||
          current.unusableMediaCount > 0) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      final at = DateTime.utc(2026, 9, 13, 9);
      reports[report.id] = rebuildReport(
        current,
        state: InspectionState.finalized,
        finalizedAt: at,
        revision: current.revision + 1,
        canEdit: false,
        canCorrect: canCorrectFinalized,
      );
      return at;
    });
  }

  @override
  Future<String> startCorrection(
    String homeId,
    String reportId, {
    required String key,
  }) {
    correctionKeys.add(key);
    return _maybeFail(() {
      final original = reports[reportId]!;
      final id = 'report-${++_sequence}';
      reports[id] = fakeReport(
        id,
        kind: original.kind,
        correctsReportId: original.id,
        comparedReportId: original.comparedReportId,
        createdAt: DateTime.utc(2026, 9, 13, 10, _sequence),
        items: [
          for (final item in original.items)
            fakeItem(
              '$id-${item.id}',
              roomId: item.roomId,
              roomName: item.roomName,
              condition: item.condition,
              notes: item.notes,
              media: item.media,
            ),
        ],
      );
      return id;
    });
  }

  @override
  Future<void> deleteDraft(String homeId, InspectionReport report) {
    deleted.add(report.id);
    return _maybeFail(() {
      _draftOrThrow(report.id);
      reports.remove(report.id);
    });
  }
}

InspectionMedia fakeMedia(
  String id, {
  String documentId = 'doc-1',
  DocumentState state = DocumentState.ready,
  bool readable = true,
  String? title = 'الصالة — صورة معاينة',
}) => InspectionMedia(
  id: id,
  documentId: documentId,
  title: readable ? title : null,
  state: state,
  readable: readable,
  receivedAt: DateTime.utc(2026, 9, 13, 8, 30),
);

InspectionItem fakeItem(
  String id, {
  String? roomId = 'room-1',
  String roomName = 'الصالة',
  String? assetName,
  ItemCondition condition = ItemCondition.notInspected,
  String? notes,
  int revision = 1,
  List<InspectionMedia> media = const [],
}) => InspectionItem(
  id: id,
  roomId: roomId,
  roomName: roomName,
  assetName: assetName,
  condition: condition,
  notes: notes,
  revision: revision,
  media: media,
);

InspectionReport fakeReport(
  String id, {
  InspectionKind kind = InspectionKind.periodic,
  InspectionState state = InspectionState.draft,
  List<InspectionItem>? items,
  bool? canEdit,
  bool canCorrect = false,
  DateTime? createdAt,
  DateTime? finalizedAt,
  String? correctsReportId,
  String? comparedReportId,
  String? electricityKwh,
  int revision = 1,
}) => InspectionReport(
  id: id,
  kind: kind,
  state: state,
  createdAt: createdAt ?? DateTime.utc(2026, 9, 13, 8),
  finalizedAt: finalizedAt,
  createdByMe: true,
  correctsReportId: correctsReportId,
  comparedReportId: comparedReportId,
  electricityKwh: electricityKwh,
  revision: revision,
  canEdit: canEdit ?? state == InspectionState.draft,
  canCorrect: canCorrect,
  items: items ?? [fakeItem('item-1')],
);

InspectionReport rebuildReport(
  InspectionReport r, {
  InspectionState? state,
  DateTime? finalizedAt,
  int? revision,
  bool? canEdit,
  bool? canCorrect,
  List<InspectionItem>? items,
  ReportDetailsDraft? details,
}) {
  final nextItems = items ?? r.items;
  return InspectionReport(
    id: r.id,
    kind: r.kind,
    state: state ?? r.state,
    createdAt: r.createdAt,
    finalizedAt: finalizedAt ?? r.finalizedAt,
    createdByMe: r.createdByMe,
    correctsReportId: r.correctsReportId,
    comparedReportId: r.comparedReportId,
    electricityKwh: details == null ? r.electricityKwh : details.electricityKwh,
    waterM3: details == null ? r.waterM3 : details.waterM3,
    keysCount: details == null ? r.keysCount : details.keysCount,
    remotesCount: details == null ? r.remotesCount : details.remotesCount,
    notes: details == null ? r.notes : details.notes,
    revision: revision ?? r.revision,
    expectedMediaCount: nextItems.fold(
      0,
      (sum, item) => sum + item.media.length,
    ),
    canEdit: canEdit ?? r.canEdit,
    canCorrect: canCorrect ?? r.canCorrect,
    items: nextItems,
  );
}
