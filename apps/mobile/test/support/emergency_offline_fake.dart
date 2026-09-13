import 'package:bayti/features/emergency/domain/emergency_offline.dart';

class FakeEmergencyOfflineStore implements EmergencyOfflineStore {
  final copies = <String, EmergencyOfflineCopy>{};
  Object? failure;
  int writes = 0;
  int deleteAllCalls = 0;

  String _key(String userId, String homeId) => '$userId/$homeId';

  void _maybeFail() {
    final pending = failure;
    if (pending != null) throw pending;
  }

  @override
  Future<EmergencyOfflineCopy?> read(String userId, String homeId) async {
    _maybeFail();
    return copies[_key(userId, homeId)];
  }

  @override
  Future<void> write(EmergencyOfflineCopy copy) async {
    writes++;
    _maybeFail();
    copies[_key(copy.userId, copy.homeId)] = copy;
  }

  @override
  Future<void> delete(String userId, String homeId) async {
    _maybeFail();
    copies.remove(_key(userId, homeId));
  }

  @override
  Future<void> deleteAll() async {
    deleteAllCalls++;
    _maybeFail();
    copies.clear();
  }
}

/// A boot clock a test can move forward or restart.
class FakeMonotonicClock implements MonotonicClock {
  BootClock? value = const BootClock(bootCount: 3, elapsed: Duration(hours: 5));

  @override
  Future<BootClock?> now() async => value;

  void advance(Duration by) => value = BootClock(
    bootCount: value!.bootCount,
    elapsed: value!.elapsed + by,
  );

  void restart() => value = BootClock(
    bootCount: value!.bootCount + 1,
    elapsed: const Duration(minutes: 2),
  );
}

EmergencyOfflineServices fakeOfflineServices({
  required FakeEmergencyOfflineStore store,
  required FakeMonotonicClock clock,
  String? userId = 'user-1',
}) => EmergencyOfflineServices(
  store: store,
  clock: clock,
  currentUserId: () => userId,
);
