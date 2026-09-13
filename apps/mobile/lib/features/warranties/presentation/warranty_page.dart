import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/warranty_text.dart';
import '../domain/warranty.dart';
import 'warranty_controller.dart';
import 'warranty_evidence_page.dart';

String termLabel(WarrantyTerm term) => switch (term) {
  WarrantyTerm.fixed => WarrantyText.fixed,
  WarrantyTerm.lifetime => WarrantyText.lifetime,
  WarrantyTerm.unknown => WarrantyText.unknown,
  WarrantyTerm.unsupported => WarrantyText.unsupported,
};

class WarrantyPage extends StatefulWidget {
  const WarrantyPage({
    required this.scope,
    required this.assetId,
    required this.assetName,
    super.key,
  });
  final HomeScope scope;
  final String assetId, assetName;
  @override
  State<WarrantyPage> createState() => _WarrantyPageState();
}

class _WarrantyPageState extends State<WarrantyPage> {
  late final _controller = WarrantyController(
    repository: widget.scope.warranties,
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

  Future<void> _edit([Warranty? warranty]) => showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _WarrantyForm(controller: _controller, existing: warranty),
  );

  /// Attaching evidence bumps the warranty revision on the server, so the list
  /// reloads when the screen reports that something was attached.
  Future<void> _openEvidence(Warranty warranty) async {
    final attached = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            WarrantyEvidencePage(scope: widget.scope, warranty: warranty),
      ),
    );
    if (attached ?? false) await _controller.load();
  }

  Future<void> _delete(Warranty warranty) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text(WarrantyText.remove),
        content: const Text(WarrantyText.deleteHint),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text(AppText.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(WarrantyText.remove),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _controller.delete(warranty);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) => Scaffold(
      appBar: AppBar(
        title: Text('${WarrantyText.title} — ${widget.assetName}'),
        actions: [
          IconButton(
            onPressed: _controller.busy ? null : _controller.load,
            icon: const Icon(Icons.refresh),
            tooltip: AppText.refresh,
          ),
        ],
      ),
      floatingActionButton: _controller.canEdit
          ? FloatingActionButton.extended(
              key: const Key('warranty-add'),
              onPressed: _controller.busy ? null : _edit,
              icon: const Icon(Icons.add),
              label: const Text(WarrantyText.add),
            )
          : null,
      body: ListView(
        padding: pagePadding(context, bottom: 100),
        children: [
          SectionIntro(
            title: widget.assetName,
            description: WarrantyText.overviewIntro,
            icon: Icons.verified_outlined,
          ),
          if (_controller.busy) const LinearProgressIndicator(),
          if (_controller.error != null)
            AppMessage(
              text: _controller.error!,
              onRetry: _controller.busy ? null : _controller.load,
            ),
          if (!_controller.busy &&
              _controller.error == null &&
              _controller.records.isEmpty)
            const ListTile(
              title: Text(WarrantyText.empty),
              subtitle: Text(WarrantyText.emptyHint),
            ),
          for (final warranty in _controller.records)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      warranty.draft.coverageScope,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (warranty.draft.provider.isNotEmpty)
                      Text(warranty.draft.provider),
                    Text(termLabel(warranty.draft.term)),
                    if (warranty.draft.startDate.isNotEmpty)
                      Text(
                        '${WarrantyText.start}: ${warranty.draft.startDate}',
                      ),
                    if (warranty.draft.endDate.isNotEmpty)
                      Text('${WarrantyText.end}: ${warranty.draft.endDate}'),
                    if (warranty.draft.notes.isNotEmpty)
                      Text(warranty.draft.notes),
                    if (warranty.draft.contact.isNotEmpty)
                      Text(warranty.draft.contact),
                    const SizedBox(height: 8),
                    Text(switch (warranty.verification) {
                      'user_verified' => WarrantyText.userVerified,
                      'unverified' => WarrantyText.unverified,
                      _ => WarrantyText.unknownVerification,
                    }),
                    Wrap(
                      spacing: 8,
                      children: [
                        if (_controller.canEdit &&
                            warranty.draft.term != WarrantyTerm.unsupported)
                          TextButton(
                            onPressed: _controller.busy
                                ? null
                                : () => _edit(warranty),
                            child: const Text(WarrantyText.edit),
                          ),
                        if (_controller.canDelete)
                          TextButton(
                            onPressed: _controller.busy
                                ? null
                                : () => _delete(warranty),
                            child: const Text(WarrantyText.remove),
                          ),
                        if (warranty.draft.term != WarrantyTerm.unsupported)
                          TextButton(
                            key: Key('warranty-evidence-${warranty.id}'),
                            onPressed: _controller.busy
                                ? null
                                : () => _openEvidence(warranty),
                            child: const Text(WarrantyText.evidence),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Keep all fields mounted until the command is confirmed. Validation, timeouts
/// and revision conflicts display inline; closing a dialog never discards a
/// failing request behind a misleading success message.
class _WarrantyForm extends StatefulWidget {
  const _WarrantyForm({required this.controller, this.existing});
  final WarrantyController controller;
  final Warranty? existing;
  @override
  State<_WarrantyForm> createState() => _WarrantyFormState();
}

class _WarrantyFormState extends State<_WarrantyForm> {
  late final _scope = TextEditingController(
    text: widget.existing?.draft.coverageScope,
  );
  late final _provider = TextEditingController(
    text: widget.existing?.draft.provider,
  );
  late final _start = TextEditingController(
    text: widget.existing?.draft.startDate,
  );
  late final _end = TextEditingController(text: widget.existing?.draft.endDate);
  late final _notes = TextEditingController(text: widget.existing?.draft.notes);
  late final _contact = TextEditingController(
    text: widget.existing?.draft.contact,
  );
  late WarrantyTerm _term = widget.existing?.draft.term ?? WarrantyTerm.unknown;
  bool _confirmed = false;
  bool _submitted = false;
  @override
  void dispose() {
    for (final field in [_scope, _provider, _start, _end, _notes, _contact]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _submitted = true);
    final saved = await widget.controller.save(
      WarrantyDraft(
        coverageScope: _scope.text,
        provider: _provider.text,
        term: _term,
        startDate: _start.text,
        endDate: _end.text,
        notes: _notes.text,
        contact: _contact.text,
        userConfirmed: _confirmed,
      ),
      existing: widget.existing,
    );
    if (saved && mounted) Navigator.of(context).pop();
  }

  Widget _field(
    String key,
    TextEditingController controller,
    String label,
    int max, {
    bool date = false,
  }) => TextField(
    key: Key(key),
    controller: controller,
    maxLength: max,
    enabled: !widget.controller.busy,
    textDirection: date ? TextDirection.ltr : null,
    autocorrect: false,
    enableSuggestions: false,
    decoration: InputDecoration(
      labelText: label,
      hintText: date ? WarrantyText.dateHint : null,
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => PopScope(
      canPop: !widget.controller.busy,
      child: AlertDialog(
        title: Text(
          widget.existing == null ? WarrantyText.add : WarrantyText.edit,
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(WarrantyText.manualHint),
                if (_submitted && widget.controller.error != null)
                  AppMessage(text: widget.controller.error!),
                _field('warranty-scope', _scope, WarrantyText.scope, 200),
                _field(
                  'warranty-provider',
                  _provider,
                  WarrantyText.provider,
                  120,
                ),
                DropdownButtonFormField<WarrantyTerm>(
                  key: const Key('warranty-term'),
                  initialValue: _term,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: WarrantyText.term,
                  ),
                  items: [
                    for (final term in [
                      WarrantyTerm.unknown,
                      WarrantyTerm.fixed,
                      WarrantyTerm.lifetime,
                    ])
                      DropdownMenuItem(
                        value: term,
                        child: Text(termLabel(term)),
                      ),
                  ],
                  onChanged: widget.controller.busy
                      ? null
                      : (term) {
                          if (term != null) setState(() => _term = term);
                        },
                ),
                _field(
                  'warranty-start',
                  _start,
                  WarrantyText.start,
                  10,
                  date: true,
                ),
                // Keep a previously entered expiry visible after a term change so it is
                // explicitly cleared by the user, never silently discarded.
                if (_term == WarrantyTerm.fixed || _end.text.isNotEmpty)
                  _field(
                    'warranty-end',
                    _end,
                    WarrantyText.end,
                    10,
                    date: true,
                  ),
                _field('warranty-notes', _notes, WarrantyText.notes, 2000),
                _field('warranty-contact', _contact, WarrantyText.contact, 240),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(WarrantyText.confirmed),
                  value: _confirmed,
                  onChanged: widget.controller.busy
                      ? null
                      : (value) => setState(() => _confirmed = value ?? false),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: widget.controller.busy
                ? null
                : () => Navigator.of(context).pop(),
            child: const Text(AppText.cancel),
          ),
          FilledButton(
            key: const Key('warranty-save'),
            onPressed: widget.controller.busy ? null : _save,
            child: const Text(AppText.save),
          ),
        ],
      ),
    ),
  );
}
