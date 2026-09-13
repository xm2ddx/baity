import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/account.dart';

class SupabaseAccountRepository implements AccountRepository {
  SupabaseAccountRepository(this.client);
  final SupabaseClient client;

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '22023' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on FunctionException catch (error) {
      throw AppFailure(switch (error.status) {
        429 => FailureCode.rateLimited,
        401 || 403 => FailureCode.denied,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  static DateTime? _date(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  static List<PlannedHome> _homes(Object? value) => [
    if (value is List)
      for (final row in value)
        if (row is Map && row['id'] is String && row['name'] is String)
          PlannedHome(id: row['id'] as String, name: row['name'] as String),
  ];

  @override
  Future<AccountStatus> status() => _guard(() async {
    final row = await client.rpc('my_account') as Map<String, dynamic>;
    return AccountStatus(
      state: switch (row['status']) {
        'active' => AccountState.active,
        'deleting' => AccountState.deleting,
        _ => AccountState.unknown,
      },
      deletionDueAt: _date(row['deletion_due_at']),
    );
  });

  @override
  Future<AccountDeletionPlan> deletionPlan() => _guard(() async {
    final row =
        await client.rpc('account_deletion_plan') as Map<String, dynamic>;
    return AccountDeletionPlan(
      blockedHomes: _homes(row['blocked_homes']),
      deletedHomes: _homes(row['deleted_homes']),
    );
  });

  @override
  Future<String> beginDeletionReauth() =>
      _guard(() async => await client.rpc('begin_account_reauth') as String);

  /// The same server-side verifier as home deletion: the client only relays the
  /// code and never learns whether the attestation row changed.
  Future<void> _reauth(String action, String challenge, [String? code]) =>
      _guard(() async {
        await client.functions.invoke(
          'home-reauth',
          body: {'action': action, 'challenge': challenge, 'code': ?code},
        );
      });

  @override
  Future<void> requestReauthCode(String challenge) =>
      _reauth('request', challenge);

  @override
  Future<void> verifyReauthCode(String challenge, String code) =>
      _reauth('verify', challenge, code);

  @override
  Future<DateTime> requestDeletion(String challenge) => _guard(() async {
    final row = await client.rpc(
      'request_account_deletion',
      params: {'p_challenge': challenge},
    ) as Map<String, dynamic>;
    final due = _date(row['deletion_due_at']);
    if (due == null) throw const AppFailure(FailureCode.unavailable);
    return due;
  });

  @override
  Future<void> cancelDeletion() =>
      _guard(() async => client.rpc('cancel_account_deletion'));
}
