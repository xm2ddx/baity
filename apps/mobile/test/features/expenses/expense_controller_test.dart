import 'package:bayti/core/failure.dart';
import 'package:bayti/features/expenses/domain/expense.dart';
import 'package:bayti/features/expenses/presentation/expense_controller.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/expense_fake.dart';

void main() {
  late FakeExpenseRepository repository;

  setUp(() => repository = FakeExpenseRepository());

  ExpenseController controllerFor(HomeRole role, {String? assetId}) =>
      ExpenseController(
        repository: repository,
        home: Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1),
        assetId: assetId,
      );

  test('an amount keeps the exact digits that were typed', () async {
    final controller = controllerFor(HomeRole.owner);
    final saved = await controller.save(
      amount: ' 450.10 ',
      currency: 'sar',
      occurredOn: DateTime(2026, 9, 1),
      kind: ExpenseKind.maintenance,
    );

    expect(saved, isTrue);
    // Not 450.1 and not 450.10000000000002: the string the server stores.
    expect(repository.lastAmount?.amount, '450.10');
    expect(repository.lastAmount?.currency, 'SAR');
  });

  test(
    'a third decimal on a two-decimal currency is refused, not rounded',
    () async {
      final controller = controllerFor(HomeRole.owner);
      final saved = await controller.save(
        amount: '450.123',
        currency: 'SAR',
        occurredOn: DateTime(2026, 9, 1),
        kind: ExpenseKind.purchase,
      );

      expect(saved, isFalse);
      expect(repository.rows, isEmpty);
      expect(
        controller.error,
        failureMessage(const AppFailure(FailureCode.invalidInput)),
      );
    },
  );

  test('money cannot have been spent tomorrow', () async {
    final controller = controllerFor(HomeRole.owner);
    final saved = await controller.save(
      amount: '100',
      currency: 'SAR',
      occurredOn: DateTime.now().add(const Duration(days: 1)),
      kind: ExpenseKind.repair,
    );

    expect(saved, isFalse);
    expect(repository.rows, isEmpty);
  });

  test(
    'a refund is recorded as its own kind, never as a negative amount',
    () async {
      final controller = controllerFor(HomeRole.owner);
      await controller.save(
        amount: '75.00',
        currency: 'SAR',
        occurredOn: DateTime(2026, 9, 2),
        kind: ExpenseKind.refund,
      );

      expect(repository.lastKind, ExpenseKind.refund);
      expect(repository.lastAmount?.amount, '75.00');
      expect(repository.lastAmount!.amount.startsWith('-'), isFalse);
    },
  );

  test('a minus sign is not an amount', () async {
    final controller = controllerFor(HomeRole.owner);
    expect(
      await controller.save(
        amount: '-75.00',
        currency: 'SAR',
        occurredOn: DateTime(2026, 9, 2),
        kind: ExpenseKind.refund,
      ),
      isFalse,
    );
    expect(repository.rows, isEmpty);
  });

  test('a viewer cannot record spending', () async {
    final controller = controllerFor(HomeRole.viewer);
    expect(controller.canRecord, isFalse);
    expect(
      await controller.save(
        amount: '10',
        currency: 'SAR',
        occurredOn: DateTime(2026, 9, 1),
        kind: ExpenseKind.other,
      ),
      isFalse,
    );
    expect(repository.saveKeys, isEmpty);
  });

  test('a member records but never deletes history', () async {
    final controller = controllerFor(HomeRole.member);
    expect(controller.canRecord, isTrue);
    expect(controller.canDelete, isFalse);

    expect(await controller.delete(fakeExpense('expense-1')), isFalse);
    expect(repository.deleted, isEmpty);
    expect(
      controller.error,
      failureMessage(const AppFailure(FailureCode.denied)),
    );
  });

  test('retrying the same amount reuses one key; a corrected amount gets a new one', () async {
    final controller = controllerFor(HomeRole.owner);
    repository.failuresRemaining = 1;
    repository.failure = const AppFailure(FailureCode.unavailable);

    await controller.save(
      amount: '450.00',
      currency: 'SAR',
      occurredOn: DateTime(2026, 9, 1),
      kind: ExpenseKind.maintenance,
    );
    await controller.save(
      amount: '450.00',
      currency: 'SAR',
      occurredOn: DateTime(2026, 9, 1),
      kind: ExpenseKind.maintenance,
    );
    await controller.save(
      amount: '540.00',
      currency: 'SAR',
      occurredOn: DateTime(2026, 9, 1),
      kind: ExpenseKind.maintenance,
    );

    expect(repository.saveKeys.length, 3);
    // The retry of the identical payload must not be able to charge twice.
    expect(repository.saveKeys[0], repository.saveKeys[1]);
    expect(repository.saveKeys[2], isNot(repository.saveKeys[1]));
  });

  test('a failed load never renders as an empty ledger', () async {
    final controller = controllerFor(HomeRole.owner);
    repository.rows.add(fakeExpense('expense-1'));
    repository.failuresRemaining = 1;

    expect(await controller.load(), isFalse);
    expect(controller.loaded, isFalse);
    expect(controller.expenses, isEmpty);
    expect(controller.error, isNotNull);

    expect(await controller.load(), isTrue);
    expect(controller.loaded, isTrue);
    expect(controller.expenses.single.id, 'expense-1');
  });

  test('an appliance ledger shows only that appliance', () async {
    repository.rows.addAll([
      fakeExpense('expense-1', assetId: 'asset-1'),
      fakeExpense('expense-2', assetId: 'asset-2'),
    ]);
    final controller = controllerFor(HomeRole.owner, assetId: 'asset-1');
    await controller.load();

    expect(controller.expenses.single.id, 'expense-1');
    // Totals stay household-wide, so the appliance page cannot imply the home
    // only ever spent this much.
    expect(controller.totals.single.entries, 2);
  });

  test('an unknown kind is never sent to the server', () async {
    final controller = controllerFor(HomeRole.owner);
    expect(
      await controller.save(
        amount: '10',
        currency: 'SAR',
        occurredOn: DateTime(2026, 9, 1),
        kind: ExpenseKind.unknown,
      ),
      isFalse,
    );
    expect(repository.saveKeys, isEmpty);
  });
}
