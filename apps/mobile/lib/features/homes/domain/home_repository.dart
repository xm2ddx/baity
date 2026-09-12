import 'home.dart';

/// Port for the home aggregate. Every method maps to one server command or query;
/// the client never writes a table directly, so authorization cannot be bypassed
/// by a compromised build (see ADR-0002).
abstract interface class HomeRepository {
  Future<List<Home>> list();

  /// [operationId] is the idempotency key: replaying it returns the same home
  /// instead of creating a second one after an uncertain network result.
  Future<void> create(String name, String tenure, String operationId);
  Future<void> rename(Home home, String name);

  Future<List<HomeMember>> members(Home home);
  Future<List<HomeInvitationSummary>> invitations(Home home);
  Future<HomeInvitation> invite(Home home, String email, HomeRole role);
  Future<void> acceptInvitation(String token);
  Future<void> revokeMember(Home home, String userId);
  Future<void> revokeInvitation(Home home, String invitationId);

  /// Sensitive operations: a challenge is opened, a fresh code is verified by the
  /// server-side verifier, and only then does the command run (§26).
  Future<String> beginReauth(Home home, String operation, String? target);
  Future<void> requestReauthCode(String challenge);
  Future<void> verifyReauthCode(String challenge, String code);
  Future<void> delete(Home home, String challenge);
  Future<void> acceptOwnership(Home home);
  Future<void> transfer(Home home, String userId, String challenge);
}

/// Operation names accepted by the reauth challenge command. Kept next to the
/// port so the string exists once.
abstract final class HomeReauthOperation {
  static const delete = 'delete_home';
  static const transfer = 'transfer_home';
}
