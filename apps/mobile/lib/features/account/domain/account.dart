/// Whether the signed-in account is in use or scheduled for deletion.
enum AccountState { active, deleting, unknown }

class AccountStatus {
  const AccountStatus({required this.state, this.deletionDueAt});

  final AccountState state;

  /// When a scheduled deletion becomes final. Until then it can be cancelled.
  final DateTime? deletionDueAt;
}

class PlannedHome {
  const PlannedHome({required this.id, required this.name});

  final String id;
  final String name;
}

/// What deleting the account would do to the homes the user owns.
class AccountDeletionPlan {
  const AccountDeletionPlan({
    required this.blockedHomes,
    required this.deletedHomes,
  });

  /// Shared with others: ownership must be transferred before deletion.
  final List<PlannedHome> blockedHomes;

  /// Owned alone: deleted with the account at the end of the grace period.
  final List<PlannedHome> deletedHomes;

  bool get blocked => blockedHomes.isNotEmpty;
}

abstract interface class AccountRepository {
  Future<AccountStatus> status();
  Future<AccountDeletionPlan> deletionPlan();
  Future<String> beginDeletionReauth();
  Future<void> requestReauthCode(String challenge);
  Future<void> verifyReauthCode(String challenge, String code);

  /// Returns the date the deletion becomes final.
  Future<DateTime> requestDeletion(String challenge);
  Future<void> cancelDeletion();
}
