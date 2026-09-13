import 'dart:async';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/alerts/domain/attention.dart';
import 'package:bayti/features/alerts/presentation/attention_controller.dart';
import 'package:bayti/features/alerts/presentation/attention_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/attention_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/attention_fake.dart';
import '../../support/scope.dart';

HomeAttention item() => HomeAttention(
  kind: AttentionKind.maintenance,
  sourceId: 'task-1',
  assetId: 'asset-1',
  assetName: 'مكيف غرفة الجلوس',
  title: 'تنظيف الفلتر',
  dueOn: DateTime(2030, 1, 1),
  daysRemaining: -1,
  priority: AttentionPriority.urgent,
);

class PendingRepository implements AttentionRepository {
  final pending = Completer<List<HomeAttention>>();
  int calls = 0;
  @override
  Future<List<HomeAttention>> list(String homeId) {
    calls++;
    return pending.future;
  }
}

void main() {
  test('permission failure clears previously visible records', () async {
    final repo = FakeAttentionRepository()..items = [item()];
    final controller = AttentionController(
      repository: repo,
      home: testScope().home,
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(controller.items, hasLength(1));
    repo.failure = const AppFailure(FailureCode.denied);
    await controller.load();
    expect(controller.items, isEmpty);
    expect(controller.error, isNotNull);
    repo.failure = null;
    await controller.load();
    expect(controller.error, isNull);
    expect(controller.items, hasLength(1));
  });
  test('viewer cannot fetch protected data', () async {
    final repo = FakeAttentionRepository();
    final controller = AttentionController(
      repository: repo,
      home: testScope(role: HomeRole.viewer).home,
    );
    addTearDown(controller.dispose);
    await controller.load();
    expect(repo.calls, 0);
    expect(controller.error, isNotNull);
  });
  test('overlapping refresh and completion after disposal are safe', () async {
    final repo = PendingRepository();
    final controller = AttentionController(
      repository: repo,
      home: testScope().home,
    );
    final pending = controller.load();
    await controller.load();
    expect(repo.calls, 1);
    controller.dispose();
    repo.pending.complete([item()]);
    await pending;
    expect(controller.items, isEmpty);
  });
  Future<void> show(
    WidgetTester tester,
    FakeAttentionRepository repo, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: AttentionPage(scope: testScope(attention: repo)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'server priority is preserved despite device date and supports Arabic 200% text',
    (tester) async {
      final repo = FakeAttentionRepository()..items = [item()];
      await show(tester, repo, scale: 2);
      expect(find.text(AttentionText.urgent), findsOneWidget);
      expect(find.text(AttentionText.soon), findsNothing);
      expect(tester.takeException(), isNull);
      expect(
        Directionality.of(tester.element(find.text(AttentionText.urgent))),
        TextDirection.rtl,
      );
    },
  );
  testWidgets('refresh shows the live empty result when work is resolved', (
    tester,
  ) async {
    final repo = FakeAttentionRepository()..items = [item()];
    await show(tester, repo);
    repo.items = [];
    await tester.tap(find.byTooltip(AttentionText.refresh));
    await tester.pumpAndSettle();
    expect(find.text(AttentionText.empty), findsOneWidget);
    expect(find.byKey(const ValueKey('maintenance:task-1')), findsNothing);
  });
}
