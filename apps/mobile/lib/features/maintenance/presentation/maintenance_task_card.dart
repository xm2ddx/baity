import 'package:flutter/material.dart';

import '../../../l10n/maintenance_text.dart';
import '../domain/maintenance.dart';
import 'maintenance_labels.dart';

class MaintenanceTaskCard extends StatelessWidget {
  const MaintenanceTaskCard({
    required this.task,
    required this.canWork,
    required this.onComplete,
    required this.onSkip,
    super.key,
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
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              task.title,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const SizedBox(height: 8),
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
                  FilledButton.tonal(
                    key: Key('task-complete-${task.id}'),
                    onPressed: onComplete,
                    child: const Text(MaintenanceText.complete),
                  ),
                  FilledButton.tonal(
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
