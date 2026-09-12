import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/presentation/asset_detail_controller.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const _ownedHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.owner,
  revision: 1,
);
const _memberHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.member,
  revision: 1,
);
const _category = AssetCategory(
  code: 'air_conditioner',
  labelKey: 'category.air_conditioner',
  templateVersion: 1,
  allowedKeys: ['capacity_btu', 'filter_type'],
);

const _asset = Asset(
  id: 'asset-1',
  name: 'مكيف الصالة',
  categoryCode: 'air_conditioner',
  condition: AssetCondition.unknown,
  lifecycle: AssetLifecycle.active,
  revision: 3,
);

void main() {
  late FakeAssetRepository repository;

  AssetDetailController controllerFor(Home home) => AssetDetailController(
    repository: repository,
    home: home,
    assetId: _asset.id,
    category: _category,
  );

  setUp(() {
    repository = FakeAssetRepository();
    repository.assetRows.add(_asset);
    repository.detail = const AssetDetail(
      asset: _asset,
      identifiers: [],
      properties: {},
    );
  });

  test(
    'loading brings the asset with its identifiers and properties',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      expect(await controller.load(), isTrue);
      expect(controller.detail?.asset.name, 'مكيف الصالة');
      expect(controller.canEdit, isTrue);
      expect(controller.canManage, isTrue);
    },
  );

  test('a member may edit but not manage the lifecycle', () async {
    final controller = controllerFor(_memberHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.canEdit, isTrue);
    expect(controller.canManage, isFalse);
  });

  test('a future purchase date is refused on the device', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    final future = DateTime.now().add(const Duration(days: 2));
    expect(await controller.updateFields(purchasedOn: future), isFalse);
    expect(controller.error, isNotNull);
    expect(controller.detail?.asset.purchasedOn, isNull);
  });

  test(
    'an accepted edit reloads from the server rather than guessing',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      expect(
        await controller.updateFields(
          name: '  مكيف النوم  ',
          condition: AssetCondition.good,
        ),
        isTrue,
      );
      expect(controller.detail?.asset.name, 'مكيف النوم');
      expect(controller.detail?.asset.condition, AssetCondition.good);
      expect(
        controller.detail?.asset.revision,
        4,
        reason: 'the revision comes back from the server',
      );
    },
  );

  test('an empty or oversized name is refused before the command', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(await controller.updateFields(name: '   '), isFalse);
    expect(await controller.updateFields(name: 'x' * 81), isFalse);
    expect(controller.detail?.asset.name, 'مكيف الصالة');
  });

  test('a duplicate identifier is reported as a hint, and the value is still stored', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    repository.nextIdentifierIsDuplicate = true;

    expect(
      await controller.addIdentifier(IdentifierKind.serial, ' SN-1 '),
      isTrue,
    );
    expect(controller.duplicateIdentifierWarning, isTrue);
    expect(controller.detail?.identifiers.single.value, 'SN-1');

    // The warning is transient: the next action starts clean.
    repository.nextIdentifierIsDuplicate = false;
    await controller.addIdentifier(IdentifierKind.barcode, '123456');
    expect(controller.duplicateIdentifierWarning, isFalse);
  });

  test('an empty identifier never reaches the server', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(
      await controller.addIdentifier(IdentifierKind.serial, '   '),
      isFalse,
    );
    expect(controller.detail?.identifiers, isEmpty);
  });

  test('properties are filtered to the category template', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.setProperties({
        'capacity_btu': '18000',
        'filter_type': '  ',
      }),
      isTrue,
    );
    // An empty value is dropped rather than stored as an empty fact.
    expect(repository.lastProperties, {'capacity_btu': '18000'});

    expect(await controller.setProperties({'unknown_key': 'x'}), isFalse);
    expect(
      await controller.setProperties({'capacity_btu': 'x' * 201}),
      isFalse,
    );
    expect(repository.lastProperties, {'capacity_btu': '18000'});
  });

  test('replacement refuses the asset itself', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(await controller.replaceWith(_asset.id), isFalse);
    expect(repository.replacedWith, isNull);
    expect(await controller.replaceWith('asset-2'), isTrue);
    expect(repository.replacedWith, 'asset-2');
  });

  test(
    'deletion closes the record instead of reloading a missing row',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      expect(await controller.delete(), isTrue);
      expect(controller.deleted, isTrue);
      expect(repository.deletedAsset, 'asset-1');
    },
  );

  test('a rejected delete keeps the record open with guidance', () async {
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();
    repository.failuresRemaining = 1;
    expect(await controller.delete(), isFalse);
    expect(controller.deleted, isFalse);
    expect(controller.error, isNotNull);
  });
}
