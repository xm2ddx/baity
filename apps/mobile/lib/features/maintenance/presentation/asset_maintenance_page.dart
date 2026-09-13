import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/maintenance_text.dart';
import '../../documents/domain/document.dart';
import '../domain/maintenance.dart';
import 'asset_maintenance_controller.dart';
import 'maintenance_labels.dart';

/// Schedules and history for one appliance. The origin of every plan is on the
/// card, because "the company says every 3 months" and "I decided every 3
/// months" are different claims (§7).
class AssetMaintenancePage extends StatefulWidget {
  const AssetMaintenancePage({
    required this.scope,
    required this.assetId,
    required this.assetName,
    super.key,
  });

  final HomeScope scope;
  final String assetId;
  final String assetName;

  @override
  State<AssetMaintenancePage> createState() => _AssetMaintenancePageState();
}

class _AssetMaintenancePageState extends State<AssetMaintenancePage> {
  late final AssetMaintenanceController _controller =
      AssetMaintenanceController(
        repository: widget.scope.maintenance,
        evidence: widget.scope.evidence,
        documents: widget.scope.documents,
        home: widget.scope.home,
        assetId: widget.assetId,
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

  Future<void> _addPlan() async {
    final draft = await showDialog<_PlanDraft>(
      context: context,
      builder: (context) =>
          _PlanDialog(evidence: _controller.evidenceCandidates),
    );
    if (draft == null) return;
    await _controller.savePlan(
      title: draft.title,
      origin: draft.origin,
      recurrence: draft.recurrence,
      anchorDate: draft.anchorDate,
      safetyRequired: draft.safetyRequired,
      intervalCount: draft.intervalCount,
      evidenceDocumentId: draft.evidenceDocumentId,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(MaintenanceText.assetMaintenance)),
    floatingActionButton: _controller.canManagePlans
        ? FloatingActionButton.extended(
            key: const Key('plan-add'),
            onPressed: _addPlan,
            icon: const Icon(Icons.add),
            label: const Text(MaintenanceText.addPlan),
          )
        : null,
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1008),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                SectionIntro(
                  title: widget.assetName,
                  description: MaintenanceText.assetIntro,
                  icon: Icons.event_repeat_outlined,
                ),
                if (_controller.error != null) ...[
                  AppMessage(
                    text: _controller.error!,
                    onRetry: _controller.load,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_controller.generatedCount != null) ...[
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.event_available),
                      title: Text(
                        _controller.generatedCount == 0
                            ? MaintenanceText.generatedNone
                            : MaintenanceText.generatedCount(
                                _controller.generatedCount!,
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                const _SectionTitle(MaintenanceText.plans),
                if (_controller.loaded && _controller.plans.isEmpty)
                  const Card(
                    child: ListTile(title: Text(MaintenanceText.plansEmpty)),
                  )
                else
                  for (final plan in _controller.plans)
                    _PlanCard(
                      plan: plan,
                      canManage: _controller.canManagePlans,
                      onGenerate: () => _controller.generate(plan),
                      onDeactivate: () => _controller.deactivate(plan),
                    ),
                const SizedBox(height: 24),
                const _SectionTitle(MaintenanceText.history),
                if (_controller.loaded && _controller.history.isEmpty)
                  const Card(
                    child: ListTile(title: Text(MaintenanceText.historyEmpty)),
                  )
                else
                  for (final event in _controller.history)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: ListTile(
                          title: Text(
                            '${eventKindLabel(event.kind)} · ${maintenanceDate(event.performedOn)}',
                          ),
                          subtitle: Text(
                            [
                              if ((event.performedByLabel ?? '').isNotEmpty)
                                event.performedByLabel!,
                              if ((event.skippedReason ?? '').isNotEmpty)
                                event.skippedReason!,
                              if ((event.notes ?? '').isNotEmpty) event.notes!,
                            ].join(' · '),
                          ),
                        ),
                      ),
                    ),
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

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.canManage,
    required this.onGenerate,
    required this.onDeactivate,
  });

  final MaintenancePlan plan;
  final bool canManage;
  final VoidCallback onGenerate;
  final VoidCallback onDeactivate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(plan.title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              [
                originLabel(plan.origin),
                if (plan.hasEvidence) MaintenanceText.withEvidence,
                recurrenceLabel(plan),
                if (plan.safetyRequired) MaintenanceText.safety,
                if (!plan.active) MaintenanceText.inactive,
              ].join(' · '),
            ),
            if (plan.origin == RecommendationOrigin.system)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(MaintenanceText.originSystemNote),
              ),
            if (canManage && plan.active)
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    key: Key('plan-generate-${plan.id}'),
                    onPressed: onGenerate,
                    child: const Text(MaintenanceText.generate),
                  ),
                  TextButton(
                    key: Key('plan-deactivate-${plan.id}'),
                    onPressed: onDeactivate,
                    child: const Text(MaintenanceText.deactivate),
                  ),
                ],
              ),
          ],
        ),
      ),
    ),
  );
}

class _PlanDraft {
  const _PlanDraft({
    required this.title,
    required this.origin,
    required this.recurrence,
    required this.anchorDate,
    required this.safetyRequired,
    this.intervalCount,
    this.evidenceDocumentId,
  });

