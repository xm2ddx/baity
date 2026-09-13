import 'dart:convert';

import 'package:bayti/app/sign_out.dart';
import 'package:bayti/features/emergency/data/secure_emergency_offline_store.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/domain/emergency_offline.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/emergency_fake.dart';
import '../../support/emergency_offline_fake.dart';
import '../../support/scope.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const sessionKey = 'bayti.auth.session.v1';
  late FlutterSecureStorage storage;
  late SecureEmergencyOfflineStore store;

  EmergencyOfflineCopy copyFor(String userId, String homeId) =>
      EmergencyOfflineCopy(
        userId: userId,
        homeId: homeId,
        savedAt: DateTime.utc(2026, 9, 13, 18),
        bootCount: 3,
        verifiedElapsed: const Duration(hours: 5),
        snapshot: EmergencySnapshot(
          information: fakeInformation(),
          contacts: [fakeContact('c1')],
          canManageContacts: true,
        ),
      );

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({sessionKey: 'session'});
    storage = const FlutterSecureStorage();
    store = SecureEmergencyOfflineStore(storage);
  });

  test('a copy is stored per user and home, and read back whole', () async {
    await store.write(copyFor('user-1', 'home-1'));
    await store.write(copyFor('user-2', 'home-1'));

    final mine = await store.read('user-1', 'home-1');
    expect(mine!.userId, 'user-1');
    expect(mine.snapshot.contacts.single.id, 'c1');
    expect(await store.read('user-1', 'home-2'), isNull);
  });

  test('a stored copy that is unreadable or not the caller\'s is removed, never shown', () async {
    const key = '${SecureEmergencyOfflineStore.keyPrefix}user-1.home-1';
    await storage.write(key: key, value: '{not json');
    expect(await store.read('user-1', 'home-1'), isNull);
    expect(await storage.read(key: key), isNull);

    await storage.write(
      key: key,
      value: jsonEncode(copyFor('user-2', 'home-1').toJson()),
    );
    expect(await store.read('user-1', 'home-1'), isNull);
    expect(await storage.read(key: key), isNull);
  });

  test(
    'deleting all copies leaves the session and everything else in place',
    () async {
      await store.write(copyFor('user-1', 'home-1'));
      await store.write(copyFor('user-1', 'home-2'));

      await store.deleteAll();

      expect(await store.read('user-1', 'home-1'), isNull);
      expect(await store.read('user-1', 'home-2'), isNull);
      expect(await storage.read(key: sessionKey), 'session');
    },
  );

  group('sign-out', () {
    test('removes the device copies, then signs out', () async {
      final fakeStore = FakeEmergencyOfflineStore();
      final ports = testScope(
        emergencyOffline: fakeOfflineServices(
          store: fakeStore,
          clock: FakeMonotonicClock(),
        ),
      ).ports;
      final order = <String>[];

      await signOutClearingDeviceCopies(ports, () async {
        order.add(
          fakeStore.deleteAllCalls == 1
              ? 'signed out after wipe'
              : 'signed out first',
        );
      });

      expect(order, ['signed out after wipe']);
    });

    test('still signs out when local storage fails', () async {
      final fakeStore = FakeEmergencyOfflineStore()
        ..failure = Exception('keystore unavailable');
      final ports = testScope(
        emergencyOffline: fakeOfflineServices(
          store: fakeStore,
          clock: FakeMonotonicClock(),
        ),
      ).ports;
      var signedOut = false;

      await signOutClearingDeviceCopies(ports, () async => signedOut = true);

      expect(signedOut, isTrue);
    });

    test('signs out normally when the platform keeps no copies', () async {
      var signedOut = false;
      await signOutClearingDeviceCopies(
        testScope().ports,
        () async => signedOut = true,
      );
      expect(signedOut, isTrue);
    });
  });
}
