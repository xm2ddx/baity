import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/homes_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  late FakeHomeRepository repository;
  late HomesController controller;

  setUp(() {
    repository = FakeHomeRepository();
    controller = HomesController(repository);
  });

  tearDown(() => controller.dispose());

  test('refresh loads what the server projects', () async {
    repository.homes.add(
      const Home(
        id: 'home-1',
        name: 'منزلي',
        role: HomeRole.viewer,
        revision: 3,
      ),
    );
    expect(await controller.refresh(), isTrue);
    expect(controller.homes.single.role, HomeRole.viewer);
    expect(controller.error, isNull);
  });

  test('rejects an empty or oversized name locally', () async {
    expect(await controller.create('   ', 'owner'), isFalse);
    expect(await controller.create('x' * 81, 'owner'), isFalse);
    expect(repository.createKeys, isEmpty);
  });

  test('rejects a tenure the server does not accept', () async {
    expect(await controller.create('منزلي', 'landlord'), isFalse);
    expect(repository.createKeys, isEmpty);
  });

  test(
    'a retry after an uncertain result reuses the same idempotency key',
    () async {
      repository.failuresRemaining = 1;
      expect(await controller.create('منزلي', 'owner'), isFalse);
      expect(await controller.create('منزلي', 'owner'), isTrue);
      expect(
        repository.createKeys,
        hasLength(1),
        reason: 'first attempt never reached the server',
      );
      final firstKey = repository.createKeys.single;

      // A new home starts a new key, so one failed create cannot swallow the next.
      expect(await controller.create('منزل آخر', 'tenant'), isTrue);
      expect(repository.createKeys.last, isNot(firstKey));
    },
  );

  test('changing the payload after a failure starts a new key', () async {
    repository.failuresRemaining = 1;
    expect(await controller.create('منزلي', 'owner'), isFalse);
    expect(await controller.create('منزلي', 'tenant'), isTrue);
    expect(repository.createKeys, hasLength(1));
  });

  test('a failure clears the list instead of showing stale rows', () async {
    repository.homes.add(
      const Home(
        id: 'home-1',
        name: 'منزلي',
        role: HomeRole.owner,
        revision: 1,
      ),
    );
    await controller.refresh();
    expect(controller.homes, hasLength(1));
    repository.failuresRemaining = 1;
    expect(await controller.refresh(), isFalse);
    expect(controller.homes, isEmpty);
    expect(controller.error, isNotNull);
  });

  test(
    'clear drops the previous account data and ignores an in-flight result',
    () async {
      repository.homes.add(
        const Home(
          id: 'home-1',
          name: 'منزلي',
          role: HomeRole.owner,
          revision: 1,
        ),
      );
      final pending = controller.refresh();
      controller.clear();
      expect(await pending, isFalse);
      expect(controller.homes, isEmpty);
    },
  );

  test('rename validates locally before spending a command', () async {
    const home = Home(
      id: 'home-1',
      name: 'منزلي',
      role: HomeRole.owner,
      revision: 1,
    );
    repository.homes.add(home);
    expect(await controller.rename(home, '  '), isFalse);
    expect(await controller.rename(home, 'فيلا الرياض'), isTrue);
    expect(controller.homes.single.name, 'فيلا الرياض');
  });
}
