import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import 'inventory_overview.dart';
import '../../../l10n/app_text.dart';
import '../domain/asset.dart';
import 'asset_detail_page.dart';
import 'asset_labels.dart';
import 'inventory_controller.dart';
import 'rooms_page.dart';

/// Appliances of one home, optionally filtered to a room. A VIEWER sees the
/// shared projection with no rooms, no filters and no way into the detail screen.
class InventoryPage extends StatefulWidget {
  const InventoryPage({required this.scope, this.embedded = false, super.key});

  final HomeScope scope;

  /// Shown as a tab of the home: no back arrow, which would close the home.
  final bool embedded;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  late final InventoryController _controller = InventoryController(
    repository: widget.scope.assets,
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

  AssetCategory? _categoryFor(String code) {
    for (final category in _controller.categories) {
      if (category.code == code) return category;
    }
    return null;
  }

  Future<void> _addAsset() async {
    final draft = await showDialog<_AssetDraft>(
      context: context,
      builder: (context) => _AssetDialog(
        categories: _controller.categories,
        rooms: _controller.rooms,
        initialRoomId: _controller.roomFilter,
      ),
    );
    if (draft == null) return;
    await _controller.createAsset(draft.categoryCode, draft.name, draft.roomId);
  }

  Future<void> _openRooms() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => RoomsPage(controller: _controller)),
    );
    await _controller.load();
  }

  Future<void> _openAsset(Asset asset) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AssetDetailPage(
          scope: widget.scope,
          asset: asset,
          category: _categoryFor(asset.categoryCode),
          rooms: _controller.rooms,
          replacementCandidates: _controller.assets
              .where(
                (candidate) => candidate.isActive && candidate.id != asset.id,
              )
              .toList(growable: false),
        ),
      ),
    );
    await _controller.load();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: !widget.embedded,
      title: const Text(AppText.inventory),
      actions: [
        if (_controller.canEdit)
          IconButton(
            key: const Key('inventory-rooms'),
            onPressed: _openRooms,
            icon: const Icon(Icons.meeting_room_outlined),
            tooltip: AppText.manageRooms,
          ),
        IconButton(
          onPressed: _controller.load,
          icon: const Icon(Icons.refresh),
          tooltip: AppText.refresh,
        ),
      ],
    ),
    floatingActionButton: _controller.canEdit
        ? FloatingActionButton.extended(
            key: const Key('inventory-add-asset'),
            onPressed: _addAsset,
            icon: const Icon(Icons.add),
            label: const Text(AppText.addAsset),
          )
        : null,
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) =>
          InventoryOverview(controller: _controller, onOpen: _openAsset),
    ),
  );
}

class _AssetDraft {
  const _AssetDraft(this.categoryCode, this.name, this.roomId);

  final String categoryCode;
  final String name;
  final String? roomId;
}

class _AssetDialog extends StatefulWidget {
  const _AssetDialog({
    required this.categories,
    required this.rooms,
    this.initialRoomId,
  });

  final List<AssetCategory> categories;
  final List<Room> rooms;
  final String? initialRoomId;

  @override
  State<_AssetDialog> createState() => _AssetDialogState();
}

class _AssetDialogState extends State<_AssetDialog> {
  final _name = TextEditingController();
  String? _category;
  String? _roomId;

  @override
  void initState() {
    super.initState();
    _roomId = widget.initialRoomId;
    _category = widget.categories.isEmpty ? null : widget.categories.first.code;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(AppText.addAsset),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DropdownButtonFormField<String>(
            key: const Key('asset-category-field'),
            initialValue: _category,
            isExpanded: true,
            decoration: const InputDecoration(labelText: AppText.assetCategory),
            items: [
              for (final category in widget.categories)
                DropdownMenuItem(
                  value: category.code,
                  child: Text(categoryLabel(category, category.code)),
                ),
            ],
            onChanged: (value) => setState(() => _category = value),
          ),
          const SizedBox(height: 16),
          TextField(
            key: const Key('asset-name-field'),
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: AppText.assetName,
              hintText: AppText.assetNameHint,
            ),
          ),
          if (widget.rooms.isNotEmpty)
            DropdownButtonFormField<String>(
              key: const Key('asset-room-field'),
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
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('asset-create-submit'),
        onPressed: _category == null
            ? null
            : () =>
                  Navigator.of(context)
                      .pop(_AssetDraft(_category!, _name.text, _roomId)),
        child: const Text(AppText.save),
      ),
    ],
  );
}
