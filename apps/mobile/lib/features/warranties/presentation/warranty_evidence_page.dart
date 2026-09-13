import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/warranty_text.dart';
import '../../documents/domain/document.dart';
import '../../documents/presentation/document_labels.dart';
import '../domain/warranty.dart';
import 'warranty_evidence_controller.dart';

/// Evidence behind one warranty record. The screen states the two limits before
/// the user acts: an attached document is provenance, not verification by the
/// manufacturer, and editing the record afterwards drops the attachment.
class WarrantyEvidencePage extends StatefulWidget {
  const WarrantyEvidencePage({
    required this.scope,
    required this.warranty,
    super.key,
  });

  final HomeScope scope;
  final Warranty warranty;

  @override
  State<WarrantyEvidencePage> createState() => _WarrantyEvidencePageState();
}

class _WarrantyEvidencePageState extends State<WarrantyEvidencePage> {
  late final WarrantyEvidenceController _controller =
      WarrantyEvidenceController(
        repository: widget.scope.warranties,
        documents: widget.scope.documents,
        home: widget.scope.home,
        warranty: widget.warranty,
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

  Future<void> _attach() async {
    final choice = await showDialog<_EvidenceChoice>(
      context: context,
      builder: (context) => _AttachDialog(candidates: _controller.candidates),
    );
    if (choice == null) return;
    final attached = await _controller.attach(
      choice.document,
      locator: choice.locator,
    );
    // The revision moved on the server, so the list behind this screen reloads
    // instead of this screen guessing the new value.
    if (attached && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(WarrantyText.evidence)),
    floatingActionButton: _controller.canAttach
        ? FloatingActionButton.extended(
            key: const Key('warranty-evidence-attach'),
            onPressed: _attach,
            icon: const Icon(Icons.attach_file),
            label: const Text(WarrantyText.evidenceAttach),
          )
        : null,
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return ListView(
          padding: pagePadding(context, bottom: 96),
          children: [
            Card(
              child: ListTile(
                title: Text(widget.warranty.draft.coverageScope),
                subtitle: const Text(WarrantyText.evidenceNotVerification),
              ),
            ),
            const SizedBox(height: 12),
            const Card(
              child: ListTile(
                leading: Icon(Icons.info_outline),
                title: Text(WarrantyText.evidenceInvalidation),
              ),
            ),
            const SizedBox(height: 16),
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (_controller.loaded && _controller.attached.isEmpty)
              const AppEmptyState(
                icon: Icons.description_outlined,
                title: WarrantyText.evidence,
                body: WarrantyText.evidenceEmpty,
              )
            else
              for (final evidence in _controller.attached)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      leading: const Icon(Icons.description_outlined),
                      title: Text(evidence.title),
                      subtitle: Text(
                        (evidence.locator ?? '').isEmpty
                            ? WarrantyText.evidenceNotVerification
                            : evidence.locator!,
                      ),
                    ),
                  ),
                ),
          ],
        );
      },
    ),
  );
}

class _EvidenceChoice {
  const _EvidenceChoice(this.document, this.locator);

  final Document document;
  final String locator;
}

class _AttachDialog extends StatefulWidget {
  const _AttachDialog({required this.candidates});

  final List<Document> candidates;

  @override
  State<_AttachDialog> createState() => _AttachDialogState();
}

class _AttachDialogState extends State<_AttachDialog> {
  final _locator = TextEditingController();
  Document? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.candidates.isEmpty ? null : widget.candidates.first;
  }

  @override
  void dispose() {
    _locator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(WarrantyText.evidenceAttach),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.candidates.isEmpty)
            const Text(WarrantyText.evidenceNoCandidates)
          else ...[
            DropdownButtonFormField<String>(
              key: const Key('evidence-document-field'),
              initialValue: _selected?.id,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: WarrantyText.evidence,
              ),
              items: [
                for (final document in widget.candidates)
                  DropdownMenuItem(
                    value: document.id,
                    child: Text(
                      '${document.title} · ${documentKindLabel(document.kind)}',
                    ),
                  ),
              ],
              onChanged: (value) => setState(
                () => _selected = widget.candidates.firstWhere(
                  (document) => document.id == value,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('evidence-locator-field'),
              controller: _locator,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: WarrantyText.evidenceLocator,
                hintText: WarrantyText.evidenceLocatorHint,
              ),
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
        key: const Key('evidence-attach-submit'),
        onPressed: _selected == null
            ? null
            : () =>
                  Navigator.of(context)
                      .pop(_EvidenceChoice(_selected!, _locator.text)),
        child: const Text(AppText.save),
      ),
    ],
  );
}
