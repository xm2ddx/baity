import 'package:flutter/material.dart';

import '../../warranties/domain/warranty_repository.dart';

import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../assets/domain/asset_repository.dart';
import '../domain/home.dart';
import '../domain/home_repository.dart';
import 'home_detail_page.dart';
import 'home_labels.dart';
import 'homes_controller.dart';
import 'join_home_page.dart';

/// Home list: the first screen after sign-in. Create, rename and open a home.
class HomesPage extends StatefulWidget {
  const HomesPage({
    required this.repository,
    required this.assetRepository,
    required this.warrantyRepository,
    required this.onSignOut,
    super.key,
  });

  final HomeRepository repository;
  final AssetRepository assetRepository;
  final WarrantyRepository warrantyRepository;
  final Future<void> Function() onSignOut;

  @override
  State<HomesPage> createState() => _HomesPageState();
}

class _HomesPageState extends State<HomesPage> {
  late final HomesController _controller = HomesController(widget.repository);

  @override
  void initState() {
    super.initState();
    _controller.refresh();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final draft = await showDialog<_HomeDraft>(
      context: context,
      builder: (context) => const _CreateHomeDialog(),
    );
    if (draft == null) return;
    await _controller.create(draft.name, draft.tenure);
  }

  Future<void> _rename(Home home) async {
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _RenameHomeDialog(initialName: home.name),
    );
    if (name == null) return;
    await _controller.rename(home, name);
  }

  Future<void> _join() async {
    final joined = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => JoinHomePage(repository: widget.repository),
      ),
    );
    if (joined ?? false) await _controller.refresh();
  }

  /// Always refreshes on return: the detail screen can revoke, delete or transfer,
  /// and a stale list must never keep offering a home the server no longer grants.
  Future<void> _open(Home home) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => HomeDetailPage(
          repository: widget.repository,
          assetRepository: widget.assetRepository,
          warrantyRepository: widget.warrantyRepository,
          home: home,
        ),
      ),
    );
    await _controller.refresh();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(AppText.homesTitle),
      actions: [
        IconButton(
          onPressed: _controller.refresh,
          icon: const Icon(Icons.refresh),
          tooltip: AppText.refresh,
        ),
        PopupMenuButton<_HomesMenuAction>(
          onSelected: (action) => switch (action) {
            _HomesMenuAction.join => _join(),
            _HomesMenuAction.signOut => widget.onSignOut(),
          },
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: _HomesMenuAction.join,
              child: Text(AppText.joinHome),
            ),
            PopupMenuItem(
              value: _HomesMenuAction.signOut,
              child: Text(AppText.signOut),
            ),
          ],
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('homes-add'),
      onPressed: _create,
      icon: const Icon(Icons.add),
      label: const Text(AppText.addHome),
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && _controller.homes.isEmpty) {
          return const AppBusy();
        }
        if (_controller.error != null) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              AppMessage(
                text: _controller.error!,
                onRetry: _controller.refresh,
              ),
            ],
          );
        }
        if (_controller.homes.isEmpty) {
          return const AppEmptyState(
            icon: Icons.home_outlined,
            title: AppText.homesEmptyTitle,
            body: AppText.homesEmptyBody,
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: _controller.homes.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final home = _controller.homes[index];
            return Card(
              child: ListTile(
                title: Text(home.name),
                subtitle: Text(
                  [
                    roleLabel(home.role),
                    tenureLabel(home.tenure),
                  ].where((part) => part.isNotEmpty).join(' · '),
                ),
                trailing: home.canRename
                    ? IconButton(
                        onPressed: () => _rename(home),
                        icon: const Icon(Icons.edit_outlined),
                        tooltip: AppText.rename,
                      )
                    : null,
                onTap: () => _open(home),
              ),
            );
          },
        );
      },
    ),
  );
}

enum _HomesMenuAction { join, signOut }

class _HomeDraft {
  const _HomeDraft(this.name, this.tenure);

  final String name;
  final String tenure;
}

class _CreateHomeDialog extends StatefulWidget {
  const _CreateHomeDialog();

  @override
  State<_CreateHomeDialog> createState() => _CreateHomeDialogState();
}

class _CreateHomeDialogState extends State<_CreateHomeDialog> {
  final _name = TextEditingController();
  String _tenure = 'owner';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.addHome),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('home-name-field'),
            controller: _name,
            autofocus: true,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: AppText.homeName,
              hintText: AppText.homeNameHint,
            ),
          ),
          const SizedBox(height: 12),
          const Text(AppText.tenure),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const Key('home-tenure-field'),
            segments: const [
              ButtonSegment(value: 'owner', label: Text(AppText.tenureOwner)),
              ButtonSegment(value: 'tenant', label: Text(AppText.tenureTenant)),
              ButtonSegment(value: 'other', label: Text(AppText.tenureOther)),
            ],
            selected: {_tenure},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _tenure = selection.first),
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
        key: const Key('home-create-submit'),
        onPressed: () =>
            Navigator.of(context).pop(_HomeDraft(_name.text, _tenure)),
        child: const Text(AppText.save),
      ),
    ],
  );
}

class _RenameHomeDialog extends StatefulWidget {
  const _RenameHomeDialog({required this.initialName});

  final String initialName;

  @override
  State<_RenameHomeDialog> createState() => _RenameHomeDialogState();
}

class _RenameHomeDialogState extends State<_RenameHomeDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.rename),
    content: TextField(
      key: const Key('home-rename-field'),
      controller: _name,
      autofocus: true,
      maxLength: 80,
      decoration: const InputDecoration(labelText: AppText.homeName),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('home-rename-submit'),
        onPressed: () => Navigator.of(context).pop(_name.text),
        child: const Text(AppText.save),
      ),
    ],
  );
}
