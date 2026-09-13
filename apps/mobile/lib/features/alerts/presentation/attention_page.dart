import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/attention_text.dart';
import '../../maintenance/presentation/maintenance_tasks_page.dart';
import '../../warranties/presentation/warranty_page.dart';
import '../domain/attention.dart';
import 'attention_controller.dart';
import 'notification_settings_page.dart';

class AttentionPage extends StatefulWidget {
  const AttentionPage({required this.scope, super.key});
  final HomeScope scope;
  @override
  State<AttentionPage> createState() => _AttentionPageState();
}

class _AttentionPageState extends State<AttentionPage>
    with WidgetsBindingObserver {
  late final _controller = AttentionController(
    repository: widget.scope.attention,
    home: widget.scope.home,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _controller.load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _open(HomeAttention item) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => item.kind == AttentionKind.maintenance
            ? MaintenanceTasksPage(scope: widget.scope)
            : WarrantyPage(
                scope: widget.scope,
                assetId: item.assetId,
                assetName: item.assetName,
              ),
      ),
    );
    if (mounted) await _controller.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(AttentionText.title),
      actions: [
        IconButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => NotificationSettingsPage(scope: widget.scope),
            ),
          ),
          icon: const Icon(Icons.settings_outlined),
          tooltip: 'إعدادات التذكير',
        ),
        IconButton(
          onPressed: _controller.load,
          icon: const Icon(Icons.refresh),
          tooltip: AttentionText.refresh,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy) return const AppBusy();
        if (_controller.error != null) {
          return AppMessage(
            text: _controller.error!,
            onRetry: _controller.load,
          );
        }
        return RefreshIndicator(
          onRefresh: _controller.load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pagePadding(context),
            children: [
              const SectionIntro(
                title: AttentionText.title,
                description: AttentionText.description,
                icon: Icons.notifications_outlined,
              ),
              const Text(AttentionText.scope),
              if (_controller.items.length >= 500)
                const Text(AttentionText.limited),
              const SizedBox(height: 16),
              if (_controller.items.isEmpty) const Text(AttentionText.empty),
              for (final priority in AttentionPriority.values)
                if (_controller.items.any(
                  (item) => item.priority == priority,
                )) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(switch (priority) {
                      AttentionPriority.urgent => AttentionText.urgent,
                      AttentionPriority.soon => AttentionText.soon,
                      AttentionPriority.later => AttentionText.later,
                    }, style: Theme.of(context).textTheme.titleLarge),
                  ),
                  for (final item in _controller.items.where(
                    (item) => item.priority == priority,
                  ))
                    Card(
                      child: ListTile(
                        key: ValueKey('${item.kind.name}:${item.sourceId}'),
                        title: Text('${item.assetName} · ${item.title}'),
                        subtitle: Text(
                          '${item.kind == AttentionKind.maintenance ? AttentionText.maintenance : AttentionText.warranty}\n${MaterialLocalizations.of(context).formatMediumDate(item.dueOn)}',
                        ),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => _open(item),
                      ),
                    ),
                ],
            ],
          ),
        );
      },
    ),
  );
}
