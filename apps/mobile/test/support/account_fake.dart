import 'package:bayti/features/account/domain/account.dart';

class FakeAccountRepository implements AccountRepository {
  AccountStatus current = const AccountStatus(state: AccountState.active);
  AccountDeletionPlan plan = const AccountDeletionPlan(
    blockedHomes: [],
    deletedHomes: [PlannedHome(id: 'home-1', name: 'فيلا الرياض')],
  );
  DateTime due = DateTime.utc(2026, 10, 13);
  final calls = <String>[];
  Object? failure;
  Object? statusFailure;

  void _maybeFail() {
    final pending = failure;
    if (pending != null) throw pending;
  }

  @override
  Future<AccountStatus> status() async {
    calls.add('status');
    final pending = statusFailure;
    if (pending != null) throw pending;
    return current;
  }

  @override
  Future<AccountDeletionPlan> deletionPlan() async {
    calls.add('plan');
    _maybeFail();
    return plan;
  }

  @override
  Future<String> beginDeletionReauth() async {
    calls.add('begin');
    _maybeFail();
    return 'challenge-1';
  }

  @override
  Future<void> requestReauthCode(String challenge) async {
    calls.add('code:$challenge');
    _maybeFail();
  }

  @override
  Future<void> verifyReauthCode(String challenge, String code) async {
    calls.add('verify:$challenge:$code');
    _maybeFail();
  }

  @override
  Future<DateTime> requestDeletion(String challenge) async {
    calls.add('delete:$challenge');
    _maybeFail();
    current = AccountStatus(state: AccountState.deleting, deletionDueAt: due);
    return due;
  }

  @override
  Future<void> cancelDeletion() async {
    calls.add('cancel');
    _maybeFail();
    current = const AccountStatus(state: AccountState.active);
  }
}
