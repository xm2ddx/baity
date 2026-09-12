/// Condition and lifecycle are server vocabularies. `unknown` is a real answer
/// here, not a placeholder: the product never guesses the state of a device (§5).
enum AssetCondition {
  good,
  fair,
  poor,
  unknown;

  static AssetCondition fromCode(Object? code) => switch (code) {
    'good' => AssetCondition.good,
    'fair' => AssetCondition.fair,
    'poor' => AssetCondition.poor,
    _ => AssetCondition.unknown,
  };

  String get code => name;
}

enum AssetLifecycle {
  active,
  replaced,
  retired,
  unknown;

  static AssetLifecycle fromCode(Object? code) => switch (code) {
    'active' => AssetLifecycle.active,
    'replaced' => AssetLifecycle.replaced,
    'retired' => AssetLifecycle.retired,
    _ => AssetLifecycle.unknown,
  };
}

enum IdentifierKind {
  serial,
  barcode,
  other;

  static IdentifierKind fromCode(Object? code) => switch (code) {
    'serial' => IdentifierKind.serial,
    'barcode' => IdentifierKind.barcode,
    _ => IdentifierKind.other,
  };

  String get code => name;
}

class Room {
  const Room({
    required this.id,
    required this.name,
    required this.revision,
    this.floorLabel,
    this.sortOrder = 100,
    this.assetCount = 0,
  });

  final String id;
  final String name;
  final String? floorLabel;
  final int sortOrder;
  final int revision;
  final int assetCount;

  bool get isEmpty => assetCount == 0;
}

/// Row shape of the asset list. Deliberately without identifiers: a serial is
/// fetched only when one asset is opened (§23).
class Asset {
  const Asset({
    required this.id,
    required this.name,
    required this.categoryCode,
    required this.condition,
    required this.lifecycle,
    required this.revision,
    this.brand,
    this.model,
    this.roomId,
    this.purchasedOn,
    this.identifierCount = 0,
  });

  final String id;
  final String name;
  final String categoryCode;
  final String? brand;
  final String? model;
  final String? roomId;
  final AssetCondition condition;
  final AssetLifecycle lifecycle;
  final DateTime? purchasedOn;
  final int revision;
  final int identifierCount;

  bool get isActive => lifecycle == AssetLifecycle.active;
}

class AssetIdentifier {
  const AssetIdentifier({
    required this.id,
    required this.kind,
    required this.value,
  });

  final String id;
  final IdentifierKind kind;
  final String value;
}

class AssetDetail {
  const AssetDetail({
    required this.asset,
    required this.identifiers,
    required this.properties,
    this.replacedById,
  });

  final Asset asset;
  final List<AssetIdentifier> identifiers;
  final Map<String, String> properties;
  final String? replacedById;
}

/// Categories come from a server catalog, never a client enum, so a category
/// added tomorrow needs no app release.
class AssetCategory {
  const AssetCategory({
    required this.code,
    required this.labelKey,
    required this.templateVersion,
    required this.allowedKeys,
  });

  final String code;
  final String labelKey;
  final int templateVersion;
  final List<String> allowedKeys;
}
