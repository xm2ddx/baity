import 'package:bayti/app/device_copies.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/domain/emergency_offline.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/emergency_offline_fake.dart';
import '../support/scope.dart';

EmergencyOfflineCopy _copy(String homeId) => EmergencyOfflineCopy(
  userId: 'user-1',
  homeId: homeId,
  savedAt: DateTime.utc(2026, 9, 13),
  bootCount: 1,
  verifiedElapsed: const Duration(hours: 1),
  snapshot: const EmergencySnapshot(
    information: null,
    contacts: [],
    canManageContacts: false,
  ),
);

void main() {
  test('deleting a home forgets only that home\'s offline copy', () async {
    final store = FakeEmergencyOfflineStore();
    await store.write(_copy('home-1'));
    await store.write(_copy('home-2'));
    final ports = testScope(
      emergencyOffline: fakeOfflineServices(
        store: store,
        clock: FakeMonotonicClock(),
      ),
    ).ports;

    await forgetHomeOnDevice(ports, 'home-1');

    expect(store.copies.keys, ['user-1/home-2']);
  });

  test(
    'a storage failure or no signed-in user does not stop the flow',
    () async {
      final failing = FakeEmergencyOfflineStore()
        ..failure = Exception('keystore unavailable');
      await forgetHomeOnDevice(
        testScope(
          emergencyOffline: fakeOfflineServices(
            store: failing,
            clock: FakeMonotonicClock(),
          ),
        ).ports,
        'home-1',
      );

      final store = FakeEmergencyOfflineStore();
      await store.write(_copy('home-1'));
      await forgetHomeOnDevice(
        testScope(
          emergencyOffline: fakeOfflineServices(
            store: store,
            clock: FakeMonotonicClock(),
            userId: null,
          ),
        ).ports,
        'home-1',
      );
      expect(store.copies, hasLength(1));

      await forgetHomeOnDevice(testScope().ports, 'home-1');
    },
  );
}
