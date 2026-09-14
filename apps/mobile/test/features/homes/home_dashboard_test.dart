import 'package:bayti/core/money.dart';
import 'package:bayti/features/alerts/domain/attention.dart';
import 'package:bayti/features/assets/domain/asset.dart';
import 'package:bayti/features/expenses/domain/expense.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/home_dashboard_controller.dart';
import 'package:bayti/features/homes/presentation/home_dashboard_page.dart';
import 'package:bayti/features/homes/presentation/home_shell_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/attention_fake.dart';
import '../../support/expense_fake.dart';
import '../../support/fakes.dart';
import '../../support/health_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

HomeAttention _attention(
  String id, {
  required int days,
  AttentionKind kind = AttentionKind.maintenance,
  String title = 'تنظيف فلتر مكيف الصالة',
}) => HomeAttention(
  kind: kind,
  sourceId: id,
  assetId: 'asset-1',
  assetName: 'مكيف الصالة',
  title: title,
  dueOn: DateTime(2026, 9, 13).add(Duration(days: days)),
  daysRemaining: days,
  priority: days < 0 ? AttentionPriority.urgent : AttentionPriority.soon,
);

void main() {
  late FakeHealthRepository health;
  late FakeAttentionRepository attention;
  late FakeExpenseRepository expenses;
  late FakeAssetRepository assets;
  final opened = <HomeTab>[];

  setUp(() {
    opened.clear();
    health = FakeHealthRepository()..report = fakeReport();
    attention = FakeAttentionRepository()
      ..items = [
        _attention('late', days: -3),
        _attention('soon', days: 22, title: 'فحص غاز مكيف غرفة النوم'),
      ];
    expenses = FakeExpenseRepository()
      ..rows.addAll([
        fakeExpense('e1', amount: '450.0000'),
        fakeExpense('e2', amount: '1250.5000', kind: ExpenseKind.purchase),
        fakeExpense('e3', amount: '99.0000', kind: ExpenseKind.refund),
        fakeExpense('e4', amount: '10.0000', currency: 'USD'),
      ]);
    assets = FakeAssetRepository()
      ..roomRows.add(const Room(id: 'room-1', name: 'الصالة', revision: 1))
      ..assetRows.add(
        const Asset(
          id: 'asset-1',
          name: 'مكيف الصالة',
          categoryCode: 'air_conditioner',
          brand: 'Gree',
          roomId: 'room-1',
          condition: AssetCondition.good,
          lifecycle: AssetLifecycle.active,
          revision: 1,
        ),
      );
  });

  Future<void> pump(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
    double textScale = 1,
  }) => pumpScreen(
    tester,
    HomeDashboardPage(
      scope: testScope(
        role: role,
        health: health,
        attention: attention,
        expenses: expenses,
        assets: assets,
      ),
      onOpenTab: opened.add,
      today: () => DateTime(2026, 9, 13),
    ),
    textScale: textScale,
  );

  testWidgets('shows the score, upcoming count, month spend and the rows', (
    tester,
  ) async {
    await pump(tester);

    expect(find.text('بيتي'), findsOneWidget);
    expect(find.text('87'), findsOneWidget);
    expect(find.text('وحدة متأخرة'), findsOneWidget);
    expect(find.text('مصروفات سبتمبر'), findsOneWidget);
    // 450 + 1250.50 in SAR; the refund and the dollars are not added in.
    expect(find.text('1,700'), findsOneWidget);
    expect(find.byKey(const Key('dashboard-upcoming-late')), findsOneWidget);
    expect(find.text('متأخرة'), findsOneWidget);
    expect(find.text('بعد 22 يوم'), findsOneWidget);
    expect(find.byKey(const Key('dashboard-emergency')), findsOneWidget);

    // The page scrolls vertically and the tiles horizontally: scroll the page.
    await tester.scrollUntilVisible(
      find.byKey(const Key('dashboard-asset-asset-1')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('الصالة'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard-asset-asset-1')));
    expect(opened, [HomeTab.assets]);
  });

  testWidgets('a viewer sees no household ledger, feed or emergency', (
    tester,
  ) async {
    assets.sharedRows.addAll(assets.assetRows);
    await pump(tester, role: HomeRole.viewer);

    expect(find.byKey(const Key('dashboard-health')), findsOneWidget);
    expect(find.byKey(const Key('dashboard-upcoming')), findsNothing);
    expect(find.byKey(const Key('dashboard-expenses')), findsNothing);
    expect(find.byKey(const Key('dashboard-emergency')), findsNothing);
    expect(find.byKey(const Key('dashboard-attention')), findsNothing);
    expect(find.text('وحدة متأخرة'), findsNothing);
  });

  testWidgets('one section failing leaves the others on screen', (
    tester,
  ) async {
    attention.failure = Exception('down');
    health.report = null;
    await pump(tester);

    expect(find.text('تعذر تحميل هذا القسم.'), findsWidgets);
    expect(find.text('1,700'), findsOneWidget);
    expect(find.text('البيانات غير كافية'), findsOneWidget);
  });

  testWidgets('survives the largest text setting', (tester) async {
    await pump(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('بيتي'), findsOneWidget);
  });

  test('spent in SAR is exact and grouped', () {
    ExpenseTotal total(String amount, String currency, ExpenseKind kind) =>
        ExpenseTotal(
          money: Money.fromServer(amount, currency),
          kind: kind,
          entries: 1,
        );
    expect(
      spentInSar([
        total('999999.9900', 'SAR', ExpenseKind.purchase),
        total('0.0100', 'SAR', ExpenseKind.maintenance),
        total('500.0000', 'SAR', ExpenseKind.refund),
        total('7.0000', 'EUR', ExpenseKind.other),
      ]),
      '1,000,000',
    );
    expect(spentInSar(const []), '0');
  });
}
