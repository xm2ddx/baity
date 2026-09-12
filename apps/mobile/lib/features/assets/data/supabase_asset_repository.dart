import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/asset.dart';
import '../domain/asset_repository.dart';

/// Maps the inventory commands to RPCs. Error codes are translated into the same
/// closed failure set the rest of the app uses; provider text never leaks out.
class SupabaseAssetRepository implements AssetRepository {
  SupabaseAssetRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        // A restricted delete is a conflict the user can resolve (move the assets
        // out of the room, unlink the replacement), not an invalid request.
        '23503' => FailureCode.conflict,
        '22023' || '23514' || '23502' || '23505' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  Asset _asset(Map<String, dynamic> row) => Asset(
    id: row['id'] as String,
    name: row['name'] as String,
    categoryCode: row['category_code'] as String,
    brand: row['brand'] as String?,
    model: row['model'] as String?,
    roomId: row['room_id'] as String?,
    condition: AssetCondition.fromCode(row['condition']),
    lifecycle: AssetLifecycle.fromCode(row['lifecycle']),
    purchasedOn: DateTime.tryParse('${row['purchased_on']}'),
    revision: (row['revision'] as num?)?.toInt() ?? 0,
    identifierCount: (row['identifier_count'] as num?)?.toInt() ?? 0,
  );

  @override
  Future<List<AssetCategory>> categories() => _guard(() async {
    final rows = await client.rpc('list_asset_categories') as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => AssetCategory(
            code: row['code'] as String,
            labelKey: row['label_key'] as String,
            templateVersion: (row['template_version'] as num).toInt(),
            allowedKeys: ((row['allowed_keys'] as List?) ?? const [])
                .map((key) => '$key')
                .toList(growable: false),
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<Room>> rooms(String homeId) => _guard(() async {
    final rows =
        await client.rpc('list_rooms', params: {'p_home': homeId}) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => Room(
            id: row['id'] as String,
            name: row['name'] as String,
            floorLabel: row['floor_label'] as String?,
            sortOrder: (row['sort_order'] as num).toInt(),
            revision: (row['revision'] as num).toInt(),
            assetCount: (row['asset_count'] as num?)?.toInt() ?? 0,
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<void> createRoom(
    String homeId,
    String name,
    String? floorLabel,
    String operationId,
  ) => _guard(() async {
    await client.rpc(
      'create_room',
      params: {
        'p_home': homeId,
        'p_name': name,
        'p_floor': floorLabel,
        'p_key': operationId,
      },
    );
  });

  @override
  Future<void> updateRoom(
    String homeId,
    Room room, {
    String? name,
    String? floorLabel,
  }) => _guard(() async {
    await client.rpc(
      'update_room',
      params: {
        'p_home': homeId,
        'p_room': room.id,
        'p_name': name,
        'p_floor': floorLabel,
        'p_sort': null,
        'p_revision': room.revision,
      },
    );
  });

  @override
  Future<void> deleteRoom(String homeId, String roomId) => _guard(() async {
    await client.rpc(
      'delete_room',
      params: {'p_home': homeId, 'p_room': roomId},
    );
  });

  @override
  Future<List<Asset>> assets(String homeId, {String? roomId}) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_assets',
          params: {'p_home': homeId, 'p_room': roomId},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(_asset)
            .toList(growable: false);
      });

  @override
  Future<List<Asset>> sharedAssets(String homeId) => _guard(() async {
    final rows = await client.rpc(
      'list_shared_assets',
      params: {'p_home': homeId},
    ) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(_asset)
        .toList(growable: false);
  });

  @override
  Future<AssetDetail> asset(String homeId, String assetId) => _guard(() async {
    final row = await client.rpc(
      'get_asset',
      params: {'p_home': homeId, 'p_asset': assetId},
    );
    if (row is! Map<String, dynamic>) {
      throw const AppFailure(FailureCode.denied);
    }
    final metadata = (row['metadata'] as Map?) ?? const {};
    final properties = (metadata['properties'] as Map?) ?? const {};
    return AssetDetail(
      asset: _asset(row),
      replacedById: row['replaced_by_id'] as String?,
      identifiers: ((row['identifiers'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
          .map(
            (identifier) => AssetIdentifier(
              id: identifier['id'] as String,
              kind: IdentifierKind.fromCode(identifier['kind']),
              value: identifier['value'] as String,
            ),
          )
          .toList(growable: false),
      properties: {
        for (final entry in properties.entries)
          '${entry.key}': '${entry.value}',
      },
    );
  });

  @override
  Future<void> createAsset(
    String homeId,
    String categoryCode,
    String name,
    String? roomId,
    String operationId,
  ) => _guard(() async {
    await client.rpc(
      'create_asset',
      params: {
        'p_home': homeId,
        'p_room': roomId,
        'p_category': categoryCode,
        'p_name': name,
        'p_key': operationId,
      },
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
  }) => _guard(() async {
    await client.rpc(
      'update_asset',
      params: {
        'p_home': homeId,
        'p_asset': asset.id,
        'p_name': name,
        'p_brand': brand,
        'p_model': model,
        'p_purchased_on': purchasedOn?.toIso8601String().split('T').first,
        'p_condition': condition?.code,
        'p_room': roomId,
        'p_revision': asset.revision,
      },
    );
  });

  @override
  Future<void> replaceAsset(String homeId, Asset asset, String replacementId) =>
      _guard(() async {
        await client.rpc(
          'replace_asset',
          params: {
            'p_home': homeId,
            'p_asset': asset.id,
            'p_replacement': replacementId,
            'p_revision': asset.revision,
          },
        );
      });

  @override
  Future<void> retireAsset(String homeId, Asset asset) => _guard(() async {
    await client.rpc(
      'retire_asset',
      params: {
        'p_home': homeId,
        'p_asset': asset.id,
        'p_revision': asset.revision,
      },
    );
  });

  @override
  Future<void> deleteAsset(String homeId, String assetId) => _guard(() async {
    await client.rpc(
      'delete_asset',
      params: {'p_home': homeId, 'p_asset': assetId},
    );
  });

  @override
  Future<bool> addIdentifier(
    String homeId,
    String assetId,
    IdentifierKind kind,
    String value,
  ) => _guard(() async {
    final row = await client.rpc(
      'add_asset_identifier',
      params: {
        'p_home': homeId,
        'p_asset': assetId,
        'p_kind': kind.code,
        'p_value': value,
      },
    ) as Map<String, dynamic>;
    return row['duplicate_in_home'] as bool? ?? false;
  });

  @override
  Future<void> removeIdentifier(String homeId, String identifierId) =>
      _guard(() async {
        await client.rpc(
          'remove_asset_identifier',
          params: {'p_home': homeId, 'p_identifier': identifierId},
        );
      });

  @override
  Future<void> setMetadata(
    String homeId,
    Asset asset,
    Map<String, String> properties,
  ) => _guard(() async {
    await client.rpc(
      'set_asset_metadata',
      params: {
        'p_home': homeId,
        'p_asset': asset.id,
        'p_properties': properties,
        'p_revision': asset.revision,
      },
    );
  });
}
