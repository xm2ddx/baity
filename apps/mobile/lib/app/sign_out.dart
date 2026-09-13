import 'home_scope.dart';

/// Signing out removes what this device keeps for the account first: the
/// offline emergency copies (docs/OFFLINE.md). If local storage fails, the
/// sign-out still happens — a stuck copy is safer than a session that cannot
/// be ended.
Future<void> signOutClearingDeviceCopies(
  HomePorts ports,
  Future<void> Function() signOut,
) async {
  try {
    await ports.emergencyOffline?.store.deleteAll();
  } catch (_) {
    // Reported by the next open of the emergency screen, which finds the copy
    // under a user id no longer signed in and never shows it.
  }
  try {
    // The server drops this session's device on sign-out; stop re-sending its
    // token. The account's opt-in stays, so its next sign-in here resumes.
    await ports.pushRegistration?.stop();
  } catch (_) {}
  await signOut();
}
