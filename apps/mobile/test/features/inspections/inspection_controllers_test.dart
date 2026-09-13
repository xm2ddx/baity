import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:bayti/features/inspections/presentation/inspection_controllers.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/inspection_fake.dart';

void main() {
  late FakeInspectionRepository repository;

  setUp(() => repository = FakeInspectionRepository());

  Home homeFor(HomeRole role) =>
      Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1);

  InspectionReportController reportController(
    String id, {
    HomeRole role = HomeRole.owner,
  }) => InspectionReportController(
    repository: repository,
    home: homeFor(role),
    reportId: id,
  );

  test(
    'a retried start reuses its key, so no second draft is created',
    () async {
      final controller = InspectionsController(
        repository: repository,
        home: homeFor(HomeRole.member),
      );
      await controller.load();
      repository.failuresRemaining = 1;

      expect(await controller.start(InspectionKind.moveIn), isNull);
      expect(await controller.start(InspectionKind.moveIn), isNotNull);
      expect(repository.startKeys, hasLength(2));
      expect(repository.startKeys[0], repository.startKeys[1]);
      expect(repository.reports, hasLength(1));

      await controller.start(InspectionKind.periodic);
      expect(repository.startKeys[2], isNot(repository.startKeys[1]));
    },
  );

  test('a viewer has no inspections and cannot start one', () async {
    repository.denied = true;
    final controller = InspectionsController(
      repository: repository,
      home: homeFor(HomeRole.viewer),
    );
    await controller.load();

    expect(controller.denied, isTrue);
    expect(controller.canStart, isFalse);
    expect(await controller.start(InspectionKind.moveIn), isNull);
    expect(repository.startKeys, isEmpty);
  });

  test('a failed load never renders as an empty report', () async {
    repository.reports['r1'] = fakeReport('r1');
    repository.failuresRemaining = 1;
    final controller = reportController('r1');

    expect(await controller.load(), isFalse);
    expect(controller.loaded, isFalse);
    expect(controller.report, isNull);

    expect(await controller.load(), isTrue);
    expect(controller.report!.id, 'r1');
  });

  test('readings leave as exact decimal text; bad ones never leave', () async {
    repository.reports['r1'] = fakeReport('r1');
    final controller = reportController('r1');
    await controller.load();

    expect(
      await controller.saveDetails(
        electricity: '١٢٣٤٥٫٥',
        water: ' 678.125 ',
        keys: '٣',
        remotes: '',
        notes: '  عند الباب  ',
      ),
      isTrue,
    );
    final draft = repository.detailDrafts.single;
    expect(draft.electricityKwh, '12345.5');
    expect(draft.waterM3, '678.125');
    expect(draft.keysCount, 3);
    expect(draft.remotesCount, isNull);
    expect(draft.notes, 'عند الباب');

    for (final bad in ['-1', '1.2345', '1e3', '12,5']) {
      expect(
        await controller.saveDetails(
          electricity: bad,
          water: '',
          keys: '',
          remotes: '',
          notes: '',
        ),
        isFalse,
        reason: bad,
      );
    }
    for (final badCount in ['1001', '2.5', '-1']) {
      expect(
        await controller.saveDetails(
          electricity: '',
          water: '',
          keys: badCount,
          remotes: '',
          notes: '',
        ),
        isFalse,
        reason: badCount,
      );
    }
    expect(repository.detailDrafts, hasLength(1));
  });

  test('a condition change carries the item revision', () async {
    repository.reports['r1'] = fakeReport(
      'r1',
      items: [fakeItem('i1', revision: 4)],
    );
    final controller = reportController('r1');
    await controller.load();

    expect(
      await controller.setCondition(
        controller.report!.items.single,
        ItemCondition.minorDamage,
        ' خدش ',
      ),
      isTrue,
    );
    final update = repository.itemUpdates.single;
    expect(update.revision, 4);
    expect(update.condition, ItemCondition.minorDamage);
    expect(update.notes, 'خدش');
    expect(
      controller.report!.items.single.condition,
      ItemCondition.minorDamage,
    );
  });

  test('a finalized report refuses edits before anything is sent', () async {
    repository.reports['r1'] = fakeReport(
      'r1',
      state: InspectionState.finalized,
      canCorrect: true,
      finalizedAt: DateTime.utc(2026, 9, 13, 9),
    );
    final controller = reportController('r1');
    await controller.load();

    expect(controller.canEdit, isFalse);
    expect(
      await controller.setCondition(
        controller.report!.items.single,
        ItemCondition.good,
        '',
      ),
      isFalse,
    );
    expect(
      await controller.saveDetails(
        electricity: '1',
        water: '',
        keys: '',
        remotes: '',
        notes: '',
      ),
      isFalse,
    );
    expect(await controller.finalize(), isFalse);
    expect(await controller.addRoom('room-9'), isFalse);
    expect(repository.itemUpdates, isEmpty);
    expect(repository.detailDrafts, isEmpty);
    expect(repository.finalized, isEmpty);
    expect(repository.addKeys, isEmpty);
  });

  test('an empty report is not sent for finalisation', () async {
    repository.reports['r1'] = fakeReport('r1', items: const []);
    final controller = reportController('r1');
    await controller.load();

    expect(await controller.finalize(), isFalse);
    expect(repository.finalized, isEmpty);
  });

  test('finalising closes the report and ends editing', () async {
    repository.reports['r1'] = fakeReport('r1');
    final controller = reportController('r1');
    await controller.load();

    expect(await controller.finalize(), isTrue);
    expect(controller.report!.state, InspectionState.finalized);
    expect(controller.report!.finalizedAt, isNotNull);
    expect(controller.canEdit, isFalse);
  });

  test(
    'a correction needs the server to allow it and leaves the original',
    () async {
      repository.reports['r1'] = fakeReport(
        'r1',
        state: InspectionState.finalized,
        finalizedAt: DateTime.utc(2026, 9, 13, 9),
      );
      final member = reportController('r1', role: HomeRole.member);
      await member.load();
      expect(await member.startCorrection(), isNull);
      expect(repository.correctionKeys, isEmpty);

      repository.reports['r2'] = fakeReport(
        'r2',
        state: InspectionState.finalized,
        canCorrect: true,
        finalizedAt: DateTime.utc(2026, 9, 13, 9),
        items: [fakeItem('i1', condition: ItemCondition.minorDamage)],
      );
      final owner = reportController('r2');
      await owner.load();
      final correction = await owner.startCorrection();

      expect(correction, isNotNull);
      expect(repository.reports[correction]!.correctsReportId, 'r2');
      expect(repository.reports[correction]!.state, InspectionState.draft);
      expect(
        repository.reports[correction]!.items.single.condition,
        ItemCondition.minorDamage,
      );
      expect(repository.reports['r2']!.state, InspectionState.finalized);
    },
  );

  test('adding a room reuses its key when retried', () async {
    repository.reports['r1'] = fakeReport('r1');
    final controller = reportController('r1');
    await controller.load();
    repository.failuresRemaining = 1;

    expect(await controller.addRoom('room-3'), isFalse);
    expect(await controller.addRoom('room-3'), isTrue);
    expect(repository.addKeys, hasLength(2));
    expect(repository.addKeys[0], repository.addKeys[1]);
    expect(controller.report!.items, hasLength(2));
  });

  test('an unavailable compared report does not hide the report', () async {
    repository.reports['before'] = fakeReport(
      'before',
      state: InspectionState.finalized,
      finalizedAt: DateTime.utc(2026, 9, 1),
    );
    repository.reports['after'] = fakeReport(
      'after',
      comparedReportId: 'before',
    );
    repository.readFailures.add('before');
    final controller = reportController('after');

    expect(await controller.load(), isTrue);
    expect(controller.report!.id, 'after');
    expect(controller.compared, isNull);
    expect(controller.comparedUnavailable, isTrue);
  });
}
