import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/maintenance/domain/maintenance.dart';
import 'package:bayti/features/maintenance/presentation/asset_maintenance_page.dart';
import 'package:bayti/features/maintenance/presentation/maintenance_tasks_page.dart';
import 'package:bayti/l10n/maintenance_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/maintenance_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeMaintenanceRepository maintenance;
  late FakeDocumentRepository documents;

  setUp(() {
    maintenance = FakeMaintenanceRepository();
    documents = FakeDocumentRepository();
  });

  Future<void> pumpTasks(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
    double scale = 1,
  }) => pumpScreen(
    tester,
    MaintenanceTasksPage(
      scope: testScope(role: role, maintenance: maintenance),
    ),
    textScale: scale,
  );

  Future<void> pumpAsset(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
  }) => pumpScreen(
    tester,
    AssetMaintenancePage(
      scope: testScope(
        role: role,
        maintenance: maintenance,
        documents: documents,
      ),
      assetId: 'asset-1',
      assetName: 'مكيف الصالة',
    ),
  );

  testWidgets('an empty schedule explains itself', (tester) async {
    await pumpTasks(tester);
    expect(find.text(MaintenanceText.emptyTitle), findsOneWidget);
  });

  testWidgets('overdue work is separated and labelled in words', (
    tester,
  ) async {
    maintenance.taskRows.addAll([
      fakeTask('task-1', title: 'تنظيف الفلتر', overdue: true),
      fakeTask('task-2', title: 'فحص السخان'),
    ]);
    await pumpTasks(tester);
    expect(find.textContaining(MaintenanceText.overdue), findsWidgets);
    expect(find.text('تنظيف الفلتر'), findsOneWidget);
    expect(find.text('فحص السخان'), findsOneWidget);
  });

  testWidgets('a viewer is offered no way to complete or skip', (tester) async {
    maintenance.taskRows.add(fakeTask('task-1'));
    await pumpTasks(tester, role: HomeRole.viewer);
    expect(find.byKey(const Key('task-complete-task-1')), findsNothing);
    expect(find.byKey(const Key('task-skip-task-1')), findsNothing);
  });

  testWidgets('completing sends the date and clears the task', (tester) async {
    maintenance.taskRows.add(fakeTask('task-1', title: 'تنظيف الفلتر'));
    await pumpTasks(tester);
    await tester.tap(find.byKey(const Key('task-complete-task-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('completion-performed-by')),
      'مؤسسة الصيانة',
    );
    await tester.tap(find.byKey(const Key('completion-submit')));
    await tester.pumpAndSettle();

    expect(maintenance.completeKeys, hasLength(1));
    expect(maintenance.eventRows.single.performedByLabel, 'مؤسسة الصيانة');
    expect(find.text('تنظيف الفلتر'), findsNothing);
  });

  testWidgets('the skip dialog refuses an empty reason and says why', (
    tester,
  ) async {
    maintenance.taskRows.add(fakeTask('task-1'));
    await pumpTasks(tester);
    await tester.tap(find.byKey(const Key('task-skip-task-1')));
    await tester.pumpAndSettle();

    expect(find.text(MaintenanceText.skipIsNotDone), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('skip-submit')))
          .onPressed,
      isNull,
      reason: 'an empty reason cannot be submitted',
    );

    await tester.enterText(
      find.byKey(const Key('skip-reason')),
      'الجهاز غير مستخدم',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('skip-submit')));
    await tester.pumpAndSettle();
    expect(maintenance.lastSkipReason, 'الجهاز غير مستخدم');
  });

  testWidgets(
    'a plan shows its origin, and a suggestion says it is not the company',
    (tester) async {
      maintenance.planRows.addAll([
        fakePlan('plan-1', title: 'تنظيف', origin: RecommendationOrigin.system),
        fakePlan(
          'plan-2',
          title: 'تبديل',
          origin: RecommendationOrigin.manufacturer,
          hasEvidence: true,
        ),
      ]);
      await pumpAsset(tester);
      expect(find.textContaining(MaintenanceText.originSystem), findsWidgets);
      expect(find.text(MaintenanceText.originSystemNote), findsOneWidget);
      expect(find.textContaining(MaintenanceText.withEvidence), findsWidgets);
    },
  );

  testWidgets('a member sees no plan controls', (tester) async {
    maintenance.planRows.add(fakePlan('plan-1'));
    await pumpAsset(tester, role: HomeRole.member);
    expect(find.byKey(const Key('plan-add')), findsNothing);
    expect(find.byKey(const Key('plan-generate-plan-1')), findsNothing);
  });

  testWidgets('the manufacturer origin is blocked while no source exists', (
    tester,
  ) async {
    await pumpAsset(tester);
    await tester.tap(find.byKey(const Key('plan-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-title')), 'تنظيف الفلتر');
    await tester.tap(find.text(MaintenanceText.originManufacturer));
    await tester.pumpAndSettle();

    expect(find.text(MaintenanceText.evidenceMissing), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('plan-submit')))
          .onPressed,
      isNull,
      reason: 'the honest origin stays unavailable rather than silently downgrading',
    );
  });

  testWidgets('a user plan can be saved and reports the month-end rule', (
    tester,
  ) async {
    await pumpAsset(tester);
    await tester.tap(find.byKey(const Key('plan-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('plan-title')), 'فحص دوري');
    await tester.pumpAndSettle();
    expect(find.text(MaintenanceText.monthEndNote), findsOneWidget);

    await tester.tap(find.byKey(const Key('plan-submit')));
    await tester.pumpAndSettle();
    expect(maintenance.planKeys, hasLength(1));
    expect(maintenance.planRows.single.title, 'فحص دوري');
  });

  testWidgets('generation feedback is shown once', (tester) async {
    maintenance.planRows.add(fakePlan('plan-1'));
    maintenance.generated = 3;
    await pumpAsset(tester);
    await tester.tap(find.byKey(const Key('plan-generate-plan-1')));
    await tester.pumpAndSettle();
    expect(find.text(MaintenanceText.generatedCount(3)), findsOneWidget);
  });

  testWidgets('the schedule survives a large font setting', (tester) async {
    maintenance.taskRows.add(fakeTask('task-1', overdue: true));
    await pumpTasks(tester, scale: 2);
    expect(tester.takeException(), isNull);
  });
}
