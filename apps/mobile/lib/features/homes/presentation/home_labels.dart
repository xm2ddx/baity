import '../../../l10n/app_text.dart';
import '../domain/home.dart';

/// Presentation-only mapping from server codes to Arabic labels. Status is always
/// carried by text, never by color alone.
String roleLabel(HomeRole role) => switch (role) {
  HomeRole.owner => AppText.roleOwner,
  HomeRole.admin => AppText.roleAdmin,
  HomeRole.member => AppText.roleMember,
  HomeRole.viewer => AppText.roleViewer,
  HomeRole.unknown => AppText.roleUnknown,
};

String invitationStateLabel(InvitationState state) => switch (state) {
  InvitationState.pending => AppText.invitePending,
  InvitationState.accepted => AppText.inviteAccepted,
  InvitationState.expired => AppText.inviteExpired,
  InvitationState.revoked => AppText.inviteRevoked,
  InvitationState.unknown => AppText.roleUnknown,
};

String tenureLabel(String? tenure) => switch (tenure) {
  'owner' => AppText.tenureOwner,
  'tenant' => AppText.tenureTenant,
  'other' => AppText.tenureOther,
  _ => '',
};
