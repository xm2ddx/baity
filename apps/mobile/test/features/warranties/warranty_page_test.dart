import 'package:bayti/core/failure.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/warranties/domain/warranty.dart';
import 'package:bayti/features/warranties/presentation/warranty_page.dart';
import 'package:bayti/l10n/warranty_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/scope.dart';
import '../../support/pump.dart';
import '../../support/warranty_fake.dart';

void main() {
  late FakeWarrantyRepository repo;
  setUp(() => repo = FakeWarrantyRepository());
  Future<void> open(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
    double scale = 1,
  }) => pumpScreen(
    tester,
    WarrantyPage(
      scope: testScope(
        home: Home(id: 'h', name: 'منزل', role: role, revision: 1),
        warranties: repo,
      ),
      assetId: 'a',
      assetName: 'الثلاجة',
    ),
    textScale: scale,
  );

  testWidgets('empty screen distinguishes no records from no warranty', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(WarrantyText.emptyHint), findsOneWidget);
  });
  testWidgets(
    'failed save preserves draft and successful retry closes the form',
    (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('warranty-add')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('warranty-scope')),
        'ضمان المحرك',
      );
      repo.writeFailure = const AppFailure(FailureCode.unavailable);
      await tester.tap(find.byKey(const Key('warranty-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.byKey(const Key('warranty-scope')))
            .controller!
            .text,
        'ضمان المحرك',
      );
      repo.writeFailure = null;
      await tester.tap(find.byKey(const Key('warranty-save')));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(repo.keys[0], repo.keys[1]);
      expect(find.text('ضمان المحرك'), findsOneWidget);
    },
  );
  testWidgets('invalid input stays open without calling the repository', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byKey(const Key('warranty-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('warranty-save')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(repo.saves, 0);
  });
  testWidgets('member can edit but cannot delete history', (tester) async {
    repo.rows = [
      const Warranty(
        id: 'w',
        revision: 1,
        draft: WarrantyDraft(
          coverageScope: 'المحرك',
          term: WarrantyTerm.lifetime,
        ),
      ),
    ];
    await open(tester, role: HomeRole.member);
    expect(find.text(WarrantyText.edit), findsOneWidget);
    expect(find.text(WarrantyText.remove), findsNothing);
  });
  testWidgets('viewer has no add button and never fetches contacts', (
    tester,
  ) async {
    await open(tester, role: HomeRole.viewer);
    expect(find.byKey(const Key('warranty-add')), findsNothing);
    expect(repo.reads, 0);
  });
  testWidgets('large text survives list and scrollable form', (tester) async {
    await open(tester, scale: 2);
    await tester.tap(find.byKey(const Key('warranty-add')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
