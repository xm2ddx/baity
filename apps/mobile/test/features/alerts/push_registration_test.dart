import 'package:bayti/core/failure.dart';
import 'package:bayti/features/alerts/data/secure_push_device_store.dart';
import 'package:bayti/features/alerts/domain/push_registration.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/push_fake.dart';

void main() {
  late RecordingNotificationRepository repository;
  late FakePushTokenSource source;
  late FakePushDeviceStore store;
  String? user;

  setUp(() {
    repository = RecordingNotificationRepository();
    source = FakePushTokenSource();
    store = FakePushDeviceStore();
    user = 'user-1';
  });

  PushRegistration registration() => PushRegistration(
    repository: repository,
    source: source,
    store: store,
    currentUserId: () => user,
  );

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  group('turning alerts on', () {
    test(
      'asks once, then registers this installation and remembers the choice',
      () async {
        final push = registration();
        expect(await push.enable(), PushEnableResult.enabled);

        expect(source.prompts, 1);
        expect(source.allowCalls, 1);
        expect(repository.registrations.single, {
          'installation': store.installation,
          'platform': 'android',
          'token': source.value,
        });
        expect(store.enabled, {'user-1'});
        await push.stop();
      },
    );

    test('a refused permission sends nothing and remembers nothing', () async {
      source.afterPrompt = PushPermission.denied;
      expect(await registration().enable(), PushEnableResult.permissionDenied);

      expect(source.allowCalls, 0, reason: 'no token is created');
      expect(source.tokenReads, 0);
      expect(repository.registrations, isEmpty);
      expect(store.enabled, isEmpty);
    });

    test(
      'a missing or malformed token is an error, not a silent success',
      () async {
        for (final bad in [null, 'short', 'has space ${'x' * 40}']) {
          source.value = bad;
          await expectLater(
            registration().enable(),
            throwsA(
              isA<AppFailure>().having(
                (f) => f.code,
                'code',
                FailureCode.unavailable,
              ),
            ),
          );
        }
        expect(repository.registrations, isEmpty);
        expect(store.enabled, isEmpty);
      },
    );

    test('nobody signed in cannot register a device', () async {
      user = null;
      await expectLater(registration().enable(), throwsA(isA<AppFailure>()));
      expect(source.prompts, 0);
    });
  });

  group('after sign-in', () {
    test('an account that never opted in here is left alone', () async {
      source.current = PushPermission.granted;
      await registration().resume();
      expect(source.tokenReads, 0);
      expect(repository.registrations, isEmpty);
    });

    test('an opted-in account re-registers without any prompt', () async {
      store.enabled.add('user-1');
      source.current = PushPermission.granted;
      final push = registration();
      await push.resume();

      expect(source.prompts, 0);
      expect(repository.registrations, hasLength(1));
      await push.stop();
    });

    test('permission withdrawn in phone settings: nothing is sent', () async {
      store.enabled.add('user-1');
      source.current = PushPermission.denied;
      await registration().resume();
      expect(source.prompts, 0);
      expect(repository.registrations, isEmpty);
    });

    test('a server refusal (device switched off this session) clears the local choice', () async {
      store.enabled.add('user-1');
      source.current = PushPermission.granted;
      repository.registerFailure = const AppFailure(FailureCode.denied);

      await registration().resume();

      expect(store.enabled, isEmpty);
    });

    test(
      'a network failure keeps the choice for next time and never throws',
      () async {
        store.enabled.add('user-1');
        source.current = PushPermission.granted;
        repository.registerFailure = const AppFailure(FailureCode.unavailable);

        await registration().resume();

        expect(store.enabled, {'user-1'});
      },
    );
  });

  group('token changes', () {
    test('a new token is registered for the signed-in account', () async {
      final push = registration();
      await push.enable();
      source.refreshes.add('rotated-${'b' * 40}');
      await settle();

      expect(repository.registrations.last['token'], 'rotated-${'b' * 40}');
      await push.stop();
    });

    test(
      'a refusal on refresh clears the choice and stops following',
      () async {
        final push = registration();
        await push.enable();
        repository.registerFailure = const AppFailure(FailureCode.denied);
        source.refreshes.add('rotated-${'c' * 40}');
        await settle();
        expect(store.enabled, isEmpty);

        repository.registerFailure = null;
        source.refreshes.add('rotated-${'d' * 40}');
        await settle();
        expect(repository.registrations, hasLength(1));
      },
    );

    test(
      'after stop, or once another account signs in, refreshes are ignored',
      () async {
        final push = registration();
        await push.enable();

        user = 'user-2';
        source.refreshes.add('rotated-${'e' * 40}');
        await settle();
        expect(repository.registrations, hasLength(1));

        user = 'user-1';
        await push.stop();
        source.refreshes.add('rotated-${'f' * 40}');
        await settle();
        expect(repository.registrations, hasLength(1));
      },
    );
  });

  group('secure store', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUp(() => FlutterSecureStorage.setMockInitialValues({}));

    test(
      'one installation id per install, shared by concurrent callers',
      () async {
        final first = SecurePushDeviceStore(const FlutterSecureStorage());
        final ids = await Future.wait([
          first.installationId(),
          first.installationId(),
        ]);
        expect(ids[0], ids[1]);
        expect(ids[0], matches(RegExp(r'^[0-9a-f-]{36}$')));

        final reopened = SecurePushDeviceStore(const FlutterSecureStorage());
        expect(await reopened.installationId(), ids[0]);
      },
    );

    test('the opt-in is per account and can be withdrawn', () async {
      final store = SecurePushDeviceStore(const FlutterSecureStorage());
      await store.setEnabled('user-1', true);
      expect(await store.enabledFor('user-1'), isTrue);
      expect(await store.enabledFor('user-2'), isFalse);
      await store.setEnabled('user-1', false);
      expect(await store.enabledFor('user-1'), isFalse);
    });
  });
}
