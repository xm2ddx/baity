import 'package:flutter/material.dart';

import '../../alerts/presentation/attention_page.dart';
import '../../../l10n/attention_text.dart';
import '../../emergency/presentation/emergency_page.dart';
import '../../../l10n/emergency_text.dart';
import '../../inspections/presentation/inspections_page.dart';
import '../../../l10n/inspection_text.dart';

import '../../documents/presentation/documents_page.dart';
import '../../expenses/presentation/expenses_page.dart';
import '../../health/presentation/health_page.dart';
import '../../../app/device_copies.dart';
import '../../../l10n/expense_text.dart';
import '../../maintenance/presentation/maintenance_tasks_page.dart';
import '../../../l10n/health_text.dart';
import '../../../l10n/maintenance_text.dart';
import '../../../l10n/document_text.dart';

import 'package:flutter/services.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../assets/presentation/inventory_page.dart';
import '../domain/home.dart';
import '../domain/home_repository.dart';
import 'home_detail_controller.dart';
import 'home_labels.dart';
import 'home_dashboard_layout.dart';

/// Household view for one home: the way into its inventory, who has access,
/// which invitations are open, and the two operations that need a fresh identity
/// proof.
class HomeDetailPage extends StatefulWidget {
  const HomeDetailPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<HomeDetailPage> createState() => _HomeDetailPageState();
}

class _HomeDetailPageState extends State<HomeDetailPage> {
  late final HomeDetailController _controller = HomeDetailController(
    repository: widget.scope.homes,
    home: widget.scope.home,
  );

