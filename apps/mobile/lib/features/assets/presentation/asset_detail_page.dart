import 'package:flutter/material.dart';

import '../../documents/presentation/asset_documents_page.dart';
import '../../expenses/presentation/expenses_page.dart';
import '../../maintenance/presentation/asset_maintenance_page.dart';
import '../../../l10n/expense_text.dart';
import '../../../l10n/maintenance_text.dart';
import '../../../l10n/document_text.dart';
import '../../warranties/presentation/warranty_page.dart';
import '../../../l10n/warranty_text.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../domain/asset.dart';
import 'asset_detail_controller.dart';
import 'asset_labels.dart';
import 'asset_summary_card.dart';

/// One appliance: identity, identifiers, template details and lifecycle actions.
/// Identifiers live behind this screen only, never in a list or a link (§23).
class AssetDetailPage extends StatefulWidget {
  const AssetDetailPage({
    required this.scope,
    required this.asset,
    required this.rooms,
    required this.replacementCandidates,
    this.category,
    super.key,
  });

  final HomeScope scope;
  final Asset asset;
  final AssetCategory? category;
  final List<Room> rooms;
  final List<Asset> replacementCandidates;

  @override
  State<AssetDetailPage> createState() => _AssetDetailPageState();
}

class _AssetDetailPageState extends State<AssetDetailPage> {
  late final AssetDetailController _controller = AssetDetailController(
    repository: widget.scope.assets,
    home: widget.scope.home,
    assetId: widget.asset.id,
    category: widget.category,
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

  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(AppText.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text(AppText.confirm),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _edit(AssetDetail detail) async {
    final draft = await showDialog<_AssetFieldsDraft>(
      context: context,
      builder: (context) =>
          _AssetFieldsDialog(detail: detail, rooms: widget.rooms),
    );
    if (draft == null) return;
    await _controller.updateFields(
      name: draft.name,
      brand: draft.brand,
      model: draft.model,
      purchasedOn: draft.purchasedOn,
      condition: draft.condition,
      roomId: draft.roomId,
    );
  }

  Future<void> _addIdentifier() async {
    final draft = await showDialog<_IdentifierDraft>(
      context: context,
      builder: (context) => const _IdentifierDialog(),
    );
    if (draft == null) return;
    await _controller.addIdentifier(draft.kind, draft.value);
  }

  Future<void> _editProperties(AssetDetail detail) async {
    final keys = widget.category?.allowedKeys ?? const <String>[];
    if (keys.isEmpty) return;
    final values = await showDialog<Map<String, String>>(
      context: context,
      builder: (context) =>
          _PropertiesDialog(keys: keys, initial: detail.properties),
    );
    if (values == null) return;
    await _controller.setProperties(values);
  }

  Future<void> _replace() async {
    final target = await showDialog<Asset>(
      context: context,
      builder: (context) =>
          _ReplacementDialog(candidates: widget.replacementCandidates),
    );
    if (target == null) return;
    await _controller.replaceWith(target.id);
  }

  Future<void> _delete() async {
    if (!await _confirm(AppText.deleteAsset, AppText.deleteAssetWarning)) {
      return;
    }
    if (await _controller.delete() && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.asset.name)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final detail = _controller.detail;
        if (detail == null) {
          return _controller.error == null
              ? const AppBusy()
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: AppMessage(
                    text: _controller.error!,
                    onRetry: _controller.load,
                  ),
                );
        }
        final asset = detail.asset;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1008),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                AssetSummaryCard(
                  asset: asset,
                  category: widget.category,
                  onEdit: _controller.canEdit ? () => _edit(detail) : null,
                ),
                const SizedBox(height: 20),
                Card(
                  child: ListTile(
                    key: const Key('asset-warranties'),
                    leading: const Icon(Icons.verified_user_outlined),
                    title: const Text(WarrantyText.title),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => WarrantyPage(
                          scope: widget.scope,
                          assetId: asset.id,
                          assetName: asset.name,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    key: const Key('asset-documents'),
                    leading: const Icon(Icons.attach_file),
                    title: const Text(DocumentText.assetDocuments),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => AssetDocumentsPage(
                          scope: widget.scope,
                          assetId: asset.id,
                          assetName: asset.name,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    key: const Key('asset-maintenance'),
                    leading: const Icon(Icons.build_outlined),
                    title: const Text(MaintenanceText.assetMaintenance),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => AssetMaintenancePage(
                          scope: widget.scope,
                          assetId: asset.id,
                          assetName: asset.name,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    key: const Key('asset-expenses'),
                    leading: const Icon(Icons.receipt_long_outlined),
                    title: const Text(ExpenseText.assetExpenses),
                    trailing: const Icon(Icons.chevron_left),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => ExpensesPage(
                          scope: widget.scope,
                          assetId: asset.id,
                          assetName: asset.name,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (_controller.error != null) ...[
                  AppMessage(text: _controller.error!),
                  const SizedBox(height: 16),
                ],
                if (_controller.duplicateIdentifierWarning) ...[
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.info_outline),
                      title: Text(AppText.identifierDuplicate),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Card(
                  child: Column(
                    children: [
                      _Field(label: AppText.brand, value: asset.brand),
                      _Field(label: AppText.model, value: asset.model),
                      _Field(
                        label: AppText.purchaseDate,
                        value: asset.purchasedOn == null
                            ? null
                            : '${asset.purchasedOn!.year}-'
                                  '${asset.purchasedOn!.month.toString().padLeft(2, '0')}-'
                                  '${asset.purchasedOn!.day.toString().padLeft(2, '0')}',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _SectionTitle(AppText.identifiers),
                const Text(AppText.identifiersNote),
                const SizedBox(height: 8),
                Card(
                  child: Column(
                    children: [
                      if (detail.identifiers.isEmpty)
                        const ListTile(title: Text(AppText.noIdentifiers)),
                      for (final identifier in detail.identifiers)
                        ListTile(
                          title: Text(
                            identifier.value,
                            textDirection: TextDirection.ltr,
                          ),
                          subtitle: Text(identifierKindLabel(identifier.kind)),
                          trailing: _controller.canEdit
                              ? IconButton(
                                  tooltip: AppText.revoke,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _controller.removeIdentifier(
                                    identifier.id,
                                  ),
                                )
                              : null,
                        ),
                      if (_controller.canEdit)
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsets.all(8),
                            child: TextButton.icon(
                              key: const Key('asset-add-identifier'),
                              onPressed: _addIdentifier,
                              icon: const Icon(Icons.qr_code_2_outlined),
                              label: const Text(AppText.addIdentifier),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _SectionTitle(AppText.properties),
                Card(
                  child: Column(
                    children: [
                      if ((widget.category?.allowedKeys ?? const []).isEmpty)
                        const ListTile(title: Text(AppText.propertiesEmpty))
                      else ...[
                        for (final key in widget.category!.allowedKeys)
                          _Field(
                            label: propertyLabel(key),
                            value: detail.properties[key],
                          ),
                        if (_controller.canEdit)
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: TextButton.icon(
                                key: const Key('asset-edit-properties'),
                                onPressed: () => _editProperties(detail),
                                icon: const Icon(Icons.tune),
                                label: const Text(AppText.saveProperties),
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                if (_controller.canManage) ...[
                  const SizedBox(height: 24),
                  _SectionTitle(AppText.dangerZone),
                  Card(
                    child: Column(
                      children: [
                        if (asset.isActive)
                          ListTile(
                            key: const Key('asset-replace'),
                            leading: const Icon(Icons.swap_horiz),
                            title: const Text(AppText.replaceAsset),
                            subtitle: const Text(AppText.replaceAssetHint),
                            onTap: widget.replacementCandidates.isEmpty
                                ? null
                                : _replace,
                          ),
                        if (asset.isActive)
                          ListTile(
                            key: const Key('asset-retire'),
                            leading: const Icon(Icons.power_settings_new),
                            title: const Text(AppText.retireAsset),
                            onTap: _controller.retire,
                          ),
                        ListTile(
                          key: const Key('asset-delete'),
                          leading: Icon(
                            Icons.delete_outline,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          title: const Text(AppText.deleteAsset),
                          subtitle: const Text(AppText.deleteAssetWarning),
                          onTap: _delete,
                        ),
                      ],
                    ),
                  ),
                ],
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

/// An absent value is stated as "not recorded" rather than left blank: the app
/// never implies it knows something it was not told (§5).
class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => ListTile(
    dense: true,
    title: Text(label, style: Theme.of(context).textTheme.bodySmall),
    subtitle: Text((value ?? '').isEmpty ? AppText.notRecorded : value!),
  );
}

class _AssetFieldsDraft {
  const _AssetFieldsDraft({
    required this.name,
    this.brand,
    this.model,
    this.purchasedOn,
    this.condition,
    this.roomId,
  });

  final String name;
  final String? brand;
  final String? model;
  final DateTime? purchasedOn;
  final AssetCondition? condition;
  final String? roomId;
}

class _AssetFieldsDialog extends StatefulWidget {
  const _AssetFieldsDialog({required this.detail, required this.rooms});

  final AssetDetail detail;
  final List<Room> rooms;

  @override
  State<_AssetFieldsDialog> createState() => _AssetFieldsDialogState();
}

class _AssetFieldsDialogState extends State<_AssetFieldsDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.detail.asset.name,
  );
  late final TextEditingController _brand = TextEditingController(
    text: widget.detail.asset.brand,
  );
  late final TextEditingController _model = TextEditingController(
    text: widget.detail.asset.model,
  );
  late AssetCondition _condition = widget.detail.asset.condition;
  late String? _roomId = widget.detail.asset.roomId;
  late DateTime? _purchasedOn = widget.detail.asset.purchasedOn;

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _purchasedOn ?? now,
      firstDate: DateTime(now.year - 40),
      // No future purchase date: the server refuses one, and so does the picker.
      lastDate: now,
    );
    if (picked != null) setState(() => _purchasedOn = picked);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.editAsset),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('asset-edit-name'),
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(labelText: AppText.assetName),
          ),
          TextField(
            key: const Key('asset-edit-brand'),
            controller: _brand,
            maxLength: 60,
            decoration: const InputDecoration(labelText: AppText.brand),
          ),
          TextField(
            key: const Key('asset-edit-model'),
            controller: _model,
            maxLength: 60,
            decoration: const InputDecoration(labelText: AppText.model),
          ),
          const SizedBox(height: 12),
          const Text(AppText.conditionLabel),
          const SizedBox(height: 8),
          SegmentedButton<AssetCondition>(
            segments: [
              for (final condition in AssetCondition.values)
                ButtonSegment(
                  value: condition,
                  label: Text(conditionLabel(condition)),
                ),
            ],
            selected: {_condition},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _condition = selection.first),
          ),
          const SizedBox(height: 12),
          if (widget.rooms.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _roomId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: AppText.rooms),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text(AppText.withoutRoom),
                ),
                for (final room in widget.rooms)
                  DropdownMenuItem(value: room.id, child: Text(room.name)),
              ],
              onChanged: (value) => setState(() => _roomId = value),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  _purchasedOn == null
                      ? '${AppText.purchaseDate}: ${AppText.notRecorded}'
                      : '${AppText.purchaseDate}: ${_purchasedOn!.toIso8601String().split('T').first}',
                ),
              ),
              TextButton(
                onPressed: _pickDate,
                child: const Text(AppText.pickDate),
              ),
            ],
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
        key: const Key('asset-edit-submit'),
        onPressed: () => Navigator.of(context).pop(
          _AssetFieldsDraft(
            name: _name.text,
            brand: _brand.text,
            model: _model.text,
            purchasedOn: _purchasedOn,
            condition: _condition,
            roomId: _roomId,
          ),
        ),
        child: const Text(AppText.save),
      ),
    ],
  );
}

class _IdentifierDraft {
  const _IdentifierDraft(this.kind, this.value);

  final IdentifierKind kind;
  final String value;
}

class _IdentifierDialog extends StatefulWidget {
  const _IdentifierDialog();

  @override
  State<_IdentifierDialog> createState() => _IdentifierDialogState();
}

class _IdentifierDialogState extends State<_IdentifierDialog> {
  final _value = TextEditingController();
  IdentifierKind _kind = IdentifierKind.serial;

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.addIdentifier),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SegmentedButton<IdentifierKind>(
          segments: [
            for (final kind in IdentifierKind.values)
              ButtonSegment(
                value: kind,
                label: Text(identifierKindLabel(kind)),
              ),
          ],
          selected: {_kind},
          showSelectedIcon: false,
          onSelectionChanged: (selection) =>
              setState(() => _kind = selection.first),
        ),
        const SizedBox(height: 16),
        TextField(
          key: const Key('identifier-value-field'),
          controller: _value,
          autofocus: true,
          maxLength: 120,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(labelText: AppText.identifierValue),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('identifier-submit'),
        onPressed: () =>
            Navigator.of(context).pop(_IdentifierDraft(_kind, _value.text)),
        child: const Text(AppText.save),
      ),
    ],
  );
}

class _PropertiesDialog extends StatefulWidget {
  const _PropertiesDialog({required this.keys, required this.initial});

  final List<String> keys;
  final Map<String, String> initial;

  @override
  State<_PropertiesDialog> createState() => _PropertiesDialogState();
}

class _PropertiesDialogState extends State<_PropertiesDialog> {
  late final Map<String, TextEditingController> _fields = {
    for (final key in widget.keys)
      key: TextEditingController(text: widget.initial[key]),
  };

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.properties),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final entry in _fields.entries)
            TextField(
              controller: entry.value,
              maxLength: 200,
              decoration: InputDecoration(labelText: propertyLabel(entry.key)),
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
        key: const Key('properties-submit'),
        onPressed: () => Navigator.of(context).pop({
          for (final entry in _fields.entries) entry.key: entry.value.text,
        }),
        child: const Text(AppText.save),
      ),
    ],
  );
}

class _ReplacementDialog extends StatelessWidget {
  const _ReplacementDialog({required this.candidates});

  final List<Asset> candidates;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.replaceAsset),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(AppText.replaceAssetHint),
        const SizedBox(height: 12),
        for (final candidate in candidates)
          ListTile(
            title: Text(candidate.name),
            onTap: () => Navigator.of(context).pop(candidate),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
    ],
  );
}
