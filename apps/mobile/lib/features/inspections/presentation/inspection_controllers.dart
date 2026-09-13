import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../../l10n/inspection_text.dart';
import '../../homes/domain/home.dart';
import '../domain/inspection.dart';

/// The list of a home's inspections and the way to start one.
class InspectionsController extends ChangeNotifier {
  InspectionsController({required this.repository, required this.home});

  final InspectionRepository repository;
  final Home home;

  List<InspectionSummary> summaries = const [];
  bool busy = false;
  bool loaded = false;
  bool denied = false;
  String? error;
  bool _disposed = false;
  final _startKey = IdempotencyKey();

  bool get canStart => loaded && !denied && home.role != HomeRole.viewer;

  List<InspectionSummary> get finalized => [
    for (final summary in summaries)
      if (summary.state == InspectionState.finalized) summary,
  ];

  Future<bool> load() => _run(() async {});

  /// Returns the new report's id, or null when it was not started.
  ///
  /// The id is returned even if refreshing the list afterwards fails: the
  /// report exists, and hiding it would invite a second, duplicate start.
  Future<String?> start(InspectionKind kind, {String? comparedReportId}) async {
    String? started;
    await _run(() async {
      if (!canStart) throw const AppFailure(FailureCode.denied);
      if (kind == InspectionKind.unknown) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      started = await repository.start(
        home.id,
        kind: kind,
        comparedReportId: comparedReportId,
        key: _startKey.forPayload(
          jsonEncode([home.id, kind.code, comparedReportId]),
        ),
      );
      _startKey.completed();
    });
    return started;
  }

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      final result = await repository.list(home.id);
      summaries = result ?? const [];
      denied = result == null;
      loaded = true;
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// A refusal the app can explain better than a generic failure message.
class _Refusal implements Exception {
  const _Refusal(this.message);

  final String message;
}

/// One report: its readings, its checklist and photos, and closing or
/// correcting it.
class InspectionReportController extends ChangeNotifier {
  InspectionReportController({
    required this.repository,
    required this.home,
    required this.reportId,
  });

  final InspectionRepository repository;
  final Home home;
  final String reportId;

  InspectionReport? report;

  /// The report this one is compared with, when there is one and it can be read.
  InspectionReport? compared;
  bool comparedUnavailable = false;
  bool busy = false;
  bool loaded = false;
  bool denied = false;
  bool deleted = false;
  String? error;
  bool _disposed = false;
  final _addKey = IdempotencyKey();
  final _correctionKey = IdempotencyKey();
  final _mediaKey = IdempotencyKey();

  bool get canEdit => loaded && !denied && (report?.canEdit ?? false);
  bool get canCorrect => loaded && !denied && (report?.canCorrect ?? false);

  Future<bool> load() => _run(() async {});

  Future<bool> saveDetails({
    required String electricity,
    required String water,
    required String keys,
    required String remotes,
    required String notes,
  }) => _run(() async {
    final current = _editable();
    final cleanElectricity = normalizeReading(electricity);
    final cleanWater = normalizeReading(water);
    final keysCount = _count(keys);
    final remotesCount = _count(remotes);
    final cleanNotes = notes.trim();
    if (cleanElectricity == null ||
        cleanWater == null ||
        !keysCount.valid ||
        !remotesCount.valid ||
        cleanNotes.runes.length > 4000) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.updateDetails(
      home.id,
      current,
      ReportDetailsDraft(
        electricityKwh: cleanElectricity.isEmpty ? null : cleanElectricity,
        waterM3: cleanWater.isEmpty ? null : cleanWater,
        keysCount: keysCount.value,
        remotesCount: remotesCount.value,
        notes: cleanNotes.isEmpty ? null : cleanNotes,
      ),
    );
  });

  Future<bool> setCondition(
    InspectionItem item,
    ItemCondition condition,
    String notes,
  ) => _run(() async {
    final current = _editable();
    final cleanNotes = notes.trim();
    if (condition == ItemCondition.unknown || cleanNotes.runes.length > 2000) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.updateItem(
      home.id,
      current.id,
      item,
      condition: condition,
      notes: cleanNotes.isEmpty ? null : cleanNotes,
    );
  });

  Future<bool> addRoom(String roomId) => _run(() async {
    final current = _editable();
    await repository.addItem(
      home.id,
      current.id,
      roomId: roomId,
      key: _addKey.forPayload(jsonEncode([home.id, current.id, roomId])),
    );
    _addKey.completed();
  });

  /// Attaches an already uploaded document to [item]. Retrying the same pair
  /// reuses one client id, so a photo is never attached twice.
  Future<bool> attachPhoto(InspectionItem item, String documentId) =>
      _run(() async {
        final current = _editable();
        await repository.attachMedia(
          home.id,
          current.id,
          itemId: item.id,
          documentId: documentId,
          clientMediaId: _mediaKey.forPayload(
            jsonEncode([current.id, item.id, documentId]),
          ),
        );
        _mediaKey.completed();
      });

  Future<bool> removePhoto(InspectionMedia media) => _run(() async {
    final current = _editable();
    await repository.removeMedia(home.id, current.id, media);
  });

  Future<bool> finalize() => _run(() async {
    final current = _editable();
    // The server refuses too; checking here saves a round trip and says why.
    if (current.items.isEmpty) throw const AppFailure(FailureCode.invalidInput);
    if (current.unusableMediaCount > 0) {
      throw _Refusal(InspectionText.photosUnusable(current.unusableMediaCount));
    }
    if (current.pendingMediaCount > 0) {
      throw _Refusal(
        InspectionText.photosPending(
          current.pendingMediaCount,
          current.mediaCount,
        ),
      );
    }
    await repository.finalize(home.id, current);
  });

  /// Returns the new correction draft's id, or null when none was started.
  Future<String?> startCorrection() async {
    String? created;
    await _run(() async {
      final current = report;
      if (!canCorrect || current == null) {
        throw const AppFailure(FailureCode.denied);
      }
      created = await repository.startCorrection(
        home.id,
        current.id,
        key: _correctionKey.forPayload(current.id),
      );
      _correctionKey.completed();
    });
    return created;
  }

  Future<bool> deleteDraft() async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await repository.deleteDraft(home.id, _editable());
      deleted = true;
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  InspectionReport _editable() {
    final current = report;
    if (!loaded || current == null) {
      throw const AppFailure(FailureCode.unavailable);
    }
    if (!current.canEdit) throw const AppFailure(FailureCode.denied);
    return current;
  }

  static ({bool valid, int? value}) _count(String text) {
    final normalized = normalizeReading(text);
    if (normalized == null || normalized.contains('.')) {
      return (valid: false, value: null);
    }
    if (normalized.isEmpty) return (valid: true, value: null);
    final value = int.parse(normalized);
    return value <= 1000
        ? (valid: true, value: value)
        : (valid: false, value: null);
  }

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      final result = await repository.read(home.id, reportId);
      report = result;
      denied = result == null;
      // Only a successful read marks the report as loaded.
      loaded = true;
      await _loadCompared(result?.comparedReportId);
      return true;
    } on _Refusal catch (refusal) {
      error = refusal.message;
      return false;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  /// A compared report that cannot be read must not hide the report itself.
  Future<void> _loadCompared(String? comparedId) async {
    if (comparedId == null) {
      compared = null;
      comparedUnavailable = false;
      return;
    }
    if (compared?.id == comparedId) return;
    try {
      compared = await repository.read(home.id, comparedId);
      comparedUnavailable = compared == null;
    } catch (_) {
      compared = null;
      comparedUnavailable = true;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
