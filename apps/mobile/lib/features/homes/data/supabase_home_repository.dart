import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/home.dart';
import '../domain/home_repository.dart';

/// Every call is a server command or query. Provider error codes are translated
/// into a closed failure set; raw SQL text, stack traces and provider payloads
/// never reach the UI or the logs (§46).
class SupabaseHomeRepository implements HomeRepository {
  SupabaseHomeRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '22023' || '23514' || '23502' || '23505' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on FunctionException catch (error) {
      throw AppFailure(switch (error.status) {
        400 || 422 => FailureCode.invalidInput,
        401 || 403 => FailureCode.denied,
        429 => FailureCode.rateLimited,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  /// The server returns `rename_home`'s new revision, but the list query is the
  /// single source of truth for what the client holds afterwards.
  @override
  Future<List<Home>> list() => _guard(() async {
    final rows = await client.rpc('list_my_homes') as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => Home(
            id: row['id'] as String,
            name: row['name'] as String,
            revision: row['revision'] as int,
            role: HomeRole.fromCode(row['role']),
            tenure: row['tenure'] as String?,
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<void> create(String name, String tenure, String operationId) =>
      _guard(() async {
        await client.rpc(
          'create_home',
          params: {'p_name': name, 'p_tenure': tenure, 'p_key': operationId},
        );
      });

  @override
  Future<void> rename(Home home, String name) => _guard(() async {
    await client.rpc(
      'rename_home',
      params: {'p_home': home.id, 'p_name': name, 'p_revision': home.revision},
    );
  });

  @override
  Future<List<HomeMember>> members(Home home) => _guard(() async {
    final rows = await client.rpc(
      'list_home_members',
      params: {'p_home': home.id},
    ) as List;
    return rows
        .cast<Map<String, dynamic>>()
        .map(
          (row) => HomeMember(
            userId: row['user_id'] as String,
            role: HomeRole.fromCode(row['role']),
            displayName: row['display_name'] as String?,
            joinedAt: DateTime.tryParse('${row['joined_at']}')?.toLocal(),
          ),
        )
        .toList(growable: false);
  });

  @override
  Future<List<HomeInvitationSummary>> invitations(Home home) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_home_invitations',
          params: {'p_home': home.id},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(
              (row) => HomeInvitationSummary(
                id: row['id'] as String,
                invitedEmail: row['invited_email'] as String,
                role: HomeRole.fromCode(row['role']),
                state: InvitationState.fromCode(row['state']),
                expiresAt: DateTime.tryParse('${row['expires_at']}')?.toLocal(),
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<HomeInvitation> invite(Home home, String email, HomeRole role) =>
      _guard(() async {
        final code = role.code;
        if (code == null) throw const AppFailure(FailureCode.invalidInput);
        final row = await client.rpc(
          'invite_home_member',
          params: {'p_home': home.id, 'p_email': email, 'p_role': code},
        ) as Map<String, dynamic>;
        return HomeInvitation(
          id: row['invitation_id'] as String,
          token: row['token'] as String,
        );
      });

  @override
  Future<void> acceptInvitation(String token) => _guard(() async {
    await client.rpc('accept_home_invitation', params: {'p_token': token});
  });

  @override
  Future<void> revokeMember(Home home, String userId) => _guard(() async {
    await client.rpc(
      'revoke_home_member',
      params: {'p_home': home.id, 'p_user': userId},
    );
  });

  @override
  Future<void> revokeInvitation(Home home, String invitationId) =>
      _guard(() async {
        await client.rpc(
          'revoke_home_invitation',
          params: {'p_home': home.id, 'p_invitation': invitationId},
        );
      });

  @override
  Future<String> beginReauth(Home home, String operation, String? target) =>
      _guard(() async {
        final challenge = await client.rpc(
          'begin_home_reauth',
          params: {
            'p_home': home.id,
            'p_operation': operation,
            'p_target': target,
          },
        );
        return challenge as String;
      });

  /// The code is sent and verified by the server-side verifier; the client only
  /// relays it and never learns whether the attestation row changed.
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
  Future<void> delete(Home home, String challenge) => _guard(() async {
    await client.rpc(
      'delete_home',
      params: {
        'p_home': home.id,
        'p_challenge': challenge,
        'p_revision': home.revision,
      },
    );
  });

  @override
  Future<void> acceptOwnership(Home home) => _guard(() async {
    await client.rpc(
      'accept_ownership',
      params: {'p_home': home.id, 'p_revision': home.revision},
    );
  });

  @override
  Future<void> transfer(Home home, String userId, String challenge) =>
      _guard(() async {
        await client.rpc(
          'transfer_home',
          params: {
            'p_home': home.id,
            'p_target': userId,
            'p_challenge': challenge,
            'p_revision': home.revision,
          },
        );
      });
}
