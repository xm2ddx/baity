import 'package:flutter/foundation.dart';

import '../../../core/failure.dart';
import '../domain/home.dart';
import '../domain/home_repository.dart';

/// Owns the household view for one home: directory, invitations and the
/// reauthenticated operations. All validation lives here so widgets only wire
/// input to intent.
class HomeDetailController extends ChangeNotifier {
  HomeDetailController({required this.repository, required this.home});

  final HomeRepository repository;
  final Home home;

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _codePattern = RegExp(r'^\d{6,8}$');

  List<HomeMember> members = const [];
  List<HomeInvitationSummary> invitations = const [];
  bool busy = false;
  bool loaded = false;
  String? error;
  bool _disposed = false;

  Future<void> load() => _run(() async {
    members = await repository.members(home);
    // Invitations are owner-only on the server; asking as another role would
    // return an empty list, so we do not spend the round trip.
    invitations = home.canManageMembers
        ? await repository.invitations(home)
        : const [];
    loaded = true;
  });

  /// Returns the one-time token on success. The caller must show it once and
  /// must not persist or log it.
  Future<HomeInvitation?> invite(String email, HomeRole role) async {
    HomeInvitation? invitation;
    await _run(() async {
      final normalized = email.trim().toLowerCase();
      if (!_emailPattern.hasMatch(normalized) ||
          normalized.length > 254 ||
          role == HomeRole.unknown ||
          role == HomeRole.owner) {
        throw const AppFailure(FailureCode.invalidInput);
      }
      invitation = await repository.invite(home, normalized, role);
      invitations = await repository.invitations(home);
    });
    return invitation;
  }

  Future<bool> revokeMember(String userId) => _run(() async {
    await repository.revokeMember(home, userId);
    members = await repository.members(home);
  });

  Future<bool> revokeInvitation(String invitationId) => _run(() async {
    await repository.revokeInvitation(home, invitationId);
    invitations = await repository.invitations(home);
  });

  Future<String?> beginReauth(String operation, {String? target}) async {
    String? challenge;
    await _run(() async {
      challenge = await repository.beginReauth(home, operation, target);
    });
    return challenge;
  }

  Future<bool> sendReauthCode(String challenge) =>
      _run(() => repository.requestReauthCode(challenge));

  Future<bool> verifyReauthCode(String challenge, String code) =>
      _run(() async {
        final normalized = code.trim();
        if (!_codePattern.hasMatch(normalized)) {
          throw const AppFailure(FailureCode.invalidInput);
        }
        await repository.verifyReauthCode(challenge, normalized);
      });

  Future<bool> deleteHome(String challenge) =>
      _run(() => repository.delete(home, challenge));

  Future<bool> transfer(String userId, String challenge) =>
      _run(() => repository.transfer(home, userId, challenge));

  Future<bool> acceptOwnership() =>
      _run(() => repository.acceptOwnership(home));

  Future<bool> _run(Future<void> Function() action) async {
    if (busy || _disposed) return false;
    busy = true;
    error = null;
    notifyListeners();
    try {
      await action();
      return true;
    } catch (failure) {
      error = failureMessage(failure);
      return false;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
