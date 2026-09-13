import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/health_text.dart';
import '../domain/health_score.dart';
import 'health_controller.dart';
import 'health_labels.dart';

/// The score and, more importantly, why it is what it is.
///
/// Every component shows its weight, its value and what was missing, so the
/// number is auditable by the person it describes rather than a verdict handed
/// down (§8). A component with no data shows as unmeasured, never as a pass.
class HealthPage extends StatefulWidget {
  const HealthPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> {
  late final HealthController _controller = HealthController(
    repository: widget.scope.health,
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

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(HealthText.title),
      actions: [
        IconButton(
          key: const Key('health-recompute'),
          onPressed: _controller.refresh,
          icon: const Icon(Icons.refresh),
          tooltip: HealthText.recompute,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        final report = _controller.report;
        return ListView(
          padding: pagePadding(context),
          children: [
            const SectionIntro(
              title: HealthText.title,
              description: HealthText.overviewIntro,
              icon: Icons.insights_outlined,
            ),
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (report == null)
              AppEmptyState(
                icon: Icons.insights_outlined,
                title: HealthText.notComputed,
                body: HealthText.notComputedBody,
                action: FilledButton(
                  key: const Key('health-compute'),
                  onPressed: _controller.refresh,
                  child: const Text(HealthText.recompute),
                ),
              )
            else ...[
              _ScoreCard(report: report),
              const SizedBox(height: 16),
              const Card(
                child: ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text(HealthText.notSafetyCertificate),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                HealthText.details,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final component in report.components)
                _ComponentCard(component: component),
              const SizedBox(height: 8),
              Text('${HealthText.formulaVersion}: ${report.version}'),
            ],
          ],
        );
      },
    ),
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.report});

  final HealthReport report;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The number and its meaning are both text: status is never carried by
          // colour alone, and a missing score is written out (§53).
          if (report.status.hasScore && report.score != null)
            Text(
              '${report.score} ${HealthText.outOf}',
              style: Theme.of(context).textTheme.displaySmall,
            )
          else ...[
            Text(
              HealthText.insufficient,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(HealthText.insufficientBody),
          ],
          const SizedBox(height: 8),
          Text(
            [
              if (report.status == HealthStatus.partial) HealthText.partial,
              HealthText.coverage(report.coveragePercent),
              HealthText.computedOn(healthDate(report.asOf)),
            ].join(' · '),
          ),
          if (report.stale)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(HealthText.stale),
            ),
        ],
      ),
    ),
  );
}

class _ComponentCard extends StatelessWidget {
  const _ComponentCard({required this.component});

  final HealthComponent component;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              healthComponentLabel(component.code),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              [
                if (component.measured)
                  '${component.score!.round()} ${HealthText.outOf}'
                else
                  HealthText.notMeasured,
                '${HealthText.weightLabel} ${component.weight}',
                if (component.missingCount > 0)
                  HealthText.missingCount(component.missingCount),
              ].join(' · '),
            ),
            if (!component.measured)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(HealthText.notMeasuredNote),
              ),
            for (final reason in component.reasons)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(healthReasonLabel(reason)),
              ),
          ],
        ),
      ),
    ),
  );
}
