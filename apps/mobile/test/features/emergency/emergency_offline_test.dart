import 'package:bayti/core/failure.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/domain/emergency_offline.dart';
import 'package:bayti/features/emergency/presentation/emergency_controller.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/emergency_text.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/emergency_fake.dart';
import '../../support/emergency_offline_fake.dart';

void main() {
  late FakeEmergencyRepository repository;
  late FakeEmergencyOfflineStore store;
  late FakeMonotonicClock clock;

  final savedAt = DateTime.utc(2026, 9, 13, 18);

  setUp(() {
    repository = FakeEmergencyRepository()
      ..snapshot = EmergencySnapshot(
        information: fakeInformation(mainBreaker: 'خلف باب المطبخ'),
        contacts: [fakeContact('c1')],
        canManageContacts: true,
      );
    store = FakeEmergencyOfflineStore();
    clock = FakeMonotonicClock();
  });

  EmergencyController controllerFor({
    HomeRole role = HomeRole.owner,
    String? userId = 'user-1',
  }) => EmergencyController(
    repository: repository,
    home: Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1),
    offline: fakeOfflineServices(store: store, clock: clock, userId: userId),
    wallClock: () => savedAt,
  );

  /// Loads from the server and turns the offline copy on, as a user would.
  Future<void> optIn() async {
    final controller = controllerFor();
    await controller.load();
    expect(await controller.enableOffline(), isTrue);
  }

  group('lease', () {
    EmergencyOfflineCopy copyAt(int bootCount, Duration elapsed) =>
        EmergencyOfflineCopy(
          userId: 'user-1',
          homeId: 'home-1',
          snapshot: const EmergencySnapshot(
            information: null,
            contacts: [],
            canManageContacts: false,
          ),
          savedAt: savedAt,
          bootCount: bootCount,
          verifiedElapsed: elapsed,
        );

    test('valid for 24 hours on the same boot, measured on the boot clock', () {
      final copy = copyAt(3, const Duration(hours: 5));
      expect(
        evaluateOfflineLease(
          copy,
          const BootClock(bootCount: 3, elapsed: Duration(hours: 29)),
        ),
        OfflineLeaseState.valid,
      );
      expect(
        evaluateOfflineLease(
          copy,
          const BootClock(
            bootCount: 3,
            elapsed: Duration(hours: 29, milliseconds: 1),
          ),
        ),
        OfflineLeaseState.expired,
      );
    });

    test('a restart, or time since boot going backwards, locks the copy', () {
      final copy = copyAt(3, const Duration(hours: 5));
      expect(
        evaluateOfflineLease(
          copy,
          const BootClock(bootCount: 4, elapsed: Duration(hours: 6)),
        ),
        OfflineLeaseState.restarted,
      );
      expect(
        evaluateOfflineLease(
          copy,
          const BootClock(bootCount: 3, elapsed: Duration(hours: 1)),
        ),
        OfflineLeaseState.restarted,
      );
    });

    test('no trusted clock means no lease', () {
      expect(
        evaluateOfflineLease(copyAt(3, Duration.zero), null),
        OfflineLeaseState.unavailable,
      );
    });
  });

  test('a saved copy keeps every field of the record', () {
    final original = EmergencyOfflineCopy(
      userId: 'user-1',
      homeId: 'home-1',
      savedAt: savedAt,
      bootCount: 7,
      verifiedElapsed: const Duration(minutes: 90),
      snapshot: EmergencySnapshot(
        information: fakeInformation(
          water: 'تحت الدرج',
          extinguishers: const ['المطبخ', 'الممر'],
          smoke: const ['غرفة النوم'],
          instructions: 'افصل الكهرباء أولًا',
          restricted: true,
          revision: 4,
        ),
        contacts: [
          fakeContact('c1', phone: '+966551234567'),
          fakeContact('c2', kind: EmergencyContactKind.unknown),
        ],
        canManageContacts: false,
      ),
    );

    final restored = EmergencyOfflineCopy.fromJson(original.toJson());
    final info = restored.snapshot.information!;
    expect(restored.bootCount, 7);
    expect(restored.verifiedElapsed, const Duration(minutes: 90));
    expect(info.waterShutoffLocation, 'تحت الدرج');
    expect(info.extinguisherLocations, ['المطبخ', 'الممر']);
    expect(info.insuranceDocumentRestricted, isTrue);
    expect(info.revision, 4);
    expect(restored.snapshot.contacts.first.phone, '+966551234567');
    expect(restored.snapshot.contacts.last.kind, EmergencyContactKind.unknown);
    expect(
      () => EmergencyOfflineCopy.fromJson({...original.toJson(), 'v': 2}),
      throwsFormatException,
    );
  });

  group('controller', () {
    test(
      'turning it on saves what the server returns now, with a boot lease',
      () async {
        final controller = controllerFor();
        await controller.load();
        expect(controller.canChangeOfflineCopy, isTrue);

        repository.snapshot = EmergencySnapshot(
          information: fakeInformation(mainBreaker: 'نُقل إلى الممر'),
          contacts: const [],
          canManageContacts: true,
        );
        expect(await controller.enableOffline(), isTrue);

        final copy = store.copies['user-1/home-1']!;
        expect(
          copy.snapshot.information!.mainBreakerLocation,
          'نُقل إلى الممر',
        );
        expect(copy.bootCount, 3);
        expect(copy.verifiedElapsed, const Duration(hours: 5));
        expect(controller.offlineEnabled, isTrue);
      },
    );

    test('without a connection, a copy within its lease is shown and cannot be edited', () async {
      await optIn();
      clock.advance(const Duration(hours: 10));
      repository.failuresRemaining = 1;

      final controller = controllerFor();
      expect(await controller.load(), isFalse);

      expect(controller.showingOfflineCopy, isTrue);
      expect(controller.offlineSavedAt, savedAt);
      expect(controller.error, isNull);
      expect(
        controller.snapshot!.information!.mainBreakerLocation,
        'خلف باب المطبخ',
      );
      expect(controller.canEditInformation, isFalse);
      expect(controller.canManageContacts, isFalse);
      expect(controller.canChangeOfflineCopy, isFalse);
    });

    test('after 24 hours the copy is locked, not shown', () async {
      await optIn();
      clock.advance(const Duration(hours: 24, minutes: 1));
      repository.failuresRemaining = 1;

      final controller = controllerFor();
      await controller.load();

      expect(controller.showingOfflineCopy, isFalse);
      expect(controller.snapshot, isNull);
      expect(controller.offlineLock, OfflineLeaseState.expired);
      expect(controller.error, isNotNull);
    });

    test('a restart locks the copy until the phone reconnects', () async {
      await optIn();
      clock.restart();
      repository.failuresRemaining = 1;

      final locked = controllerFor();
      await locked.load();
      expect(locked.offlineLock, OfflineLeaseState.restarted);
      expect(locked.snapshot, isNull);

      final online = controllerFor();
      await online.load();
      expect(online.offlineLock, isNull);
      expect(
        store.copies['user-1/home-1']!.bootCount,
        4,
        reason: 'reconnecting renews the lease on the new boot',
      );
    });

    test('a server that says "no access" removes the copy', () async {
      await optIn();
      repository.snapshot = null;

      final controller = controllerFor();
      await controller.load();

      expect(controller.denied, isTrue);
      expect(store.copies, isEmpty);
      expect(controller.offlineEnabled, isFalse);
    });

    test('a refusal is an answer: the copy is removed, not shown', () async {
      await optIn();
      repository.failuresRemaining = 1;
      repository.failure = const AppFailure(FailureCode.denied);

      final controller = controllerFor();
      await controller.load();

      expect(controller.showingOfflineCopy, isFalse);
      expect(store.copies, isEmpty);
    });

    test('each visit with a connection renews the lease', () async {
      await optIn();
      clock.advance(const Duration(hours: 20));

      await controllerFor().load();
      expect(
        store.copies['user-1/home-1']!.verifiedElapsed,
        const Duration(hours: 25),
      );

      clock.advance(const Duration(hours: 20));
      repository.failuresRemaining = 1;
      final offline = controllerFor();
      await offline.load();
      expect(offline.showingOfflineCopy, isTrue, reason: '20h since renewal');
    });

    test('no copy is written for a home the user never opted into', () async {
      await controllerFor().load();
      expect(store.writes, 0);
      expect(store.copies, isEmpty);
    });

    test('turning it off deletes the copy', () async {
      final controller = controllerFor();
      await controller.load();
      await controller.enableOffline();
      expect(await controller.disableOffline(), isTrue);
      expect(store.copies, isEmpty);
      expect(controller.offlineEnabled, isFalse);
    });

    test('another account on the same phone never sees the copy', () async {
      await optIn();
      repository.failuresRemaining = 1;
      final other = controllerFor(userId: 'user-2');
      await other.load();
      expect(other.showingOfflineCopy, isFalse);
      expect(other.snapshot, isNull);
    });

    test(
      'without a trusted clock the option is not offered and nothing is saved',
      () async {
        clock.value = null;
        final controller = controllerFor();
        await controller.load();

        expect(controller.offlineSupported, isFalse);
        expect(controller.canChangeOfflineCopy, isFalse);
        expect(await controller.enableOffline(), isFalse);
        expect(store.writes, 0);
      },
    );

    test('a storage failure while saving is reported, not hidden', () async {
      final controller = controllerFor();
      await controller.load();
      store.failure = Exception('keystore unavailable');

      expect(await controller.enableOffline(), isFalse);
      expect(controller.error, EmergencyText.offlineSaveFailed);
      expect(controller.offlineEnabled, isFalse);
    });
  });
}
