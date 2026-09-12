import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../homes/domain/home.dart';
import '../domain/warranty.dart';
import '../domain/warranty_repository.dart';

class WarrantyController extends ChangeNotifier {
  WarrantyController({
    required this.repository,
    required this.home,
    required this.assetId,
  });
  final WarrantyRepository repository;
  final Home home;
  final String assetId;
  List<Warranty> records = const [];
  bool busy = false, _disposed = false;
  String? error;
  final _saveKey = IdempotencyKey(), _deleteKey = IdempotencyKey();
  bool get canEdit =>
      [HomeRole.owner, HomeRole.admin, HomeRole.member].contains(home.role);
  bool get canDelete => [HomeRole.owner, HomeRole.admin].contains(home.role);

  Future<void> load() async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    await _read();
    busy = false;
    if (!_disposed) notifyListeners();
  }

  Future<void> _read() async {
    try {
      if (!canEdit) throw const AppFailure(FailureCode.denied);
      final rows = await repository.list(home.id, assetId);
      if (!_disposed) records = List.unmodifiable(rows);
    } catch (failure) {
      if (!_disposed) {
        records = const [];
        error = failureMessage(failure);
      }
    }
  }

  /// A confirmed write closes the form even if its subsequent refresh fails.
  /// An uncertain write keeps the same key and draft available for safe retry.
  Future<bool> save(
    WarrantyDraft draft, {
    Warranty? existing,
  }) => _write(() async {
    if (!canEdit) throw const AppFailure(FailureCode.denied);
    final fields = draft.fields();
    final key = _saveKey.forPayload(
      jsonEncode([home.id, assetId, existing?.id, existing?.revision, fields]),
    );
    await repository.save(home.id, assetId, fields, key, existing: existing);
    _saveKey.completed();
  });

  Future<bool> delete(Warranty warranty) => _write(() async {
    if (!canDelete) throw const AppFailure(FailureCode.denied);
    final key = _deleteKey.forPayload(
      jsonEncode([home.id, warranty.id, warranty.revision]),
    );
    await repository.delete(home.id, warranty, key);
    _deleteKey.completed();
  });

  Future<bool> _write(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      if (_disposed) return false;
      await _read();
      return !_disposed;
    } catch (failure) {
      if (!_disposed) {
        error = failureMessage(failure);
        if (failure is AppFailure && failure.code == FailureCode.denied) {
          records = const [];
        }
      }
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    records = const [];
    super.dispose();
  }
}
