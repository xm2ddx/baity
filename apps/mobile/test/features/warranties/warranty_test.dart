import 'dart:async';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/warranties/domain/warranty.dart';
import 'package:bayti/features/warranties/presentation/warranty_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/warranty_fake.dart';

const ownedHome = Home(
  id: 'home',
  name: 'المنزل',
  role: HomeRole.owner,
  revision: 1,
);
const draft = WarrantyDraft(
  coverageScope: 'المحرك',
  term: WarrantyTerm.unknown,
);

void main() {
  test(
    'calendar parsing accepts leap days and rejects normalized invalid dates',
    () {
      expect(warrantyDateText(warrantyDate('2028-02-29')), '2028-02-29');
      for (final value in [
        '2027-02-29',
        '2026-02-30',
        '2026-13-01',
        '2026-01-00',
        '1899-12-31',
        '2026-1-1',
        '2026-01-01T00:00:00Z',
      ]) {
        expect(() => warrantyDate(value), throwsA(isA<AppFailure>()));
      }
    },
  );
  test(
    'fixed requires expiry, accepts unknown start and same-day coverage',
    () {
      expect(
        () => const WarrantyDraft(
          coverageScope: 'x',
          term: WarrantyTerm.fixed,
        ).fields(),
        throwsA(isA<AppFailure>()),
      );
      expect(
        const WarrantyDraft(
          coverageScope: 'x',
          term: WarrantyTerm.fixed,
          endDate: '2028-01-01',
        ).fields()['start_date'],
        null,
      );
      expect(
        const WarrantyDraft(
          coverageScope: 'x',
          term: WarrantyTerm.fixed,
          startDate: '2028-01-01',
          endDate: '2028-01-01',
        ).fields()['end_date'],
        '2028-01-01',
      );
      expect(
        () => const WarrantyDraft(
          coverageScope: 'x',
          term: WarrantyTerm.fixed,
          startDate: '2029-01-01',
          endDate: '2028-01-01',
        ).fields(),
        throwsA(isA<AppFailure>()),
      );
    },
  );
  test('lifetime and unknown cannot carry invented expiry; future enum stays unsupported', () {
    for (final term in [WarrantyTerm.unknown, WarrantyTerm.lifetime]) {
      expect(
        WarrantyDraft(coverageScope: 'x', term: term).fields()['end_date'],
        null,
      );
      expect(
        () => WarrantyDraft(
          coverageScope: 'x',
          term: term,
          endDate: '2030-01-01',
        ).fields(),
        throwsA(isA<AppFailure>()),
      );
    }
    expect(WarrantyTerm.fromCode('future'), WarrantyTerm.unsupported);
    expect(
      () => WarrantyDraft(
        coverageScope: 'x',
        term: WarrantyTerm.fromCode('future'),
      ).fields(),
      throwsA(isA<AppFailure>()),
    );
  });
  test('bounded Unicode fields and blank scope are validated before I/O', () {
    expect(
      () => const WarrantyDraft(
        coverageScope: '  ',
        term: WarrantyTerm.unknown,
      ).fields(),
      throwsA(isA<AppFailure>()),
    );
    expect(
      () => WarrantyDraft(
        coverageScope: 'x',
        term: WarrantyTerm.unknown,
        notes: 'ن' * 2001,
      ).fields(),
      throwsA(isA<AppFailure>()),
    );
    expect(
      WarrantyDraft(
        coverageScope: '🏠' * 200,
        term: WarrantyTerm.unknown,
      ).fields()['coverage_scope'],
      '🏠' * 200,
    );
  });

  late FakeWarrantyRepository repo;
  late WarrantyController controller;
  setUp(() {
    repo = FakeWarrantyRepository();
    controller = WarrantyController(
      repository: repo,
      home: ownedHome,
      assetId: 'asset',
    );
  });
  tearDown(() => controller.dispose());
  test('uncertain saves reuse key, changed payload gets a new one', () async {
    repo.writeFailure = const AppFailure(FailureCode.unavailable);
    expect(await controller.save(draft), false);
    expect(await controller.save(draft), false);
    expect(repo.keys[0], repo.keys[1]);
    await controller.save(
      const WarrantyDraft(coverageScope: 'آخر', term: WarrantyTerm.unknown),
    );
    expect(repo.keys[2], isNot(repo.keys[0]));
    repo.writeFailure = null;
    expect(await controller.save(draft), true);
    expect(controller.records.length, 1);
  });
  test('confirmed save followed by failed read still closes form, preventing duplicate create', () async {
    repo.readFailure = const AppFailure(FailureCode.unavailable);
    expect(await controller.save(draft), true);
    expect(repo.saves, 1);
    expect(controller.error, isNotNull);
    repo.readFailure = null;
    await controller.load();
    expect(controller.records.length, 1);
  });
  test('double tap cannot submit two pending writes', () async {
    repo.pendingWrite = Completer<void>();
    final first = controller.save(draft);
    expect(await controller.save(draft), false);
    repo.pendingWrite!.complete();
    expect(await first, true);
    expect(repo.saves, 1);
  });
  test('denied refresh clears private records', () async {
    await controller.save(draft);
    repo.readFailure = const AppFailure(FailureCode.denied);
    await controller.load();
    expect(controller.records, isEmpty);
  });
  test(
    'member cannot delete; viewer never requests private records or writes',
    () async {
      final viewer = WarrantyController(
        repository: repo,
        home: const Home(
          id: 'h',
          name: 'h',
          role: HomeRole.viewer,
          revision: 1,
        ),
        assetId: 'asset',
      );
      final member = WarrantyController(
        repository: repo,
        home: const Home(
          id: 'h',
          name: 'h',
          role: HomeRole.member,
          revision: 1,
        ),
        assetId: 'asset',
      );
      addTearDown(viewer.dispose);
      addTearDown(member.dispose);
      await viewer.load();
      expect(await viewer.save(draft), false);
      expect(
        await member.delete(const Warranty(id: 'w', revision: 1, draft: draft)),
        false,
      );
      expect(repo.reads + repo.saves + repo.deletes, 0);
    },
  );
  test('late read after disposal cannot repopulate state', () async {
    final disposable = WarrantyController(
      repository: repo,
      home: ownedHome,
      assetId: 'asset',
    );
    repo.pendingRead = Completer<List<Warranty>>();
    final pending = disposable.load();
    disposable.dispose();
    repo.pendingRead!.complete([
      const Warranty(id: 'w', revision: 1, draft: draft),
    ]);
    await pending;
    expect(disposable.records, isEmpty);
  });
}
