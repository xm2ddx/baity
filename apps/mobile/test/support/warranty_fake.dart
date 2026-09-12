import 'dart:async';

import 'package:bayti/features/warranties/domain/warranty.dart';
import 'package:bayti/features/warranties/domain/warranty_repository.dart';

class FakeWarrantyRepository implements WarrantyRepository {
  List<Warranty> rows = [];
  Object? readFailure, writeFailure;
  Completer<List<Warranty>>? pendingRead;
  Completer<void>? pendingWrite;
  int reads = 0, saves = 0, deletes = 0;
  final keys = <String>[];
  Map<String, Object?>? lastFields;
  @override
  Future<List<Warranty>> list(String homeId, String assetId) async {
    reads++;
    if (readFailure != null) throw readFailure!;
    return pendingRead?.future ?? rows;
  }

  @override
  Future<void> save(
    String homeId,
    String assetId,
    Map<String, Object?> fields,
    String key, {
    Warranty? existing,
  }) async {
    saves++;
    keys.add(key);
    lastFields = fields;
    if (writeFailure != null) throw writeFailure!;
    if (pendingWrite != null) await pendingWrite!.future;
    final record = Warranty(
      id: existing?.id ?? 'warranty-$saves',
      revision: (existing?.revision ?? 0) + 1,
      verification: fields['user_confirmed'] == true
          ? 'user_verified'
          : 'unverified',
      draft: WarrantyDraft(
        coverageScope: fields['coverage_scope']! as String,
        term: WarrantyTerm.fromCode(fields['term_kind']),
      ),
    );
    rows = [...rows.where((row) => row.id != record.id), record];
  }

  @override
  Future<void> delete(String homeId, Warranty warranty, String key) async {
    deletes++;
    keys.add(key);
    if (writeFailure != null) throw writeFailure!;
    rows = rows.where((row) => row.id != warranty.id).toList();
  }

  final evidenceRows = <String, List<WarrantyEvidence>>{};
  final attachments = <String>[];
  final attachKeys = <String>[];
  Object? evidenceFailure, attachFailure;
  String? lastLocator;

  @override
  Future<List<WarrantyEvidence>> evidence(
    String homeId,
    String warrantyId,
  ) async {
    if (evidenceFailure != null) throw evidenceFailure!;
    return evidenceRows[warrantyId] ?? const [];
  }

  @override
  Future<void> attachEvidence(
    String homeId,
    Warranty warranty,
    String documentId,
    String? locator,
    String key,
  ) async {
    attachKeys.add(key);
    if (attachFailure != null) throw attachFailure!;
    lastLocator = locator;
    attachments.add(documentId);
    evidenceRows
        .putIfAbsent(warranty.id, () => [])
        .add(
          WarrantyEvidence(
            documentId: documentId,
            title: 'مستند $documentId',
            locator: locator,
          ),
        );
  }
}
