import 'package:flutter/material.dart';

import '../../../app/app_theme.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../domain/asset.dart';
import 'asset_labels.dart';
import 'inventory_controller.dart';

class InventoryOverview extends StatelessWidget {
  const InventoryOverview({
    required this.controller,
    required this.onOpen,
    super.key,
  });
  final InventoryController controller;
  final void Function(Asset) onOpen;
  AssetCategory? _categoryFor(String code) {
    for (final category in controller.categories) {
      if (category.code == code) return category;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (controller.busy && !controller.loaded) return const AppBusy();
    final assets = controller.visibleAssets;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1008),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: AppTheme.navy,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.inventory_2_outlined,
                    color: Color(0xFFAFDFD4),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    AppText.inventory,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    controller.isViewer
                        ? AppText.viewerScopeNotice
                        : AppText.inventoryIntro,
                    style: const TextStyle(color: Colors.white, height: 1.6),
                  ),
                ],
              ),
            ),

            if (controller.error != null) ...[
              AppMessage(text: controller.error!, onRetry: controller.load),
              const SizedBox(height: 16),
            ],
            if (!controller.isViewer && controller.rooms.isNotEmpty) ...[
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _RoomChip(
                      label: AppText.allRooms,
                      selected: controller.roomFilter == null,
                      onSelected: () => controller.filterByRoom(null),
                    ),
                    for (final room in controller.rooms)
                      _RoomChip(
                        label: room.name,
                        selected: controller.roomFilter == room.id,
                        onSelected: () => controller.filterByRoom(room.id),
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
                      contentPadding: const EdgeInsets.all(20),
                      leading: const Icon(
                        Icons.devices_other_outlined,
                        color: AppTheme.navy,
                      ),
                      title: Text(
                        asset.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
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
                      trailing: controller.isViewer
                          ? null
                          : const Icon(Icons.chevron_left, semanticLabel: ''),
                      onTap: controller.isViewer ? null : () => onOpen(asset),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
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
