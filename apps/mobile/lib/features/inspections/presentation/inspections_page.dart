import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/inspection_text.dart';
import '../domain/inspection.dart';
import 'inspection_controllers.dart';
import 'inspection_labels.dart';
import 'inspection_report_page.dart';

class InspectionsPage extends StatefulWidget {
  const InspectionsPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<InspectionsPage> createState() => _InspectionsPageState();
}

class _InspectionsPageState extends State<InspectionsPage> {
  late final InspectionsController _controller = InspectionsController(
    repository: widget.scope.inspections,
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

  Future<void> _open(String reportId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) =>
            InspectionReportPage(scope: widget.scope, reportId: reportId),
      ),
    );
    if (mounted) await _controller.load();
  }

  Future<void> _start() async {
    final choice = await showDialog<_StartChoice>(
      context: context,
      builder: (_) => _StartDialog(finalized: _controller.finalized),
    );
    if (choice == null || !mounted) return;
    final id = await _controller.start(
      choice.kind,
      comparedReportId: choice.comparedReportId,
    );
    if (id != null && mounted) await _open(id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(title: const Text(InspectionText.title)),
      floatingActionButton: _controller.canStart
          ? FloatingActionButton.extended(
              key: const Key('inspection-start'),
              onPressed: _controller.busy ? null : _start,
              icon: const Icon(Icons.add),
              label: const Text(InspectionText.start),
            )
          : null,
      body: _controller.busy && !_controller.loaded
          ? const AppBusy()
          : ListView(
              padding: pagePadding(context, bottom: 96),
              children: [
                const SectionIntro(
                  title: InspectionText.title,
                  description: InspectionText.tileSubtitle,
                  icon: Icons.fact_check_outlined,
                ),
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(InspectionText.documentaryNotice),
                  ),
                ),
                const SizedBox(height: 16),
                if (_controller.error != null) ...[
                  AppMessage(
                    text: _controller.error!,
                    onRetry: _controller.load,
                  ),
                  const SizedBox(height: 16),
                ],
                if (_controller.loaded && _controller.denied)
                  const AppMessage(text: InspectionText.notAvailableForRole)
                else if (_controller.loaded && _controller.summaries.isEmpty)
                  const AppEmptyState(
                    icon: Icons.fact_check_outlined,
                    title: InspectionText.emptyTitle,
                    body: InspectionText.emptyBody,
                  )
                else
                  for (final summary in _controller.summaries)
                    Card(
                      child: ListTile(
                        key: Key('inspection-${summary.id}'),
                        title: Text(inspectionKindLabel(summary.kind)),
                        subtitle: Text(
                          [
                            inspectionStateLabel(summary.state),
                            InspectionText.startedOn(
                              inspectionDate(context, summary.createdAt),
                            ),
                            if (summary.finalizedAt != null)
                              InspectionText.finalizedAt(
                                inspectionDateTime(
                                  context,
                                  summary.finalizedAt!,
                                ),
                              ),
                            InspectionText.counts(
                              summary.items,
                              summary.damaged,
                              summary.notInspected,
                            ),
                            if (summary.correctsReportId != null)
                              InspectionText.isCorrection,
                          ].join('\n'),
                        ),
                        trailing: const Icon(Icons.chevron_left),
                        onTap: () => _open(summary.id),
                      ),
                    ),
              ],
            ),
    ),
  );
}

class _StartChoice {
  const _StartChoice(this.kind, this.comparedReportId);

  final InspectionKind kind;
  final String? comparedReportId;
}

class _StartDialog extends StatefulWidget {
  const _StartDialog({required this.finalized});

  final List<InspectionSummary> finalized;

  @override
  State<_StartDialog> createState() => _StartDialogState();
}

class _StartDialogState extends State<_StartDialog> {
  InspectionKind _kind = InspectionKind.moveIn;
  String? _compared;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(InspectionText.start),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<InspectionKind>(
            key: const Key('inspection-kind'),
            initialValue: _kind,
            isExpanded: true,
            decoration: const InputDecoration(labelText: InspectionText.kind),
            items: [
              for (final kind in InspectionKind.values)
                if (kind != InspectionKind.unknown)
                  DropdownMenuItem(
                    value: kind,
                    child: Text(inspectionKindLabel(kind)),
                  ),
            ],
            onChanged: (value) => setState(() => _kind = value ?? _kind),
          ),
          if (widget.finalized.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              key: const Key('inspection-compare-with'),
              initialValue: _compared,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: InspectionText.compareWith,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  child: Text(InspectionText.noComparison),
                ),
                for (final summary in widget.finalized)
                  DropdownMenuItem<String?>(
                    value: summary.id,
                    child: Text(
                      '${inspectionKindLabel(summary.kind)} · '
                      '${inspectionDate(context, summary.finalizedAt ?? summary.createdAt)}',
                    ),
                  ),
              ],
              onChanged: (value) => setState(() => _compared = value),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('inspection-start-submit'),
        onPressed: () =>
            Navigator.of(context).pop(_StartChoice(_kind, _compared)),
        child: const Text(InspectionText.start),
      ),
    ],
  );
}
