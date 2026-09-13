import 'package:bayti/features/health/domain/health_score.dart';
import 'package:bayti/features/health/presentation/health_controller.dart';
import 'package:bayti/features/health/presentation/health_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/health_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/health_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

Home _home(HomeRole role) =>
    Home(id: 'home-1', name: 'فيلا', role: role, revision: 1);

void main() {
  late FakeHealthRepository repository;

  setUp(() => repository = FakeHealthRepository());

  group('controller', () {
    HealthController controllerFor(HomeRole role) =>
        HealthController(repository: repository, home: _home(role));

    test(
      'a home with no snapshot reports nothing rather than a zero',
      () async {
        final controller = controllerFor(HomeRole.owner);
        addTearDown(controller.dispose);
        expect(await controller.load(), isTrue);
        expect(controller.report, isNull);
        expect(controller.loaded, isTrue);
      },
    );

    test('reading never triggers a calculation', () async {
      repository.report = fakeReport();
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();
      expect(repository.refreshes, 0);
      expect(controller.report?.score, 87);
    });

    test('refreshing asks the server and re-reads what it stored', () async {
      repository.computed = fakeReport(
        score: 58,
        status: HealthStatus.partial,
        dataCoverage: 0.6,
      );
      final controller = controllerFor(HomeRole.member);
      addTearDown(controller.dispose);

      expect(await controller.refresh(), isTrue);
      expect(repository.refreshes, 1);
      expect(controller.report?.score, 58);
      expect(controller.report?.status, HealthStatus.partial);
      expect(controller.report?.coveragePercent, 60);
    });

    test('a viewer may not ask for a calculation', () async {
      final controller = controllerFor(HomeRole.viewer);
      addTearDown(controller.dispose);
      expect(controller.canRead, isFalse);
      expect(await controller.refresh(), isFalse);
      expect(repository.refreshes, 0);
      expect(controller.error, isNotNull);
    });

    test(
      'a failure is reported as guidance, and no score is invented',
      () async {
        repository.failuresRemaining = 1;
        final controller = controllerFor(HomeRole.owner);
        addTearDown(controller.dispose);
        expect(await controller.load(), isFalse);
        expect(controller.report, isNull);
        expect(controller.error, isNotNull);
        expect(controller.error, isNot(contains('Exception')));
      },
    );
  });

  group('screen', () {
    Future<void> pumpHealth(
      WidgetTester tester, {
      HomeRole role = HomeRole.owner,
      double scale = 1,
    }) => pumpScreen(
      tester,
      HealthPage(
        scope: testScope(role: role, health: repository),
      ),
      textScale: scale,
    );

    testWidgets('an uncomputed home offers the calculation and explains it', (
      tester,
    ) async {
      await pumpHealth(tester);
      expect(find.text(HealthText.notComputed), findsOneWidget);
      expect(find.byKey(const Key('health-compute')), findsOneWidget);
    });

    testWidgets('the score is shown with its meaning, never as a verdict', (
      tester,
    ) async {
      repository.report = fakeReport();
      await pumpHealth(tester);
      expect(find.textContaining('87'), findsWidgets);
      expect(find.text(HealthText.notSafetyCertificate), findsOneWidget);
      expect(find.textContaining(HealthText.coverage(100)), findsOneWidget);
    });

    testWidgets('insufficient data is written out instead of a number', (
      tester,
    ) async {
      repository.report = fakeReport(
        score: null,
        status: HealthStatus.insufficientData,
        dataCoverage: 0,
        components: [fakeComponent('asset_condition', score: null)],
      );
      await pumpHealth(tester);
      expect(find.text(HealthText.insufficient), findsOneWidget);
      expect(find.text(HealthText.insufficientBody), findsOneWidget);
      expect(find.textContaining('0 ${HealthText.outOf}'), findsNothing);
    });

    testWidgets('an unmeasured component says its weight was dropped', (
      tester,
    ) async {
      repository.report = fakeReport(
        components: [
          fakeComponent(
            'safety',
            weight: 15,
            score: null,
            reasons: ['no_safety_tasks'],
          ),
        ],
      );
      await pumpHealth(tester);
      expect(
        find.text(HealthText.notMeasured),
        findsNothing,
        reason: 'it is part of a joined line',
      );
      expect(find.textContaining(HealthText.notMeasured), findsOneWidget);
      expect(find.text(HealthText.notMeasuredNote), findsOneWidget);
      expect(find.text(HealthText.reasonNoSafetyTasks), findsOneWidget);
    });

    testWidgets('a full mark on alerts carries its disclaimer', (tester) async {
      repository.report = fakeReport();
      await pumpHealth(tester);
      // Component details sit below the intro and the score card.
      await tester.scrollUntilVisible(
        find.text(HealthText.reasonAlertingNotImplemented),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text(HealthText.reasonAlertingNotImplemented),
        findsOneWidget,
      );
    });

    testWidgets('a stale snapshot says so', (tester) async {
      repository.report = fakeReport(stale: true);
      await pumpHealth(tester);
      expect(find.text(HealthText.stale), findsOneWidget);
    });

    testWidgets('an unknown component code is shown as unknown, not guessed', (
      tester,
    ) async {
      repository.report = fakeReport(
        components: [
          fakeComponent(
            'future_component',
            score: 50,
            reasons: ['future_reason'],
          ),
        ],
      );
      await pumpHealth(tester);
      expect(find.text(HealthText.componentUnknown), findsOneWidget);
      expect(find.text(HealthText.reasonUnknown), findsOneWidget);
    });

    testWidgets('the breakdown survives a large font setting', (tester) async {
      repository.report = fakeReport();
      await pumpHealth(tester, scale: 2);
      expect(tester.takeException(), isNull);
    });
  });
}