  @override
  void initState() {
    super.initState();
    _controller.load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(AppText.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(AppText.confirm),
            ),
          ],
        ),
      ) ??
      false;

  /// Opens a challenge, proves identity with a fresh code, then runs [command].
  /// The command is never offered a challenge the server has not attested.
  Future<bool> _withReauth(
    String operation,
    String? target,
    Future<bool> Function(String) command,
  ) async {
    final challenge = await _controller.beginReauth(operation, target: target);
    if (challenge == null || !mounted) return false;
    final verified =
        await showDialog<bool>(
          context: context,
          builder: (context) =>
              _ReauthDialog(controller: _controller, challenge: challenge),
        ) ??
        false;
    if (!verified) return false;
    return command(challenge);
  }

  Future<void> _delete() async {
    if (!await _confirm(AppText.deleteHome, AppText.deleteHomeWarning)) return;
    final deleted = await _withReauth(
      HomeReauthOperation.delete,
      null,
      _controller.deleteHome,
    );
    if (!deleted) return;
    await forgetHomeOnDevice(widget.scope.ports, widget.scope.home.id);
    // true: the home is gone for this user, so whoever opened this screen
    // closes too instead of showing a home the server no longer grants.
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _transfer() async {
    final candidates = _controller.members
        .where((member) => member.role != HomeRole.owner)
        .toList(growable: false);
    final target = await showDialog<HomeMember>(
      context: context,
      builder: (context) => _MemberPickerDialog(members: candidates),
    );
    if (target == null || !mounted) return;
    if (!await _confirm(
      AppText.transferOwnership,
      AppText.transferOwnershipWarning,
    )) {
      return;
    }
    final transferred = await _withReauth(
      HomeReauthOperation.transfer,
      target.userId,
      (challenge) => _controller.transfer(target.userId, challenge),
    );
    if (transferred && mounted) Navigator.of(context).pop(true);
  }

  Future<void> _invite() async {
    final draft = await showDialog<_InviteDraft>(
      context: context,
      builder: (context) => const _InviteDialog(),
    );
    if (draft == null) return;
    final invitation = await _controller.invite(draft.email, draft.role);
    if (invitation == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _InvitationTokenDialog(token: invitation.token),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.scope.home.name)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1008),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_controller.error != null) ...[
                  AppMessage(
                    text: _controller.error!,
                    onRetry: _controller.load,
                  ),
                  const SizedBox(height: 16),
                ],
                HomeDashboardHeader(home: widget.scope.home),
                const SizedBox(height: 20),
                // First on purpose: in a power cut or a leak this is what someone
                // opens the app for, so it must not sit below the fold.
                HomeDashboardActions(
                  children: [
                    Card(
                      child: ListTile(
                        key: const Key('home-emergency'),
                        leading: const Icon(Icons.health_and_safety_outlined),
                        title: const Text(EmergencyText.title),
                        subtitle: const Text(EmergencyText.tileSubtitle),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: widget.scope.home.role == HomeRole.viewer
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      EmergencyPage(scope: widget.scope),
                                ),
                              ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-attention'),
                        leading: const Icon(Icons.notifications_outlined),
                        title: const Text(AttentionText.title),
                        subtitle: const Text(AttentionText.description),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: widget.scope.home.role == HomeRole.viewer
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AttentionPage(scope: widget.scope),
                                ),
                              ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-health'),
                        leading: const Icon(Icons.insights_outlined),
                        title: const Text(HealthText.title),
                        subtitle: const Text(HealthText.notSafetyCertificate),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => HealthPage(scope: widget.scope),
                          ),
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-inventory'),
                        leading: const Icon(Icons.inventory_2_outlined),
                        title: const Text(AppText.inventory),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => InventoryPage(scope: widget.scope),
                          ),
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-documents'),
                        leading: const Icon(Icons.folder_outlined),
                        title: const Text(DocumentText.title),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => DocumentsPage(scope: widget.scope),
                          ),
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-maintenance'),
                        leading: const Icon(Icons.build_outlined),
                        title: const Text(MaintenanceText.title),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) =>
                                MaintenanceTasksPage(scope: widget.scope),
                          ),
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-expenses'),
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: const Text(ExpenseText.title),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => ExpensesPage(scope: widget.scope),
                          ),
                        ),
                      ),
                    ),
                    Card(
                      child: ListTile(
                        key: const Key('home-inspections'),
                        leading: const Icon(Icons.fact_check_outlined),
                        title: const Text(InspectionText.title),
                        subtitle: const Text(InspectionText.tileSubtitle),
                        trailing: const Icon(Icons.chevron_left),
                        // A viewer is only ever given a selected report, and sharing
                        // one is not built yet.
                        onTap: widget.scope.home.role == HomeRole.viewer
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) =>
                                      InspectionsPage(scope: widget.scope),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                _SectionTitle(AppText.household),
                if (widget.scope.home.canManageMembers ||
                    widget.scope.home.role == HomeRole.admin)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(AppText.householdScopeNote),
                  ),
                Card(
                  child: Column(
                    children: [
                      for (final member in _controller.members)
                        ListTile(
                          title: Text(member.displayName ?? AppText.noName),
                          subtitle: Text(roleLabel(member.role)),
                          trailing:
                              widget.scope.home.canManageMembers &&
                                  member.role != HomeRole.owner
                              ? IconButton(
                                  tooltip: AppText.revoke,
                                  icon: const Icon(
                                    Icons.person_remove_outlined,
                                  ),
                                  onPressed: () =>
                                      _controller.revokeMember(member.userId),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
                if (widget.scope.home.canManageMembers) ...[
                  const SizedBox(height: 24),
                  _SectionTitle(AppText.invitations),
                  Card(
                    child: Column(
                      children: [
                        if (_controller.invitations.isEmpty)
                          const ListTile(title: Text(AppText.noInvitations)),
                        for (final invitation in _controller.invitations)
                          ListTile(
                            title: Text(
                              invitation.invitedEmail,
                              textDirection: TextDirection.ltr,
                            ),
                            subtitle: Text(
                              '${roleLabel(invitation.role)} · ${invitationStateLabel(invitation.state)}',
                            ),
                            trailing: invitation.isRevocable
                                ? IconButton(
                                    tooltip: AppText.revokeInvitation,
                                    icon: const Icon(Icons.link_off),
                                    onPressed: () => _controller
                                        .revokeInvitation(invitation.id),
                                  )
                                : null,
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: TextButton.icon(
                              key: const Key('member-invite'),
                              onPressed: _invite,
                              icon: const Icon(Icons.person_add_alt),
                              label: const Text(AppText.invite),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionTitle(AppText.dangerZone),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          key: const Key('home-transfer'),
                          leading: const Icon(Icons.swap_horiz),
                          title: const Text(AppText.transferOwnership),
                          subtitle: const Text(
                            AppText.transferOwnershipWarning,
                          ),
                          onTap: _transfer,
                        ),
                        ListTile(
                          key: const Key('home-delete'),
                          leading: Icon(
                            Icons.delete_outline,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          title: const Text(AppText.deleteHome),
                          subtitle: const Text(AppText.deleteHomeWarning),
                          onTap: _delete,
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 24),
                  Card(
                    child: ListTile(
                      key: const Key('home-accept-ownership'),
                      leading: const Icon(Icons.verified_user_outlined),
                      title: const Text(AppText.acceptOwnership),
                      onTap: _controller.acceptOwnership,
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _InviteDraft {
  const _InviteDraft(this.email, this.role);

  final String email;
  final HomeRole role;
}

class _InviteDialog extends StatefulWidget {
  const _InviteDialog();

  @override
  State<_InviteDialog> createState() => _InviteDialogState();
}

class _InviteDialogState extends State<_InviteDialog> {
  final _email = TextEditingController();
  HomeRole _role = HomeRole.member;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.invite),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('invite-email-field'),
            controller: _email,
            autofocus: true,
            keyboardType: TextInputType.emailAddress,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            enableSuggestions: false,
            decoration: const InputDecoration(labelText: AppText.inviteEmail),
          ),
          const SizedBox(height: 16),
          const Text(AppText.inviteRole),
          const SizedBox(height: 8),
          SegmentedButton<HomeRole>(
            segments: const [
              ButtonSegment(
                value: HomeRole.admin,
                label: Text(AppText.roleAdmin),
              ),
              ButtonSegment(
                value: HomeRole.member,
                label: Text(AppText.roleMember),
              ),
              ButtonSegment(
                value: HomeRole.viewer,
                label: Text(AppText.roleViewer),
              ),
            ],
            selected: {_role},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _role = selection.first),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('invite-submit'),
        onPressed: () =>
            Navigator.of(context).pop(_InviteDraft(_email.text, _role)),
        child: const Text(AppText.invite),
      ),
    ],
  );
}

/// The token is shown once. It is not written to storage, logs or analytics.
class _InvitationTokenDialog extends StatelessWidget {
  const _InvitationTokenDialog({required this.token});

  final String token;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.inviteCreatedTitle),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(AppText.inviteCreatedBody),
        const SizedBox(height: 16),
        SelectableText(
          token,
          textDirection: TextDirection.ltr,
          style: const TextStyle(fontFamily: 'monospace'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () async {
          await Clipboard.setData(ClipboardData(text: token));
          if (context.mounted) Navigator.of(context).pop();
        },
        child: const Text(AppText.copy),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.confirm),
      ),
    ],
  );
}

class _MemberPickerDialog extends StatelessWidget {
  const _MemberPickerDialog({required this.members});

  final List<HomeMember> members;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.transferOwnership),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (members.isEmpty) const Text(AppText.noInvitations),
        for (final member in members)
          ListTile(
            title: Text(member.displayName ?? AppText.noName),
            subtitle: Text(roleLabel(member.role)),
            onTap: () => Navigator.of(context).pop(member),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
    ],
  );
}

/// Two steps: ask the server to send a fresh code, then relay what the user
/// typed. The dialog never decides the outcome; the server attests it.
class _ReauthDialog extends StatefulWidget {
  const _ReauthDialog({required this.controller, required this.challenge});

  final HomeDetailController controller;
  final String challenge;

  @override
  State<_ReauthDialog> createState() => _ReauthDialogState();
}

class _ReauthDialogState extends State<_ReauthDialog> {
  final _code = TextEditingController();
  bool _sent = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (await widget.controller.sendReauthCode(widget.challenge)) {
      setState(() => _sent = true);
    }
  }

  Future<void> _verify() async {
    final verified = await widget.controller.verifyReauthCode(
      widget.challenge,
      _code.text,
    );
    if (verified && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.reauthTitle),
    content: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(AppText.reauthBody),
          if (_sent) ...[
            const SizedBox(height: 16),
            TextField(
              key: const Key('reauth-code-field'),
              controller: _code,
              autofocus: true,
              keyboardType: TextInputType.number,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: AppText.verificationCode,
              ),
            ),
          ],
          if (widget.controller.error != null) ...[
            const SizedBox(height: 16),
            Semantics(liveRegion: true, child: Text(widget.controller.error!)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(false),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('reauth-submit'),
        onPressed: _sent ? _verify : _send,
        child: Text(_sent ? AppText.reauthConfirm : AppText.reauthSend),
      ),
    ],
  );
}
