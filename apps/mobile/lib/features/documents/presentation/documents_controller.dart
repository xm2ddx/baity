import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../homes/domain/home.dart';
import '../domain/document.dart';
import '../domain/document_repository.dart';

/// Documents of one home.
///
/// Three states are kept apart deliberately: intake switched off by the
/// operator, a load that failed, and a home that genuinely has no documents.
/// Collapsing them would let the app imply "nothing here" when the truth is
/// "we could not look" (§43).
class DocumentsController extends ChangeNotifier {
  DocumentsController({required this.repository, required this.home});

  final DocumentRepository repository;
  final Home home;

  List<Document> documents = const [];
  bool intakeEnabled = false;
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;

  bool get canDelete =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;

  /// Members add their own documents; a viewer only reads (AUTHORIZATION.md).
  bool get canUpload => home.role != HomeRole.viewer;
  bool get canLink =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  /// Documents that may be attached to something: a file still being scanned is
  /// not offered, and neither is a rejected one.
  List<Document> get linkable =>
      documents.where((document) => document.isUsable).toList(growable: false);

  Future<bool> load() => _run(() async {
    intakeEnabled = await repository.intakeEnabled();
    documents = await repository.list(home.id);
    loaded = true;
  });

  Future<bool> delete(Document document) => _run(() async {
    if (!canDelete) throw const AppFailure(FailureCode.denied);
    await repository.delete(home.id, document);
    documents = await repository.list(home.id);
  });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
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
