import 'package:flutter/material.dart';

import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/account_text.dart';
import '../../../l10n/app_text.dart';
import '../domain/account.dart';
import 'account_controllers.dart';

String _date(BuildContext context, DateTime value) =>
    MaterialLocalizations.of(context).formatFullDate(value.toLocal());

/// Asking to delete the account. States every consequence before the button,
/// refuses while a shared home still needs a new owner, and schedules only
/// after a fresh email code.
class AccountDeletionPage extends StatefulWidget {
  const AccountDeletionPage({
    required this.repository,
    required this.onScheduled,
    super.key,
  });

  final AccountRepository repository;

  /// Runs once the deletion is scheduled; the app signs out.
  final Future<void> Function() onScheduled;

  @override
  State<AccountDeletionPage> createState() => _AccountDeletionPageState();
}

class _AccountDeletionPageState extends State<AccountDeletionPage> {
  late final _controller = AccountDeletionController(widget.repository);
  final _code = TextEditingController();
  bool _understood = false;

  @override
  void initState() {
    super.initState();
    _controller.loadPlan();
  }

  @override
  void dispose() {
    _controller.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final onScheduled = widget.onScheduled;
    if (!await _controller.confirm(_code.text) || !mounted) return;
    final due = _controller.scheduledFor!;
    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      SnackBar(content: Text(AccountText.scheduled(_date(context, due)))),
    );
    // Leave this screen before signing out, or it would stay above the
    // sign-in screen.
    Navigator.of(context).popUntil((route) => route.isFirst);
    await onScheduled();
  }

  Widget _homes(
    String key,
    String title,
    String body,
    List<PlannedHome> homes,
  ) => Card(
    key: Key(key),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(body),
          const SizedBox(height: 8),
          for (final home in homes) Text('• ${home.name}'),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AccountText.deleteAccount)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final plan = _controller.plan;
        if (_controller.busy && plan == null) return const AppBusy();
        return ListView(
          padding: pagePadding(context),
          children: [
            const SectionIntro(
              title: AccountText.deleteAccount,
              description: AccountText.intro,
              icon: Icons.person_remove_outlined,
            ),
            Text(
              AccountText.whatHappens,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            const Text('• ${AccountText.lockNow}'),
            const Text('• ${AccountText.finalAfter}'),
            const Text('• ${AccountText.backupsNote}'),
            const SizedBox(height: 16),
            if (plan == null && _controller.error != null)
              AppMessage(
                text: _controller.error!,
                onRetry: _controller.loadPlan,
              ),
            if (plan != null) ...[
              if (plan.blocked)
                _homes(
                  'account-blocked-homes',
                  AccountText.blockedTitle,
                  AccountText.blockedBody,
                  plan.blockedHomes,
                ),
              if (plan.deletedHomes.isNotEmpty)
                _homes(
                  'account-deleted-homes',
                  AccountText.deletedTitle,
                  AccountText.deletedBody,
                  plan.deletedHomes,
                ),
              if (plan.blockedHomes.isEmpty && plan.deletedHomes.isEmpty)
                const Text(AccountText.noOwnedHomes),
              if (!plan.blocked) ...[
                CheckboxListTile(
                  key: const Key('account-understand'),
                  value: _understood,
                  onChanged: _controller.busy
                      ? null
                      : (value) => setState(() => _understood = value ?? false),
                  title: const Text(AccountText.understand),
                ),
                FilledButton(
                  key: const Key('account-send-code'),
                  onPressed: _controller.busy || !_understood
                      ? null
                      : _controller.sendCode,
                  child: const Text(AccountText.continueWithCode),
                ),
                if (_controller.codeSent) ...[
                  const SizedBox(height: 16),
                  const Text(AppText.reauthBody),
                  TextField(
                    key: const Key('account-code-field'),
                    controller: _code,
                    keyboardType: TextInputType.number,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      labelText: AppText.verificationCode,
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    key: const Key('account-confirm-deletion'),
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.error,
                      foregroundColor: Theme.of(context).colorScheme.onError,
                    ),
                    onPressed: _controller.busy ? null : _confirm,
                    child: const Text(AccountText.deleteAccount),
                  ),
                ],
              ],
            ],
            if (_controller.busy) const LinearProgressIndicator(),
            if (plan != null && _controller.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _controller.error!,
                  key: const Key('account-error'),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Shown instead of the app when the signed-in account is scheduled for
/// deletion: the date, a way back, and a way out.
class AccountPendingPage extends StatelessWidget {
  const AccountPendingPage({
    required this.controller,
    required this.onSignOut,
    super.key,
  });

  final AccountStatusController controller;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AccountText.pendingTitle)),
    body: ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final due = controller.status?.deletionDueAt;
        return ListView(
          padding: pagePadding(context),
          children: [
            SectionIntro(
              title: AccountText.pendingTitle,
              description: due == null
                  ? AccountText.pendingTitle
                  : AccountText.pendingBody(_date(context, due)),
              icon: Icons.schedule_outlined,
            ),
            FilledButton(
              key: const Key('account-cancel-deletion'),
              onPressed: controller.busy ? null : controller.cancel,
              child: const Text(AccountText.cancelDeletion),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              key: const Key('account-pending-sign-out'),
              onPressed: controller.busy ? null : onSignOut,
              child: const Text(AppText.signOut),
            ),
            if (controller.busy) const LinearProgressIndicator(),
            if (controller.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(controller.error!),
              ),
          ],
        );
      },
    ),
  );
}

/// Checks the account once after sign-in. A scheduled account sees only the
/// pending screen; if the check fails the app opens as usual, since the server
/// refuses every command from a scheduled account anyway.
class AccountGate extends StatefulWidget {
  const AccountGate({
    required this.account,
    required this.onSignOut,
    required this.child,
    super.key,
  });

  final AccountRepository? account;
  final Future<void> Function() onSignOut;
  final Widget child;

  @override
  State<AccountGate> createState() => _AccountGateState();
}

class _AccountGateState extends State<AccountGate> {
  late final AccountStatusController? _controller = widget.account == null
      ? null
      : AccountStatusController(widget.account!);

  @override
  void initState() {
    super.initState();
    _controller?.load();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) return widget.child;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => controller.status?.state == AccountState.deleting
          ? AccountPendingPage(
              controller: controller,
              onSignOut: widget.onSignOut,
            )
          : widget.child,
    );
  }
}
