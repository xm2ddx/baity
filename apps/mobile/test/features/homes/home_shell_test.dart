import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/home_shell_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/expense_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';
import '../../support/timeline_fake.dart';

void main() {
  testWidgets('an owner gets four tabs, and a tab loads only when opened', (
    tester,
  ) async {
    final expenses = FakeExpenseRepository();
    await pumpScreen(
      tester,
      HomeShellPage(
        scope: testScope(
          expenses: expenses,
          timeline: FakeTimelineRepository(),
        ),
      ),
    );

    for (final key in [
      'tab-home',
      'tab-assets',
      'tab-timeline',
      'tab-expenses',
    ]) {
      expect(find.byKey(Key(key)), findsOneWidget);
    }
    expect(find.text('بيتي'), findsOneWidget);
    final listCallsBefore = expenses.saveKeys.length;

    await tester.tap(find.byKey(const Key('tab-timeline')));
    await tester.pumpAndSettle();
    expect(find.text('سجل البيت'), findsWidgets);
    expect(expenses.saveKeys.length, listCallsBefore);
  });

  testWidgets('a tab has no back arrow that would close the home', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await pumpScreen(
      tester,
      Navigator(
        key: navigator,
        onGenerateRoute: (_) => MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('list')),
        ),
      ),
    );
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) =>
            HomeShellPage(scope: testScope(timeline: FakeTimelineRepository())),
      ),
    );
    await tester.pumpAndSettle();
    for (final tab in ['tab-assets', 'tab-timeline', 'tab-expenses']) {
      await tester.tap(find.byKey(Key(tab)));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing, reason: tab);
    }
  });

  testWidgets('a viewer gets only the home and the appliances', (tester) async {
    await pumpScreen(
      tester,
      HomeShellPage(
        scope: testScope(
          role: HomeRole.viewer,
          timeline: FakeTimelineRepository(),
        ),
      ),
    );
    expect(find.byKey(const Key('tab-home')), findsOneWidget);
    expect(find.byKey(const Key('tab-assets')), findsOneWidget);
    expect(find.byKey(const Key('tab-timeline')), findsNothing);
    expect(find.byKey(const Key('tab-expenses')), findsNothing);
  });

  testWidgets('without a timeline port there is no timeline tab', (
    tester,
  ) async {
    await pumpScreen(tester, HomeShellPage(scope: testScope()));
    expect(find.byKey(const Key('tab-timeline')), findsNothing);
    expect(find.byKey(const Key('tab-expenses')), findsOneWidget);
  });
}
