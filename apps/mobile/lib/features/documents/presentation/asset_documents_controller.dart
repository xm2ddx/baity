import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../homes/domain/home.dart';
import '../domain/document.dart';
import '../domain/document_repository.dart';

/// Documents attached to one asset, plus the candidates that may still be
/// attached. A candidate is a document the caller can already read: linking
/// never widens who may read a file, so the list offers nothing new (§20).
class AssetDocumentsController extends ChangeNotifier {
  AssetDocumentsController({
    required this.repository,
    required this.home,
    required this.assetId,
  });

  final DocumentRepository repository;
  final Home home;
  final String assetId;

  List<Document> linked = const [];
  List<Document> candidates = const [];
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;

  bool get canLink =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;

  /// Only an owner or an admin may detach, matching the server command.
  bool get canUnlink =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;

  Future<bool> load() => _run(() async {
    loaded = true;
  });

  Future<bool> link(Document document) => _run(() async {
    if (!canLink) throw const AppFailure(FailureCode.denied);
    if (!document.isUsable) throw const AppFailure(FailureCode.invalidInput);
    await repository.linkToAsset(home.id, document.id, assetId);
  });

  Future<bool> unlink(Document document) => _run(() async {
    if (!canUnlink) throw const AppFailure(FailureCode.denied);
    await repository.unlinkFromAsset(home.id, document.id, assetId);
  });

  Future<bool> _run(Future<void> Function() command) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      // Both lists are re-read from the server after every change: the link table
      // is not readable directly, so a local guess could not be verified.
      linked = await repository.listForAsset(home.id, assetId);
      final linkedIds = {for (final document in linked) document.id};
      candidates = (await repository.list(home.id))
          .where(
            (document) => document.isUsable && !linkedIds.contains(document.id),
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
