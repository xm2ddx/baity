import 'package:flutter/material.dart';

import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../domain/asset.dart';
import 'inventory_controller.dart';

/// Rooms exist to organise appliances, so this screen always shows how many each
/// one holds: deleting a room must be a decision made with that number in view.
class RoomsPage extends StatelessWidget {
  const RoomsPage({required this.controller, super.key});

  final InventoryController controller;

  Future<void> _add(BuildContext context) async {
    final draft = await showDialog<_RoomDraft>(
      context: context,
      builder: (context) => const _RoomDialog(),
    );
    if (draft == null) return;
    await controller.createRoom(draft.name, draft.floorLabel);
  }

  Future<void> _rename(BuildContext context, Room room) async {
    final draft = await showDialog<_RoomDraft>(
      context: context,
      builder: (context) =>
          _RoomDialog(initialName: room.name, initialFloor: room.floorLabel),
    );
    if (draft == null) return;
    await controller.renameRoom(room, draft.name);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(AppText.manageRooms)),
    floatingActionButton: FloatingActionButton.extended(
      key: const Key('rooms-add'),
      onPressed: () => _add(context),
      icon: const Icon(Icons.add),
      label: const Text(AppText.addRoom),
    ),
    body: ListenableBuilder(
      listenable: controller,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        children: [
          if (controller.error != null) ...[
            AppMessage(text: controller.error!),
            const SizedBox(height: 16),
          ],
          if (controller.rooms.isEmpty)
            const AppEmptyState(
              icon: Icons.meeting_room_outlined,
              title: AppText.rooms,
              body: AppText.roomsEmpty,
            )
          else
            for (final room in controller.rooms)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Card(
                  child: ListTile(
                    title: Text(room.name),
                    subtitle: Text(
                      [
                        if ((room.floorLabel ?? '').isNotEmpty)
                          room.floorLabel!,
                        '${AppText.assetCountLabel}: ${room.assetCount}',
                      ].join(' · '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: AppText.rename,
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => _rename(context, room),
                        ),
                        IconButton(
                          tooltip: AppText.deleteRoom,
                          icon: const Icon(Icons.delete_outline),
                          // A room with appliances is never deleted from here; the
                          // user is told why instead of being handed a failure.
                          onPressed: controller.canManage && room.isEmpty
                              ? () => controller.deleteRoom(room)
                              : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          if (controller.rooms.any((room) => !room.isEmpty))
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(AppText.roomNotEmpty),
            ),
        ],
      ),
    ),
  );
}

class _RoomDraft {
  const _RoomDraft(this.name, this.floorLabel);

  final String name;
  final String? floorLabel;
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog({this.initialName, this.initialFloor});

  final String? initialName;
  final String? initialFloor;

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName,
  );
  late final TextEditingController _floor = TextEditingController(
    text: widget.initialFloor,
  );

  @override
  void dispose() {
    _name.dispose();
    _floor.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initialName == null ? AppText.addRoom : AppText.rename),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('room-name-field'),
          controller: _name,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: AppText.roomName,
            hintText: AppText.roomNameHint,
          ),
        ),
        TextField(
          key: const Key('room-floor-field'),
          controller: _floor,
          maxLength: 30,
          decoration: const InputDecoration(
            labelText: AppText.floorLabel,
            hintText: AppText.floorHint,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('room-submit'),
        onPressed: () =>
            Navigator.of(context).pop(_RoomDraft(_name.text, _floor.text)),
        child: const Text(AppText.save),
      ),
    ],
  );
}
