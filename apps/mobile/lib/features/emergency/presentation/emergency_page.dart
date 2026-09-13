import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/page_padding.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/emergency_text.dart';
import '../domain/emergency.dart';
import '../domain/emergency_offline.dart';
import 'emergency_controller.dart';
import 'emergency_labels.dart';

/// Where the breaker and the water shut-off are, and who to call. Read far more
/// often than it is edited, so the facts come first and every missing one says
/// so in words.
class EmergencyPage extends StatefulWidget {
  const EmergencyPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<EmergencyPage> createState() => _EmergencyPageState();
}

class _EmergencyPageState extends State<EmergencyPage> {
  late final EmergencyController _controller = EmergencyController(
    repository: widget.scope.emergency,
    home: widget.scope.home,
    offline: widget.scope.emergencyOffline,
  );

  /// An offline-copy outcome is shown beside the switch that caused it.
  bool _offlineAttempted = false;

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

  Future<void> _enableOffline() async {
    setState(() => _offlineAttempted = true);
    final agreed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(EmergencyText.offlineConsentTitle),
            content: const SingleChildScrollView(
              child: Text(EmergencyText.offlineConsentBody),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(AppText.cancel),
              ),
              FilledButton(
                key: const Key('emergency-offline-confirm'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(EmergencyText.offlineConsentConfirm),
              ),
            ],
          ),
        ) ??
        false;
    if (agreed) await _controller.enableOffline();
  }

  Future<void> _disableOffline() {
    setState(() => _offlineAttempted = true);
    return _controller.disableOffline();
  }

  static String _savedAtLabel(BuildContext context, DateTime value) {
    final local = value.toLocal();
    final localizations = MaterialLocalizations.of(context);
    return '${localizations.formatMediumDate(local)} '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
  }

  static String _lockText(OfflineLeaseState state) => switch (state) {
    OfflineLeaseState.restarted => EmergencyText.offlineLockedRestarted,
    OfflineLeaseState.expired => EmergencyText.offlineLockedExpired,
    OfflineLeaseState.unavailable ||
    OfflineLeaseState.valid => EmergencyText.offlineLockedUnavailable,
  };

  Widget _offlineSection() {
    if (widget.scope.emergencyOffline == null) {
      return const Text(EmergencyText.needsConnection);
    }
    if (_controller.showingOfflineCopy) return const SizedBox.shrink();
    if (!_controller.offlineSupported) {
      return const Text(EmergencyText.offlineUnsupported);
    }
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            key: const Key('emergency-offline-switch'),
            value: _controller.offlineEnabled,
            onChanged: _controller.canChangeOfflineCopy
                ? (value) => value ? _enableOffline() : _disableOffline()
                : null,
            title: const Text(EmergencyText.offlineTitle),
            subtitle: Text(
              _controller.offlineEnabled
                  ? EmergencyText.offlineOnBody
                  : EmergencyText.offlineOffBody,
            ),
          ),
          if (_offlineAttempted && _controller.error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Text(_controller.error!),
            ),
        ],
      ),
    );
  }

  Future<void> _editInformation() => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => EmergencyInformationEditor(controller: _controller),
    ),
  );

  Future<void> _editContact([EmergencyContact? existing]) {
    final contacts = _controller.snapshot?.contacts ?? const [];
    final next = contacts.isEmpty
        ? 0
        : math.min(99, contacts.map((c) => c.sortOrder).reduce(math.max) + 1);
    return showDialog<void>(
      context: context,
      builder: (_) => _ContactDialog(
        controller: _controller,
        existing: existing,
        nextSortOrder: next,
      ),
    );
  }

  Future<void> _delete(EmergencyContact contact) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(EmergencyText.deleteContact),
            content: const Text(EmergencyText.deleteWarning),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text(AppText.cancel),
              ),
              FilledButton(
                key: const Key('emergency-confirm-delete'),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text(AppText.confirm),
              ),
            ],
          ),
        ) ??
        false;
    if (confirmed) await _controller.deleteContact(contact);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(EmergencyText.title)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        final snapshot = _controller.snapshot;
        final info = snapshot?.information;
        // No intro header here: in a power cut or a leak the danger notice and
        // the locations must be the first things on screen.
        return ListView(
          padding: pagePadding(context, bottom: 32),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(EmergencyText.immediateDanger),
              ),
            ),
            const SizedBox(height: 16),
            if (_controller.showingOfflineCopy &&
                _controller.offlineSavedAt != null) ...[
              Card(
                key: const Key('emergency-offline-banner'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    EmergencyText.offlineBanner(
                      _savedAtLabel(context, _controller.offlineSavedAt!),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_controller.offlineLock != null) ...[
              Card(
                key: const Key('emergency-offline-locked'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(_lockText(_controller.offlineLock!)),
                ),
              ),
              const SizedBox(height: 16),
            ],
            if (_controller.error != null && !_offlineAttempted) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (_controller.loaded && _controller.denied)
              const AppMessage(text: EmergencyText.notAvailableForRole)
            else if (_controller.loaded && snapshot != null) ...[
              _SectionHeader(
                title: EmergencyText.locations,
                action: _controller.canEditInformation
                    ? TextButton.icon(
                        key: const Key('emergency-edit-information'),
                        onPressed: _controller.busy ? null : _editInformation,
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text(EmergencyText.editInformation),
                      )
                    : null,
              ),
              if (info == null)
                const AppEmptyState(
                  icon: Icons.health_and_safety_outlined,
                  title: EmergencyText.emptyTitle,
                  body: EmergencyText.emptyBody,
                )
              else
                Card(
                  child: Column(
                    children: [
                      _Fact(
                        EmergencyText.mainBreaker,
                        info.mainBreakerLocation,
                      ),
                      _Fact(
                        EmergencyText.waterShutoff,
                        info.waterShutoffLocation,
                      ),
                      _Fact(
                        EmergencyText.extinguishers,
                        _lines(info.extinguisherLocations),
                      ),
                      _Fact(
                        EmergencyText.smokeAlarms,
                        _lines(info.smokeAlarmLocations),
                      ),
                      _Fact(EmergencyText.instructions, info.instructions),
                      _Fact(
                        EmergencyText.insurance,
                        info.insuranceDocumentRestricted
                            ? EmergencyText.insuranceRestricted
                            : info.insuranceDocumentId != null
                            ? EmergencyText.insuranceLinked
                            : EmergencyText.insuranceNone,
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              _SectionHeader(
                title: EmergencyText.contacts,
                action: _controller.canManageContacts
                    ? TextButton.icon(
                        key: const Key('emergency-add-contact'),
                        onPressed: _controller.busy
                            ? null
                            : () => _editContact(),
                        icon: const Icon(Icons.add),
                        label: const Text(EmergencyText.addContact),
                      )
                    : null,
              ),
              if (snapshot.contacts.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(EmergencyText.noContacts),
                )
              else
                for (final contact in snapshot.contacts)
                  Card(
                    child: ListTile(
                      title: Text(contact.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(emergencyKindLabel(contact.kind)),
                          // A number reads left to right even inside Arabic.
                          Text(
                            contact.phone,
                            key: Key('emergency-phone-${contact.id}'),
                            textDirection: TextDirection.ltr,
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_controller.canEditContacts)
                            IconButton(
                              key: Key('emergency-edit-contact-${contact.id}'),
                              tooltip: EmergencyText.editContact,
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: _controller.busy
                                  ? null
                                  : () => _editContact(contact),
                            ),
                          if (_controller.canManageContacts)
                            IconButton(
                              key: Key(
                                'emergency-delete-contact-${contact.id}',
                              ),
                              tooltip: EmergencyText.deleteContact,
                              icon: const Icon(Icons.delete_outline),
                              onPressed: _controller.busy
                                  ? null
                                  : () => _delete(contact),
                            ),
                        ],
                      ),
                    ),
                  ),
              const SizedBox(height: 16),
              const Text(EmergencyText.noPhoneSync),
              const SizedBox(height: 8),
              _offlineSection(),
            ],
          ],
        );
      },
    ),
  );

  static String? _lines(List<String> items) =>
      items.isEmpty ? null : items.join('\n');
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    // Wrap, not Row: at large font sizes the action moves to its own line
    // instead of squeezing the title.
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        ?action,
      ],
    ),
  );
}

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    subtitle: Text(value ?? EmergencyText.notRecorded),
  );
}

