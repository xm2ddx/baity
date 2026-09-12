import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/presentation/inventory_controller.dart';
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
const _viewedHome = Home(
  id: 'home-1',
  name: 'فيلا',
  role: HomeRole.viewer,
  revision: 1,
);

Asset _asset(String id, {String? roomId, String name = 'مكيف'}) => Asset(
  id: id,
  name: name,
  categoryCode: 'air_conditioner',
  condition: AssetCondition.unknown,
  lifecycle: AssetLifecycle.active,
  revision: 1,
  roomId: roomId,
);

void main() {
  late FakeAssetRepository repository;

  InventoryController controllerFor(Home home) =>
      InventoryController(repository: repository, home: home);

  setUp(() => repository = FakeAssetRepository());

  test('an owner loads rooms, assets and the category catalog', () async {
    repository.roomRows.add(
      const Room(id: 'room-1', name: 'الصالة', revision: 1),
    );
    repository.assetRows.add(_asset('asset-1', roomId: 'room-1'));
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);

    expect(await controller.load(), isTrue);
    expect(controller.rooms, hasLength(1));
    expect(controller.assets, hasLength(1));
    expect(controller.categories, isNotEmpty);
    expect(controller.canEdit, isTrue);
    expect(controller.canManage, isTrue);
  });

  test(
    'a viewer loads only the shared projection and never the raw lists',
    () async {
      repository.sharedRows.add(_asset('asset-1'));
      repository.assetRows.add(_asset('asset-2'));
      final controller = controllerFor(_viewedHome);
      addTearDown(controller.dispose);

      await controller.load();
      expect(repository.sharedCalls, 1);
      expect(
        repository.assetsCalls,
        0,
        reason: 'the raw list is a different command a viewer may not call',
      );
      expect(repository.categoriesCalls, 0);
      expect(controller.assets.single.id, 'asset-1');
      expect(controller.rooms, isEmpty);
      expect(controller.canEdit, isFalse);
    },
  );

  test('a member may add rooms and assets but not manage', () async {
    final controller = controllerFor(_memberHome);
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.canEdit, isTrue);
    expect(controller.canManage, isFalse);
  });

  test(
    'room and asset names are validated before a command is spent',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();

      expect(await controller.createRoom('   ', null), isFalse);
      expect(await controller.createRoom('x' * 61, null), isFalse);
      expect(repository.roomKeys, isEmpty);

      expect(
        await controller.createAsset('air_conditioner', '  ', null),
        isFalse,
      );
      expect(
        await controller.createAsset('air_conditioner', 'x' * 81, null),
        isFalse,
      );
      // A category the catalog does not contain never reaches the server.
      expect(await controller.createAsset('teleporter', 'جهاز', null), isFalse);
      expect(repository.assetKeys, isEmpty);
    },
  );

  test(
    'a retry after an uncertain result reuses the idempotency key',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();

      repository.failuresRemaining = 1;
      expect(
        await controller.createAsset('air_conditioner', 'مكيف الصالة', null),
        isFalse,
      );
      expect(
        await controller.createAsset('air_conditioner', 'مكيف الصالة', null),
        isTrue,
      );
      expect(repository.assetKeys, hasLength(1));
      final firstKey = repository.assetKeys.single;

      expect(
        await controller.createAsset('air_conditioner', 'مكيف النوم', null),
        isTrue,
      );
      expect(repository.assetKeys.last, isNot(firstKey));
    },
  );

  test(
    'the room filter narrows the list without a second round trip',
    () async {
      repository.roomRows.addAll(const [
        Room(id: 'room-1', name: 'الصالة', revision: 1),
        Room(id: 'room-2', name: 'المطبخ', revision: 1),
      ]);
      repository.assetRows.addAll([
        _asset('asset-1', roomId: 'room-1'),
        _asset('asset-2', roomId: 'room-2'),
      ]);
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      final callsAfterLoad = repository.assetsCalls;

      controller.filterByRoom('room-2');
      expect(controller.visibleAssets.single.id, 'asset-2');
      expect(repository.assetsCalls, callsAfterLoad);

      controller.filterByRoom(null);
      expect(controller.visibleAssets, hasLength(2));
    },
  );

  test('a room holding assets is not offered for deletion', () async {
    repository.roomRows.add(
      const Room(id: 'room-1', name: 'الصالة', revision: 1, assetCount: 2),
    );
    final controller = controllerFor(_ownedHome);
    addTearDown(controller.dispose);
    await controller.load();

    expect(await controller.deleteRoom(controller.rooms.single), isFalse);
    expect(repository.deletedRooms, isEmpty);
    expect(controller.error, isNotNull);
  });

  test(
    'an empty room is deleted and the filter falls back to all assets',
    () async {
      repository.roomRows.add(
        const Room(id: 'room-1', name: 'الصالة', revision: 1),
      );
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      controller.filterByRoom('room-1');

      expect(await controller.deleteRoom(controller.rooms.single), isTrue);
      expect(repository.deletedRooms, ['room-1']);
      expect(controller.roomFilter, isNull);
    },
  );

  test(
    'a failed command surfaces guidance instead of a provider error',
    () async {
      final controller = controllerFor(_ownedHome);
      addTearDown(controller.dispose);
      await controller.load();
      repository.failuresRemaining = 1;

      expect(
        await controller.renameRoom(
          const Room(id: 'room-1', name: 'x', revision: 1),
          'الصالة',
        ),
        isFalse,
      );
      expect(controller.error, isNotNull);
      expect(controller.error, isNot(contains('Exception')));
    },
  );
}
