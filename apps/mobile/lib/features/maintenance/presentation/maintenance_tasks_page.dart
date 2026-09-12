import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/maintenance_text.dart';
import '../domain/maintenance.dart';
import 'maintenance_controller.dart';
import 'maintenance_labels.dart';

/// Open work for one home: what is late, what is coming, and the two honest
/// answers a user can give — it was done, or it was skipped and here is why.
class MaintenanceTasksPage extends StatefulWidget {
  const MaintenanceTasksPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<MaintenanceTasksPage> createState() => _MaintenanceTasksPageState();
}

class _MaintenanceTasksPageState extends State<MaintenanceTasksPage> {
  late final MaintenanceController _controller = MaintenanceController(
    repository: widget.scope.maintenance,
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

  Future<void> _complete(MaintenanceTask task) async {
    final draft = await showDialog<_CompletionDraft>(
      context: context,
      builder: (context) => const _CompleteDialog(),
    );
    if (draft == null) return;
    await _controller.complete(
      task,
      performedOn: draft.performedOn,
      notes: draft.notes,
      performedBy: draft.performedBy,
    );
  }

  Future<void> _skip(MaintenanceTask task) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => const _SkipDialog(),
    );
    if (reason == null) return;
    await _controller.skip(task, reason: reason);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(MaintenanceText.title),
      actions: [
        IconButton(
          onPressed: _controller.load,
          icon: const Icon(Icons.refresh),
          tooltip: AppText.refresh,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (_controller.loaded && _controller.tasks.isEmpty)
              const AppEmptyState(
                icon: Icons.task_alt,
                title: MaintenanceText.emptyTitle,
                body: MaintenanceText.emptyBody,
              ),
            if (_controller.overdue.isNotEmpty) ...[
              _SectionTitle(
                '${MaintenanceText.overdue} (${_controller.overdue.length})',
              ),
              for (final task in _controller.overdue)
                _TaskCard(
                  task: task,
                  canWork: _controller.canWork,
                  onComplete: () => _complete(task),
                  onSkip: () => _skip(task),
                ),
              const SizedBox(height: 16),
            ],
            if (_controller.upcoming.isNotEmpty) ...[
              const _SectionTitle(MaintenanceText.tasks),
              for (final task in _controller.upcoming)
                _TaskCard(
                  task: task,
                  canWork: _controller.canWork,
                  onComplete: () => _complete(task),
                  onSkip: () => _skip(task),
                ),
            ],
          ],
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

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.canWork,
    required this.onComplete,
    required this.onSkip,
  });

  final MaintenanceTask task;
  final bool canWork;
  final VoidCallback onComplete;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            // Status is written, never carried by colour alone (§53).
            Text(
              [
                '${MaintenanceText.dueOn}: ${maintenanceDate(task.dueOn)}',
                if (task.overdue) MaintenanceText.overdue,
                if (task.safetyRequired) MaintenanceText.safety,
              ].join(' · '),
            ),
            if (canWork)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: Key('task-complete-${task.id}'),
                    onPressed: onComplete,
                    child: const Text(MaintenanceText.complete),
                  ),
                  TextButton(
                    key: Key('task-skip-${task.id}'),
                    onPressed: onSkip,
                    child: const Text(MaintenanceText.skip),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class _CompletionDraft {
  const _CompletionDraft(this.performedOn, this.notes, this.performedBy);

  final DateTime performedOn;
  final String notes;
  final String performedBy;
}

class _CompleteDialog extends StatefulWidget {
  const _CompleteDialog();

  @override
  State<_CompleteDialog> createState() => _CompleteDialogState();
}

class _CompleteDialogState extends State<_CompleteDialog> {
  final _notes = TextEditingController();
  final _performedBy = TextEditingController();
  DateTime _performedOn = DateTime.now();

  @override
  void dispose() {
    _notes.dispose();
    _performedBy.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _performedOn,
      firstDate: DateTime(now.year - 5),
      // Work cannot have been done in the future, so the picker cannot offer it.
      lastDate: now,
    );
    if (picked != null) setState(() => _performedOn = picked);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(MaintenanceText.complete),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${MaintenanceText.completedOn}: ${maintenanceDate(_performedOn)}',
                ),
              ),
              TextButton(
                onPressed: _pickDate,
                child: const Text(AppText.pickDate),
              ),
            ],
          ),
          TextField(
            key: const Key('completion-performed-by'),
            controller: _performedBy,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: MaintenanceText.performedBy,
              hintText: MaintenanceText.performedByHint,
            ),
          ),
          TextField(
            key: const Key('completion-notes'),
            controller: _notes,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: MaintenanceText.notes),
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
        key: const Key('completion-submit'),
        onPressed: () => Navigator.of(
          context,
        ).pop(_CompletionDraft(_performedOn, _notes.text, _performedBy.text)),
        child: const Text(AppText.save),
      ),
    ],
  );
}

/// A skip is recorded as a skip. The dialog says so, and refuses to send an
/// empty reason rather than storing a blank excuse.
class _SkipDialog extends StatefulWidget {
  const _SkipDialog();

  @override
  State<_SkipDialog> createState() => _SkipDialogState();
}

class _SkipDialogState extends State<_SkipDialog> {
  final _reason = TextEditingController();
  bool _touched = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(MaintenanceText.skip),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(MaintenanceText.skipIsNotDone),
        const SizedBox(height: 12),
        TextField(
          key: const Key('skip-reason'),
          controller: _reason,
          autofocus: true,
          maxLength: 200,
          onChanged: (_) => setState(() => _touched = true),
          decoration: InputDecoration(
            labelText: MaintenanceText.skipReason,
            hintText: MaintenanceText.skipReasonHint,
            errorText: _touched && _reason.text.trim().isEmpty
                ? MaintenanceText.skipRequiresReason
                : null,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('skip-submit'),
        onPressed: _reason.text.trim().isEmpty
            ? null
            : () => Navigator.of(context).pop(_reason.text),
        child: const Text(MaintenanceText.skip),
      ),
    ],
  );
}
