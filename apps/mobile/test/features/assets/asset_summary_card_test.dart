import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/assets/presentation/asset_summary_card.dart';
import 'package:bayti/features/assets/presentation/asset_labels.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump.dart';

const asset = Asset(
  id: 'a',
  name: 'مكيف غرفة المعيشة الرئيسي',
  categoryCode: 'other',
  condition: AssetCondition.unknown,
  lifecycle: AssetLifecycle.retired,
  revision: 1,
);

void main() {
  testWidgets(
    'summary preserves state and edit action with large Arabic text',
    (tester) async {
      var edited = false;
      await pumpScreen(
        tester,
        Scaffold(
          body: ListView(
            children: [
              AssetSummaryCard(asset: asset, onEdit: () => edited = true),
            ],
          ),
        ),
        size: const Size(320, 600),
        textScale: 2,
      );
      expect(find.text(asset.name), findsOneWidget);
      expect(find.text(conditionLabel(AssetCondition.unknown)), findsOneWidget);
      expect(find.text(lifecycleLabel(AssetLifecycle.retired)), findsOneWidget);
      final edit = find.byKey(const Key('asset-edit'));
      await tester.scrollUntilVisible(edit, 180);
      await tester.pumpAndSettle();
      await Scrollable.ensureVisible(tester.element(edit));
      await tester.pumpAndSettle();
      await tester.tap(edit);
      expect(edited, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('read-only summary offers no edit action', (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(body: AssetSummaryCard(asset: asset)),
    );
    expect(find.byKey(const Key('asset-edit')), findsNothing);
    expect(find.text(asset.name), findsOneWidget);
  });
}
