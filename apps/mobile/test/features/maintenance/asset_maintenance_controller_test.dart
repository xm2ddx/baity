import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/maintenance/domain/maintenance.dart';
import 'package:bayti/features/maintenance/presentation/asset_maintenance_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/document_fake.dart';
import '../../support/maintenance_fake.dart';

Home _home(HomeRole role) =>
    Home(id: 'home-1', name: 'فيلا', role: role, revision: 1);

void main() {
  late FakeMaintenanceRepository maintenance;
  late FakeDocumentRepository documents;

  AssetMaintenanceController controllerFor(HomeRole role) =>
      AssetMaintenanceController(
        repository: maintenance,
        evidence: documents,
        documents: documents,
        home: _home(role),
        assetId: 'asset-1',
      );

  setUp(() {
    maintenance = FakeMaintenanceRepository();
    documents = FakeDocumentRepository();
  });

  test(
    'an owner loads plans, history and the documents that could be sources',
    () async {
      maintenance.planRows.add(fakePlan('plan-1'));
      documents.documents.addAll([
        fakeDocument('doc-1'),
        fakeDocument('doc-2', state: DocumentState.scanning),
      ]);
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);

      expect(await controller.load(), isTrue);
      expect(controller.plans, hasLength(1));
      expect(controller.evidenceCandidates.map((document) => document.id), [
        'doc-1',
      ]);
    },
  );

  test('a member reads but never manages a plan', () async {
    final controller = controllerFor(HomeRole.member);
    addTearDown(controller.dispose);
    await controller.load();

    expect(controller.canRead, isTrue);
    expect(controller.canManagePlans, isFalse);
    expect(
      controller.evidenceCandidates,
      isEmpty,
      reason: 'sources are only fetched for managers',
    );
    expect(
      await controller.savePlan(
        title: 'خطة',
        origin: RecommendationOrigin.user,
        recurrence: RecurrenceKind.month,
        anchorDate: DateTime(2026, 1, 31),
        safetyRequired: false,
        intervalCount: 3,
      ),
      isFalse,
    );
    expect(maintenance.planKeys, isEmpty);
  });

  test(
    'a manufacturer origin without a document is refused before any command',
    () async {
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(
        await controller.savePlan(
          title: 'تنظيف الفلتر',
          origin: RecommendationOrigin.manufacturer,
          recurrence: RecurrenceKind.month,
          anchorDate: DateTime(2026, 1, 31),
          safetyRequired: false,
          intervalCount: 3,
        ),
        isFalse,
      );
      expect(documents.evidenceKeys, isEmpty);
      expect(maintenance.planKeys, isEmpty);
    },
  );

  test(
    'a manufacturer plan registers its source first, then the plan',
    () async {
      documents.documents.add(fakeDocument('doc-1'));
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(
        await controller.savePlan(
          title: 'تنظيف الفلتر',
          origin: RecommendationOrigin.manufacturer,
          recurrence: RecurrenceKind.month,
          anchorDate: DateTime(2026, 1, 31),
          safetyRequired: true,
          intervalCount: 3,
          evidenceDocumentId: 'doc-1',
        ),
        isTrue,
      );
      expect(documents.evidenceKeys, hasLength(1));
      expect(
        maintenance.lastEvidenceSourceId,
        documents.evidenceRows.single.id,
      );
      expect(maintenance.planRows.single.hasEvidence, isTrue);
    },
  );

  test('a user plan carries no source even if a document is passed', () async {
    documents.documents.add(fakeDocument('doc-1'));
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();

    await controller.savePlan(
      title: 'فحص عام',
      origin: RecommendationOrigin.user,
      recurrence: RecurrenceKind.day,
      anchorDate: DateTime(2026, 1, 1),
      safetyRequired: false,
      intervalCount: 30,
      evidenceDocumentId: 'doc-1',
    );
    expect(
      documents.evidenceKeys,
      isEmpty,
      reason: 'no source is invented for a user plan',
    );
    expect(maintenance.lastEvidenceSourceId, isNull);
  });

  test('recurrence and interval must agree', () async {
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();

    Future<bool> save({required RecurrenceKind kind, int? interval}) =>
        controller.savePlan(
          title: 'خطة',
          origin: RecommendationOrigin.user,
          recurrence: kind,
          anchorDate: DateTime(2026, 1, 1),
          safetyRequired: false,
          intervalCount: interval,
        );

    expect(await save(kind: RecurrenceKind.once, interval: 3), isFalse);
    expect(await save(kind: RecurrenceKind.month), isFalse);
    expect(await save(kind: RecurrenceKind.month, interval: 0), isFalse);
    expect(await save(kind: RecurrenceKind.month, interval: 121), isFalse);
    expect(await save(kind: RecurrenceKind.once), isTrue);
    expect(maintenance.planKeys, hasLength(1));
  });

  test(
    'generating reports what was added and refuses a stopped plan',
    () async {
      maintenance.planRows.add(fakePlan('plan-1'));
      maintenance.generated = 4;
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);
      await controller.load();

      expect(await controller.generate(controller.plans.single), isTrue);
      expect(controller.generatedCount, 4);

      expect(
        await controller.generate(fakePlan('plan-2', active: false)),
        isFalse,
      );
      expect(controller.error, isNotNull);
    },
  );

  test('the generation notice is cleared by the next action', () async {
    maintenance.planRows.add(fakePlan('plan-1'));
    maintenance.generated = 2;
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();
    await controller.generate(controller.plans.single);
    expect(controller.generatedCount, 2);

    await controller.load();
    expect(controller.generatedCount, isNull);
  });

  test('deactivating passes the plan the server needs to match', () async {
    maintenance.planRows.add(fakePlan('plan-1'));
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();

    expect(await controller.deactivate(controller.plans.single), isTrue);
    expect(maintenance.deactivated?.id, 'plan-1');
  });
}
