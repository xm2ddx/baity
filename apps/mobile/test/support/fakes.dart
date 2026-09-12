import 'dart:async';

import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/domain/asset_repository.dart';
import 'package:bayti/features/auth/domain/auth_repository.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/domain/home_repository.dart';

/// In-memory ports. Tests exercise controller and widget behaviour without a
/// network, so a failing test means our logic changed, not that a server moved.
class FakeAuthRepository implements AuthRepository {
  final _sessions = StreamController<String?>.broadcast();
  final List<String> requestedCodes = [];
  final List<String> verifiedCodes = [];

  String? currentUserId;
  Object? failure;
  int signOutCalls = 0;

  @override
  String? get userId => currentUserId;

  @override
  Stream<String?> get sessionChanges => _sessions.stream;

  void emitSession(String? id) {
    currentUserId = id;
    _sessions.add(id);
  }

  @override
  Future<void> requestCode(String email) async {
    if (failure != null) throw failure!;
    requestedCodes.add(email);
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    if (failure != null) throw failure!;
    verifiedCodes.add(code);
    currentUserId = 'user-1';
  }

  @override
  Future<void> signOut() async {
    if (failure != null) throw failure!;
    signOutCalls++;
    currentUserId = null;
  }

  Future<void> close() => _sessions.close();
}

class FakeHomeRepository implements HomeRepository {
  final List<Home> homes = [];
  final List<HomeMember> memberRows = [];
  final List<HomeInvitationSummary> invitationRows = [];
  final List<String> createKeys = [];
  final List<String> revokedMembers = [];
  final List<String> verifiedChallenges = [];

  /// Number of times the next command should fail before succeeding.
  int failuresRemaining = 0;
  Object? failure;
  String? deletedHomeId;
  String? transferredTo;
  int acceptOwnershipCalls = 0;
  int invitationsCalls = 0;

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<List<Home>> list() => _maybeFail(() => List.unmodifiable(homes));

  @override
  Future<void> create(String name, String tenure, String operationId) =>
      _maybeFail(() {
        createKeys.add(operationId);
        homes.add(
          Home(
            id: 'home-${homes.length + 1}',
            name: name,
            role: HomeRole.owner,
            revision: 1,
            tenure: tenure,
          ),
        );
      });

  @override
  Future<void> rename(Home home, String name) => _maybeFail(() {
    final index = homes.indexWhere((candidate) => candidate.id == home.id);
    if (index >= 0) {
      homes[index] = Home(
        id: home.id,
        name: name,
        role: home.role,
        revision: home.revision + 1,
        tenure: home.tenure,
      );
    }
  });

  @override
  Future<List<HomeMember>> members(Home home) =>
      _maybeFail(() => List.unmodifiable(memberRows));

  @override
  Future<List<HomeInvitationSummary>> invitations(Home home) => _maybeFail(() {
    invitationsCalls++;
    return List.unmodifiable(invitationRows);
  });

  @override
  Future<HomeInvitation> invite(Home home, String email, HomeRole role) =>
      _maybeFail(() {
        invitationRows.add(
          HomeInvitationSummary(
            id: 'invitation-${invitationRows.length + 1}',
            invitedEmail: email,
            role: role,
            state: InvitationState.pending,
          ),
        );
        return HomeInvitation(id: 'invitation-1', token: 'a' * 64);
      });

  @override
  Future<void> acceptInvitation(String token) => _maybeFail(() {});

  @override
  Future<void> revokeMember(Home home, String userId) => _maybeFail(() {
    revokedMembers.add(userId);
    memberRows.removeWhere((member) => member.userId == userId);
  });

  @override
  Future<void> revokeInvitation(Home home, String invitationId) =>
      _maybeFail(() {});

  @override
  Future<String> beginReauth(Home home, String operation, String? target) =>
      _maybeFail(() => 'challenge-$operation');

  @override
  Future<void> requestReauthCode(String challenge) => _maybeFail(() {});

  @override
  Future<void> verifyReauthCode(String challenge, String code) =>
      _maybeFail(() {
        verifiedChallenges.add(challenge);
      });

  @override
  Future<void> delete(Home home, String challenge) => _maybeFail(() {
    deletedHomeId = home.id;
    homes.removeWhere((candidate) => candidate.id == home.id);
  });

  @override
  Future<void> acceptOwnership(Home home) => _maybeFail(() {
    acceptOwnershipCalls++;
  });

  @override
  Future<void> transfer(Home home, String userId, String challenge) =>
      _maybeFail(() {
        transferredTo = userId;
      });
}

class FakeAssetRepository implements AssetRepository {
  final List<Room> roomRows = [];
  final List<Asset> assetRows = [];
  final List<Asset> sharedRows = [];
  final List<AssetCategory> categoryRows = [
    const AssetCategory(
      code: 'air_conditioner',
      labelKey: 'category.air_conditioner',
      templateVersion: 1,
      allowedKeys: ['capacity_btu', 'filter_type'],
    ),
    const AssetCategory(
      code: 'other',
      labelKey: 'category.other',
      templateVersion: 1,
      allowedKeys: [],
    ),
  ];
  final List<String> roomKeys = [];
  final List<String> assetKeys = [];
  final List<String> deletedRooms = [];
  final List<String> removedIdentifiers = [];

