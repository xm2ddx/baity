import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/presentation/inventory_controller.dart';
import 'package:bayti/features/assets/presentation/inventory_overview.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/pump.dart';

void main() {
  for (final viewer in [false, true]) {
    testWidgets('inventory large text, filters and opening: viewer=$viewer', (
      tester,
    ) async {
      final controller = InventoryController(
        repository: FakeAssetRepository(),
        home: Home(
          id: 'home',
          name: 'منزلي',
          role: viewer ? HomeRole.viewer : HomeRole.owner,
          revision: 1,
        ),
      );
      addTearDown(controller.dispose);
      controller.loaded = true;
      controller.rooms = const [Room(id: 'room', name: 'الصالة', revision: 1)];
      controller.assets = const [
        Asset(
          id: 'asset',
          name: 'مكيف الصالة',
          categoryCode: 'other',
          condition: AssetCondition.unknown,
          lifecycle: AssetLifecycle.active,
          revision: 1,
          roomId: 'room',
        ),
      ];
      var opened = false;
      await pumpScreen(
        tester,
        Scaffold(
          body: ListenableBuilder(
            listenable: controller,
            builder: (_, _) => InventoryOverview(
              controller: controller,
              onOpen: (_) => opened = true,
            ),
          ),
        ),
        size: const Size(320, 600),
        textScale: 2,
      );
      if (viewer) {
        expect(find.byType(ChoiceChip), findsNothing);
      } else {
        final chip = find.widgetWithText(ChoiceChip, 'الصالة');
        await tester.scrollUntilVisible(
          chip,
          180,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await Scrollable.ensureVisible(tester.element(chip));
        await tester.pumpAndSettle();
        // Large text is honoured (the label renders at twice its size) and the
        // chip stays a full tap target. With Almarai the doubled label fits
        // inside the 48-point minimum, so the chip itself need not grow.
        expect(tester.getSize(chip).height, greaterThanOrEqualTo(48));
        final label = find.descendant(of: chip, matching: find.text('الصالة'));
        expect(tester.getSize(label).height, greaterThanOrEqualTo(26));
        await tester.tap(chip);
        await tester.pumpAndSettle();
        expect(controller.roomFilter, 'room');
      }
      final asset = find.text('مكيف الصالة');
      await tester.scrollUntilVisible(
        asset,
        180,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(asset));
      await tester.pumpAndSettle();
      await tester.tap(asset);
      expect(opened, !viewer);
      expect(tester.takeException(), isNull);
    });
  }
}
