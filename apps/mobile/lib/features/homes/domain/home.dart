/// Roles are decided by the server. `unknown` exists so an older client meets a
/// role added later without crashing and without assuming any permission (§52).
enum HomeRole {
  owner,
  admin,
  member,
  viewer,
  unknown;

  static HomeRole fromCode(Object? code) => switch (code) {
    'OWNER' => HomeRole.owner,
    'ADMIN' => HomeRole.admin,
    'MEMBER' => HomeRole.member,
    'VIEWER' => HomeRole.viewer,
    _ => HomeRole.unknown,
  };

  /// Wire value for commands. Unknown is never sent back to the server.
  String? get code => switch (this) {
    HomeRole.owner => 'OWNER',
    HomeRole.admin => 'ADMIN',
    HomeRole.member => 'MEMBER',
    HomeRole.viewer => 'VIEWER',
    HomeRole.unknown => null,
  };
}

class Home {
  const Home({
    required this.id,
    required this.name,
    required this.role,
    required this.revision,
    this.tenure,
  });

  final String id;
  final String name;
  final HomeRole role;
  final int revision;

  /// Null for roles the server does not project it to.
  final String? tenure;

  bool get canRename => role == HomeRole.owner || role == HomeRole.admin;
  bool get isOwner => role == HomeRole.owner;

  /// Only the owner may invite, revoke, delete or transfer. The server enforces
  /// this; the flag only decides whether the control is offered at all.
  bool get canManageMembers => isOwner;
}

class HomeMember {
  const HomeMember({
    required this.userId,
    required this.role,
    this.displayName,
    this.joinedAt,
  });

  final String userId;
  final HomeRole role;
  final String? displayName;
  final DateTime? joinedAt;
}

enum InvitationState {
  pending,
  accepted,
  expired,
  revoked,
  unknown;

  static InvitationState fromCode(Object? code) => switch (code) {
    'pending' => InvitationState.pending,
    'accepted' => InvitationState.accepted,
    'expired' => InvitationState.expired,
    'revoked' => InvitationState.revoked,
    _ => InvitationState.unknown,
  };
}

/// Returned once, when the invitation is created. The server stores only a digest,
/// so the token is shown to the owner a single time and never persisted locally.
class HomeInvitation {
  const HomeInvitation({required this.id, required this.token});

  final String id;
  final String token;
}

class HomeInvitationSummary {
  const HomeInvitationSummary({
    required this.id,
    required this.invitedEmail,
    required this.role,
    required this.state,
    this.expiresAt,
  });

  final String id;
  final String invitedEmail;
  final HomeRole role;
  final InvitationState state;
  final DateTime? expiresAt;

  bool get isRevocable => state == InvitationState.pending;
}
