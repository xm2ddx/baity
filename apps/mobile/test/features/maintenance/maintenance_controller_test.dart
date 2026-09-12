import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/maintenance/domain/maintenance.dart';
import 'package:bayti/features/maintenance/presentation/maintenance_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/maintenance_fake.dart';

Home _home(HomeRole role) =>
    Home(id: 'home-1', name: 'فيلا', role: role, revision: 1);

void main() {
  late FakeMaintenanceRepository repository;

  MaintenanceController controllerFor(HomeRole role) =>
      MaintenanceController(repository: repository, home: _home(role));

  setUp(() => repository = FakeMaintenanceRepository());

  test('overdue comes from the server, not from the device clock', () async {
    // A task due far in the future but flagged overdue by the server stays
    // overdue here: a wrong device clock must not overrule the server (§52).
    repository.taskRows.addAll([
      fakeTask('task-1', overdue: true, dueOn: DateTime(2099)),
      fakeTask('task-2', dueOn: DateTime(2000)),
    ]);
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);

    await controller.load();
    expect(controller.overdue.map((task) => task.id), ['task-1']);
    expect(controller.upcoming.map((task) => task.id), ['task-2']);
  });

  test('a viewer may not work, an owner and a member may', () async {
    final viewer = controllerFor(HomeRole.viewer);
    addTearDown(viewer.dispose);
    expect(viewer.canWork, isFalse);

    final member = controllerFor(HomeRole.member);
    addTearDown(member.dispose);
    expect(member.canWork, isTrue);
  });

  test('a viewer completing is refused before a command is spent', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.viewer);
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.complete(
        fakeTask('task-1'),
        performedOn: DateTime(2026, 9, 1),
      ),
      isFalse,
    );
    expect(repository.completeKeys, isEmpty);
    expect(controller.error, isNotNull);
  });

  test('a completion date in the future is refused on the device', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();

    final tomorrow = DateTime.now().add(const Duration(days: 1));
    expect(
      await controller.complete(controller.tasks.single, performedOn: tomorrow),
      isFalse,
    );
    expect(repository.completeKeys, isEmpty);
  });

  test('today is accepted even though it is the boundary', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.member);
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.complete(
        controller.tasks.single,
        performedOn: DateTime.now(),
      ),
      isTrue,
    );
    expect(repository.completeKeys, hasLength(1));
    expect(
      controller.tasks,
      isEmpty,
      reason: 'the list reloads from the server',
    );
  });

  test('notes and the performer are trimmed away when empty', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();

    await controller.complete(
      controller.tasks.single,
      performedOn: DateTime(2026, 9, 1),
      notes: '   ',
      performedBy: '  ',
    );
    final event = repository.eventRows.single;
    expect(event.notes, isNull);
    expect(event.performedByLabel, isNull);
  });

  test('a skip without a reason never reaches the server', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.member);
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.skip(controller.tasks.single, reason: '   '),
      isFalse,
    );
    expect(repository.skipKeys, isEmpty);
    expect(
      await controller.skip(fakeTask('task-1'), reason: 'x' * 201),
      isFalse,
    );
  });

  test('a skip is recorded as a skip with its reason', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.member);
    addTearDown(controller.dispose);
    await controller.load();

    expect(
      await controller.skip(controller.tasks.single, reason: ' غير مستخدم '),
      isTrue,
    );
    expect(repository.lastSkipReason, 'غير مستخدم');
    expect(repository.eventRows.single.kind, MaintenanceEventKind.skipped);
  });

  test('a retry after an uncertain result reuses the same key', () async {
    repository.taskRows.add(fakeTask('task-1'));
    final controller = controllerFor(HomeRole.owner);
    addTearDown(controller.dispose);
    await controller.load();
    final task = controller.tasks.single;

    repository.failuresRemaining = 1;
    expect(
      await controller.complete(task, performedOn: DateTime(2026, 9, 1)),
      isFalse,
    );
    expect(
      await controller.complete(task, performedOn: DateTime(2026, 9, 1)),
      isTrue,
    );
    expect(
      repository.completeKeys,
      hasLength(1),
      reason: 'the first attempt never arrived',
    );
  });

  test(
    'a failed load reports guidance rather than an empty schedule',
    () async {
      repository.failuresRemaining = 1;
      final controller = controllerFor(HomeRole.owner);
      addTearDown(controller.dispose);

      expect(await controller.load(), isFalse);
      expect(controller.loaded, isFalse);
      expect(controller.error, isNotNull);
      expect(controller.error, isNot(contains('Exception')));
    },
  );
}
