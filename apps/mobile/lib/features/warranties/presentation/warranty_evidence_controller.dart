import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../documents/domain/document.dart';
import '../../documents/domain/document_repository.dart';
import '../../homes/domain/home.dart';
import '../domain/warranty.dart';
import '../domain/warranty_repository.dart';

/// Evidence for one warranty record.
///
/// Two rules from the server are mirrored here so the screen can state them
/// before the user acts: only a cleared document may be attached, and editing
/// the warranty afterwards drops the evidence, because a source that no longer
/// matches the record is worse than no source at all.
class WarrantyEvidenceController extends ChangeNotifier {
  WarrantyEvidenceController({
    required this.repository,
    required this.documents,
    required this.home,
    required this.warranty,
  });

  final WarrantyRepository repository;
  final DocumentRepository documents;
  final Home home;

  /// The record as the list knew it. Its revision is what the attach command
  /// carries; it is never refreshed in place — see [completed].
  final Warranty warranty;

  List<WarrantyEvidence> attached = const [];
  List<Document> candidates = const [];
  bool busy = false;
  bool loaded = false;

  /// Set once an attachment succeeded. The server bumped the warranty revision,
  /// so the copy held here is stale: the screen closes and the list reloads
  /// rather than sending a second command with a revision that no longer exists.
  bool completed = false;
  String? error;
  bool _disposed = false;
  final _attachKey = IdempotencyKey();

  bool get canAttach =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  Future<bool> load() => _run(() async {
    loaded = true;
  });

  Future<bool> attach(Document document, {String locator = ''}) => _run(
    () async {
      if (!canAttach) throw const AppFailure(FailureCode.denied);
      if (completed) throw const AppFailure(FailureCode.conflict);
      if (!document.isUsable) throw const AppFailure(FailureCode.invalidInput);
      final trimmed = locator.trim();
      if (trimmed.runes.length > 200) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      final key = _attachKey.forPayload(
        jsonEncode([
          home.id,
          warranty.id,
          warranty.revision,
          document.id,
          trimmed,
        ]),
      );
      await repository.attachEvidence(
        home.id,
        warranty,
        document.id,
        trimmed.isEmpty ? null : trimmed,
        key,
      );
      _attachKey.completed();
      completed = true;
    },
  );

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      attached = await repository.evidence(home.id, warranty.id);
      final attachedIds = {
        for (final evidence in attached) evidence.documentId,
      };
      candidates = (await documents.list(home.id))
          .where(
            (document) =>
                document.isUsable && !attachedIds.contains(document.id),
          )
          .toList(growable: false);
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
