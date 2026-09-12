import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/presentation/inventory_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:bayti/l10n/warranty_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/warranty_fake.dart';
import '../../support/pump.dart';

const _ownedHome = Home(
  id: 'home-1',
  name: 'فيلا الرياض',
  role: HomeRole.owner,
  revision: 1,
);
const _viewedHome = Home(
  id: 'home-1',
  name: 'فيلا الرياض',
  role: HomeRole.viewer,
  revision: 1,
);

Asset _asset(String id, String name, {String? roomId}) => Asset(
  id: id,
  name: name,
  categoryCode: 'air_conditioner',
  condition: AssetCondition.good,
  lifecycle: AssetLifecycle.active,
  revision: 1,
  roomId: roomId,
);

void main() {
  late FakeAssetRepository repository;

  setUp(() => repository = FakeAssetRepository());

  Future<void> pumpInventory(
    WidgetTester tester,
    Home home, {
    double textScale = 1,
  }) => pumpScreen(
    tester,
    InventoryPage(
      repository: repository,
      home: home,
      warrantyRepository: FakeWarrantyRepository(),
    ),
    textScale: textScale,
  );

  testWidgets('an empty inventory explains how to start', (tester) async {
    await pumpInventory(tester, _ownedHome);
    expect(find.text(AppText.assetsEmptyTitle), findsOneWidget);
    expect(find.byKey(const Key('inventory-add-asset')), findsOneWidget);
  });

  testWidgets('assets render with their category and condition', (
    tester,
  ) async {
    repository.assetRows.add(_asset('asset-1', 'مكيف الصالة'));
    await pumpInventory(tester, _ownedHome);
    expect(find.text('مكيف الصالة'), findsOneWidget);
    expect(find.textContaining(AppText.conditionGood), findsOneWidget);
  });

  testWidgets('a viewer sees the scope notice and no way to add or open', (
    tester,
  ) async {
    repository.sharedRows.add(_asset('asset-1', 'مكيف مشترك'));
    await pumpInventory(tester, _viewedHome);
    expect(find.text(AppText.viewerScopeNotice), findsOneWidget);
    expect(find.text('مكيف مشترك'), findsOneWidget);
    expect(find.byKey(const Key('inventory-add-asset')), findsNothing);
    expect(find.byKey(const Key('inventory-rooms')), findsNothing);
    final tile = tester.widget<ListTile>(
      find.widgetWithText(ListTile, 'مكيف مشترك'),
    );
    expect(tile.onTap, isNull, reason: 'a viewer has no detail screen to open');
  });

  testWidgets('room chips filter the list', (tester) async {
    repository.roomRows.addAll(const [
      Room(id: 'room-1', name: 'الصالة', revision: 1),
      Room(id: 'room-2', name: 'المطبخ', revision: 1),
    ]);
    repository.assetRows.addAll([
      _asset('asset-1', 'مكيف الصالة', roomId: 'room-1'),
      _asset('asset-2', 'فرن المطبخ', roomId: 'room-2'),
    ]);
    await pumpInventory(tester, _ownedHome);
    expect(find.text('مكيف الصالة'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'المطبخ'));
    await tester.pumpAndSettle();
    expect(find.text('مكيف الصالة'), findsNothing);
    expect(find.text('فرن المطبخ'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, AppText.allRooms));
    await tester.pumpAndSettle();
    expect(find.text('مكيف الصالة'), findsOneWidget);
  });

  testWidgets(
    'adding an asset sends exactly one command and shows the result',
    (tester) async {
      await pumpInventory(tester, _ownedHome);
      await tester.tap(find.byKey(const Key('inventory-add-asset')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('asset-name-field')),
        'سخان الماء',
      );
      await tester.tap(find.byKey(const Key('asset-create-submit')));
      await tester.pumpAndSettle();

      expect(repository.assetKeys, hasLength(1));
      expect(find.text('سخان الماء'), findsOneWidget);
    },
  );

  testWidgets('a failed load offers a retry', (tester) async {
    repository.failuresRemaining = 1;
    await pumpInventory(tester, _ownedHome);
    expect(find.text(AppText.retry), findsOneWidget);
  });

  testWidgets('the inventory survives a large font setting', (tester) async {
    repository.assetRows.add(_asset('asset-1', 'مكيف الصالة'));
    await pumpInventory(tester, _ownedHome, textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'asset detail opens its warranty screen through the injected port',
    (tester) async {
      repository.assetRows.add(_asset('asset-1', 'مكيف الصالة'));
      await pumpInventory(tester, _ownedHome);
      await tester.tap(find.text('مكيف الصالة'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asset-warranties')));
      await tester.pumpAndSettle();
      expect(find.text(WarrantyText.emptyHint), findsOneWidget);
      expect(find.byKey(const Key('warranty-add')), findsOneWidget);
    },
  );
}
