import 'home_scope.dart';

/// After a home is deleted, this phone forgets what it kept for that home: the
/// offline emergency copy. A local storage failure is not fatal — the next time
/// the copy's home is asked for, the server refuses and the copy is removed.
Future<void> forgetHomeOnDevice(HomePorts ports, String homeId) async {
  final offline = ports.emergencyOffline;
  final user = offline?.currentUserId();
  if (offline == null || user == null) return;
  try {
    await offline.store.delete(user, homeId);
  } catch (_) {
    // See above: removed on the next refused read.
  }
}
