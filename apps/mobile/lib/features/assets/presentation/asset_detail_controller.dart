import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../homes/domain/home.dart';
import '../domain/asset.dart';
import '../domain/asset_repository.dart';

/// One appliance: its fields, its identifiers and its template properties.
/// Every write reloads from the server, because revision numbers and lifecycle
/// are decided there and a local guess would drift.
class AssetDetailController extends ChangeNotifier {
  AssetDetailController({
    required this.repository,
    required this.home,
    required this.assetId,
    required this.category,
  });

  final AssetRepository repository;
  final Home home;
  final String assetId;
  final AssetCategory? category;

  AssetDetail? detail;
  bool busy = false;
  String? error;

  /// Set when the server reports the same identifier value elsewhere in this home.
  /// It is shown once and cleared; it never blocks the write.
  bool duplicateIdentifierWarning = false;
  bool deleted = false;
  bool _disposed = false;

  bool get canEdit =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;
  bool get canManage =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;

  Future<bool> load() => _run(() async {}, reload: true);

  Future<bool> updateFields({
    String? name,
    String? brand,
    String? model,
    DateTime? purchasedOn,
    AssetCondition? condition,
    String? roomId,
  }) => _run(() async {
    final current = detail;
    if (current == null) throw const AppFailure(FailureCode.unavailable);
    final clean = name?.trim();
    if (clean != null && (clean.isEmpty || clean.runes.length > 80)) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    // A purchase date in the future is a typo; the server refuses it too, but the
    // user deserves the answer without a round trip.
    if (purchasedOn != null && purchasedOn.isAfter(DateTime.now())) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.updateAsset(
      home.id,
      current.asset,
      name: clean,
      brand: brand?.trim(),
      model: model?.trim(),
      purchasedOn: purchasedOn,
      condition: condition,
      roomId: roomId,
    );
  });

  Future<bool> addIdentifier(IdentifierKind kind, String value) =>
      _run(() async {
        final clean = value.trim();
        if (clean.isEmpty || clean.runes.length > 120) {
          throw const AppFailure(FailureCode.invalidInput);
        }
        duplicateIdentifierWarning = await repository.addIdentifier(
          home.id,
          assetId,
          kind,
          clean,
        );
      });

  Future<bool> removeIdentifier(String identifierId) =>
      _run(() => repository.removeIdentifier(home.id, identifierId));

  Future<bool> setProperties(Map<String, String> properties) => _run(() async {
    final current = detail;
    if (current == null) throw const AppFailure(FailureCode.unavailable);
    final allowed = category?.allowedKeys ?? const <String>[];
    final cleaned = <String, String>{};
    for (final entry in properties.entries) {
      final value = entry.value.trim();
      if (value.isEmpty) continue;
      if (!allowed.contains(entry.key) || value.runes.length > 200) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      cleaned[entry.key] = value;
    }
    await repository.setMetadata(home.id, current.asset, cleaned);
  });

  Future<bool> replaceWith(String replacementId) => _run(() async {
    final current = detail;
    if (current == null || replacementId == assetId) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.replaceAsset(home.id, current.asset, replacementId);
  });

  Future<bool> retire() => _run(() async {
    final current = detail;
    if (current == null) throw const AppFailure(FailureCode.unavailable);
    await repository.retireAsset(home.id, current.asset);
  });

  /// Deletion removes history, so the screen closes instead of reloading a row
  /// that no longer exists.
  Future<bool> delete() => _run(() async {
    await repository.deleteAsset(home.id, assetId);
    deleted = true;
  }, reload: false);

  Future<bool> _run(
    Future<void> Function() command, {
    bool reload = true,
  }) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    duplicateIdentifierWarning = false;
    notifyListeners();
    try {
      await command();
      if (reload) detail = await repository.asset(home.id, assetId);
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
