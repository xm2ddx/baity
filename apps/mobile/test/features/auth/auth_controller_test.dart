import 'package:bayti/core/failure.dart';
import 'package:bayti/features/auth/presentation/auth_controller.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

void main() {
  late FakeAuthRepository repository;
  late AuthController controller;

  setUp(() {
    repository = FakeAuthRepository();
    controller = AuthController(repository);
  });

  tearDown(() async {
    controller.dispose();
    await repository.close();
  });

  test(
    'rejects a malformed address before any request leaves the device',
    () async {
      await controller.sendCode('not-an-email');
      expect(repository.requestedCodes, isEmpty);
      expect(controller.error, isNotNull);
      expect(controller.codeEmail, isNull);
    },
  );

  test('normalizes the address and moves to the code step', () async {
    await controller.sendCode('  Owner@Example.Test ');
    expect(repository.requestedCodes, ['owner@example.test']);
    expect(controller.codeEmail, 'owner@example.test');
    expect(controller.error, isNull);
  });

  test(
    'throttles an immediate resend instead of hammering the provider',
    () async {
      await controller.sendCode('owner@example.test');
      await controller.sendCode('owner@example.test');
      expect(repository.requestedCodes, hasLength(1));
      expect(controller.error, isNotNull);
    },
  );

  test('refuses a code that was never requested', () async {
    await controller.verify('123456');
    expect(repository.verifiedCodes, isEmpty);
    expect(controller.error, isNotNull);
  });

  test('rejects a code with the wrong shape', () async {
    await controller.sendCode('owner@example.test');
    await controller.verify('12a');
    expect(repository.verifiedCodes, isEmpty);
    expect(controller.error, isNotNull);
  });

  test('verifies a well formed code and adopts the session', () async {
    await controller.sendCode('owner@example.test');
    await controller.verify(' 123456 ');
    expect(repository.verifiedCodes, ['123456']);
    expect(controller.userId, 'user-1');
  });

  test('surfaces a provider failure as guidance, not as a raw error', () async {
    repository.failure = const AppFailure(FailureCode.rateLimited);
    await controller.sendCode('owner@example.test');
    expect(controller.error, isNotNull);
    expect(controller.error, isNot(contains('AppFailure')));
    expect(controller.codeEmail, isNull);
  });

  test(
    'a revoked session arriving from the provider clears the user',
    () async {
      await controller.sendCode('owner@example.test');
      await controller.verify('123456');
      repository.emitSession(null);
      await Future<void>.delayed(Duration.zero);
      expect(controller.userId, isNull);
    },
  );

  test('sign out clears the local step state', () async {
    await controller.sendCode('owner@example.test');
    await controller.verify('123456');
    await controller.signOut();
    expect(repository.signOutCalls, 1);
    expect(controller.userId, isNull);
    expect(controller.codeEmail, isNull);
  });
}
