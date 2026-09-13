import 'package:bayti/app/home_scope.dart';
import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/home_detail_page.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:bayti/features/inspections/presentation/inspection_report_page.dart';
import 'package:bayti/features/inspections/presentation/inspections_page.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:bayti/l10n/inspection_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/inspection_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeInspectionRepository inspections;
  late FakeAssetRepository assets;

  setUp(() {
    inspections = FakeInspectionRepository();
    assets = FakeAssetRepository();
  });

  HomeScope scopeFor(HomeRole role) =>
      testScope(role: role, inspections: inspections, assets: assets);

  Future<void> pumpList(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
  }) => pumpScreen(tester, InspectionsPage(scope: scopeFor(role)));

  Future<void> pumpReport(
    WidgetTester tester,
    String id, {
    HomeRole role = HomeRole.owner,
    double scale = 1,
  }) => pumpScreen(
    tester,
    InspectionReportPage(scope: scopeFor(role), reportId: id),
    textScale: scale,
  );

  Future<void> scrollTo(
    WidgetTester tester,
    Finder finder, {
    double step = 200,
  }) => tester.scrollUntilVisible(
    finder,
    step,
    scrollable: find.byType(Scrollable).first,
  );

  /// Built is not the same as on screen: bring it into view before tapping.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'an empty list explains inspections and says they are not legal findings',
    (tester) async {
      await pumpList(tester);
      expect(find.text(InspectionText.emptyTitle), findsOneWidget);
      expect(find.text(InspectionText.documentaryNotice), findsOneWidget);
      expect(find.byKey(const Key('inspection-start')), findsOneWidget);
    },
  );

  testWidgets('a viewer is told it is not available and cannot start one', (
    tester,
  ) async {
    inspections.denied = true;
    await pumpList(tester, role: HomeRole.viewer);
    expect(find.text(InspectionText.notAvailableForRole), findsOneWidget);
    expect(find.text(InspectionText.emptyTitle), findsNothing);
    expect(find.byKey(const Key('inspection-start')), findsNothing);
  });

  testWidgets('a report in the list is described in words', (tester) async {
    inspections.reports['r1'] = fakeReport(
      'r1',
      state: InspectionState.finalized,
      finalizedAt: DateTime.utc(2026, 9, 13, 9),
      correctsReportId: 'r0',
      items: [
        fakeItem('i1', condition: ItemCondition.minorDamage),
        fakeItem('i2', roomId: 'room-2', roomName: 'المطبخ'),
      ],
    );
    await pumpList(tester);
    expect(find.text(InspectionText.kindPeriodic), findsOneWidget);
    expect(find.textContaining(InspectionText.stateFinalized), findsOneWidget);
    expect(find.textContaining(InspectionText.counts(2, 1, 1)), findsOneWidget);
    expect(find.textContaining(InspectionText.isCorrection), findsOneWidget);
  });

  testWidgets(
    'starting a move-in opens the draft with every room not inspected',
    (tester) async {
      await pumpList(tester);
      await tester.tap(find.byKey(const Key('inspection-start')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('inspection-start-submit')));
      await tester.pumpAndSettle();

      expect(inspections.reports.values.single.kind, InspectionKind.moveIn);
      expect(find.byType(InspectionReportPage), findsOneWidget);
      await scrollTo(tester, find.text('المطبخ'));
      expect(find.text('الصالة'), findsOneWidget);
      expect(find.text(InspectionText.conditionNotInspected), findsNWidgets(2));
    },
  );

  testWidgets(
    'recording a condition stays open on failure and saves on retry',
    (tester) async {
      inspections.reports['r1'] = fakeReport('r1');
      await pumpReport(tester, 'r1');
      final edit = find.byKey(const Key('inspection-edit-item-item-1'));
      await scrollTo(tester, edit);
      await tapVisible(tester, edit);

      await tester.tap(find.byKey(const Key('inspection-condition')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(InspectionText.conditionMajorDamage).last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('inspection-item-notes')),
        'تشقق في البلاط',
      );

      inspections.failuresRemaining = 1;
      await tester.tap(find.byKey(const Key('inspection-save-item')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inspection-save-item')), findsOneWidget);
      expect(find.text('تشقق في البلاط'), findsOneWidget);

      await tester.tap(find.byKey(const Key('inspection-save-item')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('inspection-save-item')), findsNothing);
      expect(inspections.itemUpdates, hasLength(2));
      expect(
        find.textContaining(InspectionText.conditionMajorDamage),
        findsOneWidget,
      );
    },
  );

  testWidgets('finalising asks first, then removes every editing control', (
    tester,
  ) async {
    inspections.reports['r1'] = fakeReport('r1');
    await pumpReport(tester, 'r1');
    final finalize = find.byKey(const Key('inspection-finalize'));
    await scrollTo(tester, finalize);
    await tapVisible(tester, finalize);
    expect(find.text(InspectionText.finalizeWarning(1)), findsOneWidget);

    await tester.tap(find.text(AppText.cancel));
    await tester.pumpAndSettle();
    expect(inspections.finalized, isEmpty);

    await tapVisible(tester, finalize);
    await tester.tap(find.byKey(const Key('inspection-confirm-finalize')));
    await tester.pumpAndSettle();

    expect(inspections.finalized, ['r1']);
    expect(find.byKey(const Key('inspection-finalize')), findsNothing);
    expect(find.byKey(const Key('inspection-save-details')), findsNothing);
    expect(find.byKey(const Key('inspection-edit-item-item-1')), findsNothing);
    await scrollTo(
      tester,
      find.byKey(const Key('inspection-finalized-at')),
      step: -200,
    );
    expect(find.byKey(const Key('inspection-finalized-at')), findsOneWidget);
  });

  testWidgets('a finalized report offers a correction that opens a new draft', (
    tester,
  ) async {
    inspections.reports['r1'] = fakeReport(
      'r1',
      state: InspectionState.finalized,
      canCorrect: true,
      finalizedAt: DateTime.utc(2026, 9, 13, 9),
    );
    await pumpReport(tester, 'r1');
    final correct = find.byKey(const Key('inspection-correct'));
    await scrollTo(tester, correct);
    await tapVisible(tester, correct);

    expect(inspections.reports, hasLength(2));
    expect(find.text(InspectionText.correctionNotice), findsOneWidget);
    expect(inspections.reports['r1']!.state, InspectionState.finalized);
  });

  testWidgets('a comparison shows what each report recorded, with no blame', (
    tester,
  ) async {
    inspections.reports['before'] = fakeReport(
      'before',
      kind: InspectionKind.moveIn,
      state: InspectionState.finalized,
      finalizedAt: DateTime.utc(2026, 9, 1),
      items: [fakeItem('b1', condition: ItemCondition.good)],
    );
    inspections.reports['after'] = fakeReport(
      'after',
      kind: InspectionKind.moveOut,
      comparedReportId: 'before',
      items: [fakeItem('a1', condition: ItemCondition.majorDamage)],
    );
    await pumpReport(tester, 'after');
    await scrollTo(tester, find.text(InspectionText.comparisonNotice));
    expect(find.text(InspectionText.comparisonNotice), findsOneWidget);
    await scrollTo(
      tester,
      find.textContaining(InspectionText.conditionChanged),
    );
    expect(
      find.textContaining(InspectionText.conditionChanged),
      findsOneWidget,
    );
  });

  testWidgets('adding a room offers only rooms not already in the report', (
    tester,
  ) async {
    assets.roomRows.addAll(const [
      Room(id: 'room-1', name: 'الصالة', revision: 1),
      Room(id: 'room-3', name: 'الحديقة', revision: 1),
    ]);
    inspections.roomNames['room-3'] = 'الحديقة';
    inspections.reports['r1'] = fakeReport('r1');
    await pumpReport(tester, 'r1');
    final add = find.byKey(const Key('inspection-add-room'));
    await scrollTo(tester, add);
    await tapVisible(tester, add);

    expect(find.byKey(const Key('inspection-add-room-room-3')), findsOneWidget);
    expect(find.byKey(const Key('inspection-add-room-room-1')), findsNothing);
    await tester.tap(find.byKey(const Key('inspection-add-room-room-3')));
    await tester.pumpAndSettle();

    expect(inspections.addKeys, hasLength(1));
    expect(inspections.reports['r1']!.items, hasLength(2));
    expect(find.byKey(const Key('inspection-add-room-room-3')), findsNothing);
  });

  testWidgets('the report survives the largest font setting', (tester) async {
    inspections.reports['r1'] = fakeReport(
      'r1',
      items: [
        fakeItem('i1'),
        fakeItem(
          'i2',
          roomId: 'room-2',
          roomName: 'غرفة نوم الضيوف',
          notes: 'خدش صغير قرب الباب',
        ),
        fakeItem(
          'i3',
          roomId: 'room-3',
          roomName: 'المطبخ',
          assetName: 'الثلاجة',
        ),
      ],
    );
    await pumpReport(tester, 'r1', scale: 2);
    expect(tester.takeException(), isNull);
    await scrollTo(tester, find.byKey(const Key('inspection-finalize')));
    expect(tester.takeException(), isNull);
  });

  group('home screen', () {
    testWidgets('the inspections card opens the list', (tester) async {
      await pumpScreen(tester, HomeDetailPage(scope: scopeFor(HomeRole.owner)));
      final tile = find.byKey(const Key('home-inspections'));
      await scrollTo(tester, tile);
      await tapVisible(tester, tile);
      expect(find.byType(InspectionsPage), findsOneWidget);
    });

    testWidgets('a viewer cannot open it', (tester) async {
      await pumpScreen(
        tester,
        HomeDetailPage(scope: scopeFor(HomeRole.viewer)),
      );
      final tile = find.byKey(const Key('home-inspections'));
      await scrollTo(tester, tile);
      expect(tester.widget<ListTile>(tile).onTap, isNull);
    });
  });
}
