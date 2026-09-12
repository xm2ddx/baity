import 'package:flutter/material.dart';

import '../../warranties/domain/warranty_repository.dart';

import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../homes/domain/home.dart';
import '../domain/asset.dart';
import '../domain/asset_repository.dart';
import 'asset_detail_page.dart';
import 'asset_labels.dart';
import 'inventory_controller.dart';
import 'rooms_page.dart';

/// Appliances of one home, optionally filtered to a room. A VIEWER sees the
/// shared projection with no rooms, no filters and no way into the detail screen.
class InventoryPage extends StatefulWidget {
  const InventoryPage({
    required this.repository,
    required this.warrantyRepository,
    required this.home,
    super.key,
  });

  final AssetRepository repository;
  final WarrantyRepository warrantyRepository;
  final Home home;

  @override
  State<InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<InventoryPage> {
  late final InventoryController _controller = InventoryController(
    repository: widget.repository,
    home: widget.home,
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
          repository: widget.repository,
          warrantyRepository: widget.warrantyRepository,
          home: widget.home,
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
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        final assets = _controller.visibleAssets;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            if (_controller.isViewer)
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Card(
                  child: ListTile(
                    leading: Icon(Icons.visibility_outlined),
                    title: Text(AppText.viewerScopeNotice),
                  ),
                ),
              ),
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (!_controller.isViewer && _controller.rooms.isNotEmpty) ...[
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _RoomChip(
                      label: AppText.allRooms,
                      selected: _controller.roomFilter == null,
                      onSelected: () => _controller.filterByRoom(null),
                    ),
                    for (final room in _controller.rooms)
                      _RoomChip(
                        label: room.name,
                        selected: _controller.roomFilter == room.id,
                        onSelected: () => _controller.filterByRoom(room.id),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (assets.isEmpty)
              const AppEmptyState(
                icon: Icons.devices_other_outlined,
                title: AppText.assetsEmptyTitle,
                body: AppText.assetsEmptyBody,
              )
            else
              for (final asset in assets)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(asset.name),
                      subtitle: Text(
                        [
                          categoryLabel(
                            _categoryFor(asset.categoryCode),
                            asset.categoryCode,
                          ),
                          conditionLabel(asset.condition),
                          if (!asset.isActive) lifecycleLabel(asset.lifecycle),
                        ].join(' · '),
                      ),
                      trailing: _controller.isViewer
                          ? null
                          : const Icon(Icons.chevron_left, semanticLabel: ''),
                      onTap: _controller.isViewer
                          ? null
                          : () => _openAsset(asset),
                    ),
                  ),
                ),
          ],
        );
      },
    ),
  );
}

class _RoomChip extends StatelessWidget {
  const _RoomChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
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