  int failuresRemaining = 0;
  Object? failure;
  int categoriesCalls = 0;
  int sharedCalls = 0;
  int assetsCalls = 0;
  bool nextIdentifierIsDuplicate = false;
  Map<String, String>? lastProperties;
  String? replacedWith;
  String? retiredAsset;
  String? deletedAsset;
  AssetDetail? detail;

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<List<AssetCategory>> categories() => _maybeFail(() {
    categoriesCalls++;
    return List.unmodifiable(categoryRows);
  });

  @override
  Future<List<Room>> rooms(String homeId) =>
      _maybeFail(() => List.unmodifiable(roomRows));

  @override
  Future<void> createRoom(
    String homeId,
    String name,
    String? floorLabel,
    String operationId,
  ) => _maybeFail(() {
    roomKeys.add(operationId);
    roomRows.add(
      Room(
        id: 'room-${roomRows.length + 1}',
        name: name,
        revision: 1,
        floorLabel: floorLabel,
      ),
    );
  });

  @override
  Future<void> updateRoom(
    String homeId,
    Room room, {
    String? name,
    String? floorLabel,
  }) => _maybeFail(() {
    final index = roomRows.indexWhere((candidate) => candidate.id == room.id);
    if (index >= 0) {
      roomRows[index] = Room(
        id: room.id,
        name: name ?? room.name,
        revision: room.revision + 1,
        floorLabel: floorLabel ?? room.floorLabel,
        assetCount: room.assetCount,
      );
    }
  });

  @override
  Future<void> deleteRoom(String homeId, String roomId) => _maybeFail(() {
    deletedRooms.add(roomId);
    roomRows.removeWhere((room) => room.id == roomId);
  });

  @override
  Future<List<Asset>> assets(String homeId, {String? roomId}) => _maybeFail(() {
    assetsCalls++;
    return List.unmodifiable(
      roomId == null
          ? assetRows
          : assetRows.where((asset) => asset.roomId == roomId),
    );
  });

  @override
  Future<List<Asset>> sharedAssets(String homeId) => _maybeFail(() {
    sharedCalls++;
    return List.unmodifiable(sharedRows);
  });

  @override
  Future<AssetDetail> asset(String homeId, String assetId) => _maybeFail(() {
    final current = detail;
    if (current != null) return current;
    final found = assetRows.firstWhere((candidate) => candidate.id == assetId);
    return AssetDetail(
      asset: found,
      identifiers: const [],
      properties: const {},
    );
  });

  @override
  Future<void> createAsset(
    String homeId,
    String categoryCode,
    String name,
    String? roomId,
    String operationId,
  ) => _maybeFail(() {
    assetKeys.add(operationId);
    assetRows.add(
      Asset(
        id: 'asset-${assetRows.length + 1}',
        name: name,
        categoryCode: categoryCode,
        condition: AssetCondition.unknown,
        lifecycle: AssetLifecycle.active,
        revision: 1,
        roomId: roomId,
      ),
    );
  });

  @override
  Future<void> updateAsset(
    String homeId,
    Asset asset, {
    String? name,
    String? brand,
    String? model,
    DateTime? purchasedOn,
    AssetCondition? condition,
    String? roomId,
  }) => _maybeFail(() {
    final updated = Asset(
      id: asset.id,
      name: name ?? asset.name,
      categoryCode: asset.categoryCode,
      brand: brand ?? asset.brand,
      model: model ?? asset.model,
      roomId: roomId ?? asset.roomId,
      condition: condition ?? asset.condition,
      lifecycle: asset.lifecycle,
      purchasedOn: purchasedOn ?? asset.purchasedOn,
      revision: asset.revision + 1,
    );
    final index = assetRows.indexWhere((candidate) => candidate.id == asset.id);
    if (index >= 0) assetRows[index] = updated;
    detail = AssetDetail(
      asset: updated,
      identifiers: detail?.identifiers ?? const [],
      properties: detail?.properties ?? const {},
    );
  });

  @override
  Future<void> replaceAsset(String homeId, Asset asset, String replacementId) =>
      _maybeFail(() => replacedWith = replacementId);

  @override
  Future<void> retireAsset(String homeId, Asset asset) =>
      _maybeFail(() => retiredAsset = asset.id);

  @override
  Future<void> deleteAsset(String homeId, String assetId) => _maybeFail(() {
    deletedAsset = assetId;
    assetRows.removeWhere((asset) => asset.id == assetId);
  });

  @override
  Future<bool> addIdentifier(
    String homeId,
    String assetId,
    IdentifierKind kind,
    String value,
  ) => _maybeFail(() {
    final current = detail;
    if (current != null) {
      detail = AssetDetail(
        asset: current.asset,
        identifiers: [
          ...current.identifiers,
          AssetIdentifier(
            id: 'identifier-${current.identifiers.length + 1}',
            kind: kind,
            value: value,
          ),
        ],
        properties: current.properties,
      );
    }
    return nextIdentifierIsDuplicate;
  });

  @override
  Future<void> removeIdentifier(String homeId, String identifierId) =>
      _maybeFail(() => removedIdentifiers.add(identifierId));

  @override
  Future<void> setMetadata(
    String homeId,
    Asset asset,
    Map<String, String> properties,
  ) => _maybeFail(() => lastProperties = properties);
}
