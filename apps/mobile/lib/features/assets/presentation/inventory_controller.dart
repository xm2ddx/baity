import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../../../core/idempotency.dart';
import '../../homes/domain/home.dart';
import '../domain/asset.dart';
import '../domain/asset_repository.dart';

/// The inventory of one home: rooms, appliances, and what the current role is
/// allowed to see. A VIEWER never loads the raw list — it loads the projection,
/// which is a different server command, not a filtered version of the same one.
class InventoryController extends ChangeNotifier {
  InventoryController({required this.repository, required this.home});

  static const _maxNameRunes = 80;
  static const _maxRoomNameRunes = 60;

  final AssetRepository repository;
  final Home home;

  List<Room> rooms = const [];
  List<Asset> assets = const [];
  List<AssetCategory> categories = const [];
  String? roomFilter;
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;
  final _roomKey = IdempotencyKey();
  final _assetKey = IdempotencyKey();

  bool get isViewer => home.role == HomeRole.viewer;
  bool get canEdit =>
      home.role == HomeRole.owner ||
      home.role == HomeRole.admin ||
      home.role == HomeRole.member;
  bool get canManage =>
      home.role == HomeRole.owner || home.role == HomeRole.admin;

  List<Asset> get visibleAssets => roomFilter == null
      ? assets
      : assets.where((asset) => asset.roomId == roomFilter).toList();

  void filterByRoom(String? roomId) {
    roomFilter = roomId;
    if (!_disposed) notifyListeners();
  }

  Future<bool> load() => _run(() async {
    if (isViewer) {
      // No rooms and no catalog: neither is part of the viewer projection.
      assets = await repository.sharedAssets(home.id);
      rooms = const [];
      categories = const [];
    } else {
      rooms = await repository.rooms(home.id);
      assets = await repository.assets(home.id);
      if (categories.isEmpty) categories = await repository.categories();
    }
    loaded = true;
  }, reload: false);

  Future<bool> createRoom(String name, String? floorLabel) => _run(() async {
    final clean = name.trim();
    if (clean.isEmpty || clean.runes.length > _maxRoomNameRunes) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final floor = floorLabel?.trim();
    await repository.createRoom(
      home.id,
      clean,
      (floor?.isEmpty ?? true) ? null : floor,
      _roomKey.forPayload(idempotencyPayload([clean, floor])),
    );
    _roomKey.completed();
  });

  Future<bool> renameRoom(Room room, String name) => _run(() async {
    final clean = name.trim();
    if (clean.isEmpty || clean.runes.length > _maxRoomNameRunes) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    await repository.updateRoom(home.id, room, name: clean);
  });

  /// The server refuses to delete a room that still holds appliances; this guard
  /// only avoids spending a round trip on a request we know will conflict.
  Future<bool> deleteRoom(Room room) => _run(() async {
    if (!room.isEmpty) throw const AppFailure(FailureCode.conflict);
    await repository.deleteRoom(home.id, room.id);
    if (roomFilter == room.id) roomFilter = null;
  });

  Future<bool> createAsset(String categoryCode, String name, String? roomId) =>
      _run(() async {
        final clean = name.trim();
        if (clean.isEmpty ||
            clean.runes.length > _maxNameRunes ||
            !categories.any((category) => category.code == categoryCode)) {
          throw const AppFailure(FailureCode.invalidInput);
        }
        await repository.createAsset(
          home.id,
          categoryCode,
          clean,
          roomId,
          _assetKey.forPayload(
            idempotencyPayload([categoryCode, clean, roomId]),
          ),
        );
        _assetKey.completed();
      });

  Future<bool> _run(
    Future<void> Function() command, {
    bool reload = true,
  }) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await command();
      if (reload) {
        rooms = await repository.rooms(home.id);
        assets = await repository.assets(home.id);
      }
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
