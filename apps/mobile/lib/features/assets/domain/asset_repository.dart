import 'asset.dart';

/// Port for the inventory of one home. Mirrors the server commands one to one so
/// no client-side aggregation can drift from what the database will allow.
abstract interface class AssetRepository {
  Future<List<AssetCategory>> categories();

  Future<List<Room>> rooms(String homeId);
  Future<void> createRoom(
    String homeId,
    String name,
    String? floorLabel,
    String operationId,
  );
  Future<void> updateRoom(
    String homeId,
    Room room, {
    String? name,
    String? floorLabel,
  });
  Future<void> deleteRoom(String homeId, String roomId);

  Future<List<Asset>> assets(String homeId, {String? roomId});

  /// The viewer projection: allowlisted columns for explicitly shared assets only.
  Future<List<Asset>> sharedAssets(String homeId);

  Future<AssetDetail> asset(String homeId, String assetId);
  Future<void> createAsset(
    String homeId,
    String categoryCode,
    String name,
    String? roomId,
    String operationId,
  );
  Future<void> updateAsset(
    String homeId,
    Asset asset, {
    String? name,
    String? brand,
    String? model,
    DateTime? purchasedOn,
    AssetCondition? condition,
    String? roomId,
  });
  Future<void> replaceAsset(String homeId, Asset asset, String replacementId);
  Future<void> retireAsset(String homeId, Asset asset);
  Future<void> deleteAsset(String homeId, String assetId);

  /// Returns true when the same value already exists on another asset of this
  /// home. That is a hint for the user to resolve, never a refusal (§52).
  Future<bool> addIdentifier(
    String homeId,
    String assetId,
    IdentifierKind kind,
    String value,
  );
  Future<void> removeIdentifier(String homeId, String identifierId);

  Future<void> setMetadata(
    String homeId,
    Asset asset,
    Map<String, String> properties,
  );
}