/// Full screen rather than a dialog: several multi-line fields, and a failed
/// save must leave everything that was typed in place.
class EmergencyInformationEditor extends StatefulWidget {
  const EmergencyInformationEditor({required this.controller, super.key});

  final EmergencyController controller;

  @override
  State<EmergencyInformationEditor> createState() =>
      _EmergencyInformationEditorState();
}

class _EmergencyInformationEditorState
    extends State<EmergencyInformationEditor> {
  final _form = GlobalKey<FormState>();
  late final EmergencyInformation? _current =
      widget.controller.snapshot?.information;
  late final _breaker = TextEditingController(
    text: _current?.mainBreakerLocation ?? '',
  );
  late final _water = TextEditingController(
    text: _current?.waterShutoffLocation ?? '',
  );
  late final _extinguishers = TextEditingController(
    text: (_current?.extinguisherLocations ?? const []).join('\n'),
  );
  late final _smoke = TextEditingController(
    text: (_current?.smokeAlarmLocations ?? const []).join('\n'),
  );
  late final _instructions = TextEditingController(
    text: _current?.instructions ?? '',
  );

  /// An error left on the controller by the previous screen is not this form's.
  bool _attempted = false;

  @override
  void dispose() {
    _breaker.dispose();
    _water.dispose();
    _extinguishers.dispose();
    _smoke.dispose();
    _instructions.dispose();
    super.dispose();
  }

  static String? _optional(String text) =>
      text.trim().isEmpty ? null : text.trim();

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _attempted = true);
    final saved = await widget.controller.saveInformation(
      EmergencyDraft(
        mainBreakerLocation: _optional(_breaker.text),
        waterShutoffLocation: _optional(_water.text),
        extinguisherLocations: parseLocations(
          _extinguishers.text,
          max: maxExtinguisherLocations,
        )!,
        smokeAlarmLocations: parseLocations(
          _smoke.text,
          max: maxSmokeAlarmLocations,
        )!,
        instructions: _optional(_instructions.text),
        // Kept as it is. A link this user cannot see is also left untouched by
        // the server, so a member's save never drops the owner's policy.
        insuranceDocumentId: _current?.insuranceDocumentId,
      ),
    );
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(EmergencyText.editInformation)),
    body: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              key: const Key('emergency-main-breaker'),
              controller: _breaker,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: EmergencyText.mainBreaker,
                hintText: EmergencyText.mainBreakerHint,
              ),
            ),
            TextFormField(
              key: const Key('emergency-water-shutoff'),
              controller: _water,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: EmergencyText.waterShutoff,
              ),
            ),
            TextFormField(
              key: const Key('emergency-extinguishers'),
              controller: _extinguishers,
              minLines: 2,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: EmergencyText.extinguishers,
                helperText: EmergencyText.extinguishersHelper,
                helperMaxLines: 3,
              ),
              validator: (value) =>
                  parseLocations(value ?? '', max: maxExtinguisherLocations) ==
                      null
                  ? EmergencyText.locationsInvalid
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('emergency-smoke-alarms'),
              controller: _smoke,
              minLines: 2,
              maxLines: 6,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: EmergencyText.smokeAlarms,
                helperText: EmergencyText.smokeAlarmsHelper,
                helperMaxLines: 3,
              ),
              validator: (value) =>
                  parseLocations(value ?? '', max: maxSmokeAlarmLocations) ==
                      null
                  ? EmergencyText.locationsInvalid
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('emergency-instructions'),
              controller: _instructions,
              minLines: 3,
              maxLines: 8,
              maxLength: 2000,
              keyboardType: TextInputType.multiline,
              decoration: const InputDecoration(
                labelText: EmergencyText.instructions,
              ),
            ),
            const Text(EmergencyText.insuranceKeptNote),
            // The outcome sits next to the button that produced it.
            if (_attempted && widget.controller.error != null) ...[
              const SizedBox(height: 12),
              AppMessage(text: widget.controller.error!),
            ],
            const SizedBox(height: 16),
            FilledButton(
              key: const Key('emergency-save-information'),
              onPressed: widget.controller.busy ? null : _save,
              child: const Text(AppText.save),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ContactDialog extends StatefulWidget {
  const _ContactDialog({
    required this.controller,
    required this.nextSortOrder,
    this.existing,
  });

  final EmergencyController controller;
  final EmergencyContact? existing;
  final int nextSortOrder;

  @override
  State<_ContactDialog> createState() => _ContactDialogState();
}

class _ContactDialogState extends State<_ContactDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name ?? '');
  late final _phone = TextEditingController(text: widget.existing?.phone ?? '');
  late EmergencyContactKind _kind = switch (widget.existing?.kind) {
    null => EmergencyContactKind.family,
    EmergencyContactKind.unknown => EmergencyContactKind.other,
    final kind => kind,
  };
  bool _attempted = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _attempted = true);
    final saved = await widget.controller.saveContact(
      name: _name.text,
      phone: _phone.text,
      kind: _kind,
      sortOrder: widget.existing?.sortOrder ?? widget.nextSortOrder,
      existing: widget.existing,
    );
    // Stays open on failure, so nothing typed is lost.
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? EmergencyText.addContact
          : EmergencyText.editContact,
    ),
    content: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                key: const Key('emergency-contact-name'),
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(
                  labelText: EmergencyText.contactName,
                ),
                validator: (value) => (value ?? '').trim().isEmpty
                    ? EmergencyText.contactNameRequired
                    : null,
              ),
              TextFormField(
                key: const Key('emergency-contact-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(
                  labelText: EmergencyText.contactPhone,
                  helperText: EmergencyText.contactPhoneHelper,
                  helperMaxLines: 3,
                ),
                validator: (value) => normalizePhone(value ?? '') == null
                    ? EmergencyText.contactPhoneInvalid
                    : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<EmergencyContactKind>(
                key: const Key('emergency-contact-kind'),
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: EmergencyText.contactKind,
                ),
                items: [
                  for (final kind in EmergencyContactKind.values)
                    if (kind != EmergencyContactKind.unknown)
                      DropdownMenuItem(
                        value: kind,
                        child: Text(emergencyKindLabel(kind)),
                      ),
                ],
                onChanged: (value) => setState(() => _kind = value ?? _kind),
              ),
              if (_attempted && widget.controller.error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(widget.controller.error!),
                ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('emergency-contact-submit'),
        onPressed: _submit,
        child: const Text(AppText.save),
      ),
    ],
  );
}