  final String title;
  final RecommendationOrigin origin;
  final RecurrenceKind recurrence;
  final DateTime anchorDate;
  final bool safetyRequired;
  final int? intervalCount;
  final String? evidenceDocumentId;
}

class _PlanDialog extends StatefulWidget {
  const _PlanDialog({required this.evidence});

  final List<Document> evidence;

  @override
  State<_PlanDialog> createState() => _PlanDialogState();
}

class _PlanDialogState extends State<_PlanDialog> {
  final _title = TextEditingController();
  final _interval = TextEditingController(text: '3');
  RecommendationOrigin _origin = RecommendationOrigin.user;
  RecurrenceKind _recurrence = RecurrenceKind.month;
  DateTime _anchor = DateTime.now();
  bool _safety = false;
  String? _evidenceDocument;

  @override
  void initState() {
    super.initState();
    _evidenceDocument = widget.evidence.isEmpty
        ? null
        : widget.evidence.first.id;
  }

  @override
  void dispose() {
    _title.dispose();
    _interval.dispose();
    super.dispose();
  }

  bool get _evidenceMissing =>
      _origin.requiresEvidence &&
      (_evidenceDocument == null || widget.evidence.isEmpty);

  int? get _intervalValue =>
      _recurrence.repeats ? int.tryParse(_interval.text.trim()) : null;

  bool get _valid =>
      _title.text.trim().isNotEmpty &&
      !_evidenceMissing &&
      (!_recurrence.repeats ||
          (_intervalValue != null && _intervalValue! >= 1));

  Future<void> _pickAnchor() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchor,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _anchor = picked);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(MaintenanceText.addPlan),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('plan-title'),
            controller: _title,
            autofocus: true,
            maxLength: 120,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: MaintenanceText.planTitle,
              hintText: MaintenanceText.planTitleHint,
            ),
          ),
          const SizedBox(height: 8),
          const Text(MaintenanceText.origin),
          const SizedBox(height: 8),
          SegmentedButton<RecommendationOrigin>(
            key: const Key('plan-origin'),
            segments: const [
              ButtonSegment(
                value: RecommendationOrigin.user,
                label: Text(MaintenanceText.originUser),
              ),
              ButtonSegment(
                value: RecommendationOrigin.manufacturer,
                label: Text(MaintenanceText.originManufacturer),
              ),
              ButtonSegment(
                value: RecommendationOrigin.system,
                label: Text(MaintenanceText.originSystem),
              ),
            ],
            selected: {_origin},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _origin = selection.first),
          ),
          if (_origin == RecommendationOrigin.manufacturer) ...[
            const SizedBox(height: 8),
            const Text(MaintenanceText.originManufacturerNote),
            if (widget.evidence.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(MaintenanceText.evidenceMissing),
              )
            else
              DropdownButtonFormField<String>(
                key: const Key('plan-evidence'),
                initialValue: _evidenceDocument,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: MaintenanceText.withEvidence,
                ),
                items: [
                  for (final document in widget.evidence)
                    DropdownMenuItem(
                      value: document.id,
                      child: Text(document.title),
                    ),
                ],
                onChanged: (value) => setState(() => _evidenceDocument = value),
              ),
          ],
          if (_origin == RecommendationOrigin.system)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(MaintenanceText.originSystemNote),
            ),
          const SizedBox(height: 12),
          const Text(MaintenanceText.recurrence),
          const SizedBox(height: 8),
          SegmentedButton<RecurrenceKind>(
            key: const Key('plan-recurrence'),
            segments: const [
              ButtonSegment(
                value: RecurrenceKind.once,
                label: Text(MaintenanceText.recurrenceOnce),
              ),
              ButtonSegment(value: RecurrenceKind.day, label: Text('أيام')),
              ButtonSegment(value: RecurrenceKind.month, label: Text('أشهر')),
            ],
            selected: {_recurrence},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _recurrence = selection.first),
          ),
          if (_recurrence.repeats)
            TextField(
              key: const Key('plan-interval'),
              controller: _interval,
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: MaintenanceText.intervalCount,
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${MaintenanceText.anchorDate}: ${maintenanceDate(_anchor)}',
                ),
              ),
              TextButton(
                onPressed: _pickAnchor,
                child: const Text(AppText.pickDate),
              ),
            ],
          ),
          if (_recurrence == RecurrenceKind.month)
            const Text(MaintenanceText.monthEndNote),
          SwitchListTile(
            key: const Key('plan-safety'),
            value: _safety,
            title: const Text(MaintenanceText.safety),
            contentPadding: EdgeInsets.zero,
            onChanged: (value) => setState(() => _safety = value),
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
        key: const Key('plan-submit'),
        onPressed: _valid
            ? () => Navigator.of(context).pop(
                _PlanDraft(
                  title: _title.text,
                  origin: _origin,
                  recurrence: _recurrence,
                  anchorDate: _anchor,
                  safetyRequired: _safety,
                  intervalCount: _intervalValue,
                  evidenceDocumentId: _origin.requiresEvidence
                      ? _evidenceDocument
                      : null,
                ),
              )
            : null,
        child: const Text(AppText.save),
      ),
    ],
  );
}
