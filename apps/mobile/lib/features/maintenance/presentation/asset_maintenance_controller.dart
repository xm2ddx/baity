import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../documents/domain/document.dart';
import '../../documents/domain/document_repository.dart';
import '../../homes/domain/home.dart';
import '../domain/maintenance.dart';
import '../domain/maintenance_repository.dart';

/// Plans and history for one appliance.
///
/// The origin of a plan is enforced here as well as on the server: a
/// manufacturer recommendation needs a source, and choosing that origin without
/// one is refused before a command is spent (§7).
class AssetMaintenanceController extends ChangeNotifier {
  AssetMaintenanceController({
    required this.repository,
    required this.evidence,
    required this.documents,
    required this.home,
    required this.assetId,
  });

  final MaintenanceRepository repository;
  final EvidenceRepository evidence;
  final DocumentRepository documents;
  final Home home;
  final String assetId;

  List<MaintenancePlan> plans = const [];
  List<MaintenanceEvent> history = const [];

  /// Documents that may back a manufacturer recommendation. Empty means the
  /// honest origin is unavailable, and the form says so instead of hiding it.
  List<Document> evidenceCandidates = const [];
  bool busy = false;
  bool loaded = false;
  String? error;

  /// How many occurrences the last generation created; shown once then cleared.
  int? generatedCount;
  bool _disposed = false;
  final _planKey = IdempotencyKey();
  final _evidenceKey = IdempotencyKey();

  bool get canManagePlans =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;
  bool get canRead =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  Future<bool> load() => _run(() async {});

  Future<bool> savePlan({
    required String title,
    required RecommendationOrigin origin,
    required RecurrenceKind recurrence,
    required DateTime anchorDate,
    required bool safetyRequired,
    int? intervalCount,
    String? evidenceDocumentId,
    MaintenancePlan? existing,
  }) => _run(() async {
    if (!canManagePlans) throw const AppFailure(FailureCode.denied);
    final clean = title.trim();
    if (clean.isEmpty || clean.runes.length > 120) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (origin == RecommendationOrigin.unknown ||
        recurrence == RecurrenceKind.unknown) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    // once carries no interval; a repeating plan must carry a positive one.
    if (recurrence.repeats != (intervalCount != null) ||
        (intervalCount != null && (intervalCount < 1 || intervalCount > 120))) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    if (origin.requiresEvidence &&
        (evidenceDocumentId == null || evidenceDocumentId.isEmpty)) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    // The source is recorded first: a plan that claims a manufacturer origin is
    // never written before the document it points at has been registered.
    String? sourceId;
    if (origin.requiresEvidence) {
      sourceId = await evidence.createEvidenceSource(
        home.id,
        evidenceDocumentId!,
        null,
        _evidenceKey.forPayload(jsonEncode([home.id, evidenceDocumentId])),
      );
      _evidenceKey.completed();
    }
    await repository.savePlan(
      home.id,
      assetId: assetId,
      title: clean,
      origin: origin,
      recurrence: recurrence,
      anchorDate: anchorDate,
      safetyRequired: safetyRequired,
      intervalCount: intervalCount,
      evidenceSourceId: sourceId,
      existing: existing,
      key: _planKey.forPayload(
        jsonEncode([
          home.id,
          assetId,
          clean,
          origin.code,
          recurrence.code,
          intervalCount,
          anchorDate.toIso8601String(),
          safetyRequired,
          existing?.id,
          existing?.revision,
        ]),
      ),
    );
    _planKey.completed();
  });

  Future<bool> deactivate(MaintenancePlan plan) => _run(() async {
    if (!canManagePlans) throw const AppFailure(FailureCode.denied);
    await repository.deactivatePlan(home.id, plan);
  });

  Future<bool> generate(MaintenancePlan plan, {int horizonDays = 180}) =>
      _run(() async {
        if (!canManagePlans) throw const AppFailure(FailureCode.denied);
        if (!plan.active) throw const AppFailure(FailureCode.conflict);
        generatedCount = await repository.generateTasks(
          home.id,
          plan,
          horizonDays: horizonDays,
        );
      });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    generatedCount = null;
    notifyListeners();
    try {
      await command();
      plans = await repository.plans(home.id, assetId: assetId);
      history = await repository.history(home.id, assetId);
      if (canManagePlans) {
        evidenceCandidates = (await documents.list(home.id))
            .where((document) => document.isUsable)
            .toList(growable: false);
      }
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
