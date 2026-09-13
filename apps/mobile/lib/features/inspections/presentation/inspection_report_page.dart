import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/document_text.dart';
import '../../../l10n/inspection_text.dart';
import '../../assets/domain/asset.dart';
import '../../assets/domain/asset_repository.dart';
import '../../documents/domain/document.dart';
import '../../documents/domain/document_file.dart';
import '../../documents/domain/document_picker.dart';
import '../../documents/presentation/document_upload_controller.dart';
import '../../documents/presentation/document_viewer_page.dart';
import '../domain/inspection.dart';
import 'inspection_controllers.dart';
import 'inspection_labels.dart';
import 'inspection_export_page.dart';

/// Where an outcome is shown: next to whatever produced it, never at the top
/// of a long page the user has scrolled away from.
enum _Anchor { load, details, actions, dialog }

class InspectionReportPage extends StatefulWidget {
  const InspectionReportPage({
    required this.scope,
    required this.reportId,
    super.key,
  });

  final HomeScope scope;
  final String reportId;

  @override
  State<InspectionReportPage> createState() => _InspectionReportPageState();
}

class _InspectionReportPageState extends State<InspectionReportPage> {
  late final InspectionReportController _controller =
      InspectionReportController(
        repository: widget.scope.inspections,
        home: widget.scope.home,
        reportId: widget.reportId,
      );
  final _electricity = TextEditingController();
  final _water = TextEditingController();
  final _keys = TextEditingController();
  final _remotes = TextEditingController();
  final _notes = TextEditingController();

  /// The report revision whose values are in the fields, so a reload does not
  /// overwrite what the user is typing unless the stored values changed.
  String? _filledFor;
  _Anchor _anchor = _Anchor.load;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_fill);
    _controller.load();
  }

  @override
  void dispose() {
    _controller.removeListener(_fill);
    _controller.dispose();
    _electricity.dispose();
    _water.dispose();
    _keys.dispose();
    _remotes.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _fill() {
    final report = _controller.report;
    if (report == null) return;
    final stamp = '${report.id}:${report.revision}';
    if (_filledFor == stamp) return;
    _filledFor = stamp;
    _electricity.text = displayReading(report.electricityKwh) ?? '';
    _water.text = displayReading(report.waterM3) ?? '';
    _keys.text = report.keysCount?.toString() ?? '';
    _remotes.text = report.remotesCount?.toString() ?? '';
    _notes.text = report.notes ?? '';
  }

  Future<void> _saveDetails() {
    setState(() => _anchor = _Anchor.details);
    return _controller.saveDetails(
      electricity: _electricity.text,
      water: _water.text,
      keys: _keys.text,
      remotes: _remotes.text,
      notes: _notes.text,
    );
  }

  Future<void> _editItem(InspectionItem item) {
    setState(() => _anchor = _Anchor.dialog);
    return showDialog<void>(
      context: context,
      builder: (_) => _ConditionDialog(controller: _controller, item: item),
    );
  }

  Future<void> _addPhoto(InspectionItem item) {
    setState(() => _anchor = _Anchor.dialog);
    return showDialog<void>(
      context: context,
      builder: (_) => _PhotoDialog(
        scope: widget.scope,
        controller: _controller,
        item: item,
      ),
    );
  }

  Future<void> _removePhoto(InspectionMedia media) {
    setState(() => _anchor = _Anchor.actions);
    return _controller.removePhoto(media);
  }

  Future<void> _addRoom() {
    final report = _controller.report;
    if (report == null) return Future.value();
    setState(() => _anchor = _Anchor.dialog);
    return showDialog<void>(
      context: context,
      builder: (_) => _AddRoomDialog(
        controller: _controller,
        assets: widget.scope.assets,
        homeId: widget.scope.home.id,
        included: {
          for (final item in report.items)
            if (item.roomId != null) item.roomId!,
        },
      ),
    );
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String confirm,
    required Key key,
  }) async =>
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
              key: key,
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(confirm),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _finalize() async {
    final report = _controller.report;
    if (report == null) return;
    setState(() => _anchor = _Anchor.actions);
    final confirmed = await _confirm(
      title: InspectionText.finalizeTitle,
      body: InspectionText.finalizeWarning(report.notInspectedCount),
      confirm: InspectionText.finalize,
      key: const Key('inspection-confirm-finalize'),
    );
    if (confirmed) await _controller.finalize();
  }

  Future<void> _correct() async {
    setState(() => _anchor = _Anchor.actions);
    final id = await _controller.startCorrection();
    if (id == null || !mounted) return;
    await Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(
        builder: (_) => InspectionReportPage(scope: widget.scope, reportId: id),
      ),
    );
  }

  Future<void> _delete() async {
    setState(() => _anchor = _Anchor.actions);
    final confirmed = await _confirm(
      title: InspectionText.deleteDraftTitle,
      body: InspectionText.deleteDraftWarning,
      confirm: InspectionText.deleteDraft,
      key: const Key('inspection-confirm-delete'),
    );
    if (confirmed && await _controller.deleteDraft() && mounted) {
      Navigator.of(context).pop();
    }
  }

  static String? _withUnit(String? value, String unit) =>
      value == null ? null : '$value $unit';

  static String _itemTitle(String roomName, String? assetName) =>
      assetName == null ? roomName : '$roomName · $assetName';

  Widget _outcome(_Anchor anchor) =>
      _anchor == anchor && _controller.error != null
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: AppMessage(
            text: _controller.error!,
            onRetry: anchor == _Anchor.load ? _controller.load : null,
          ),
        )
      : const SizedBox.shrink();

  Widget _itemCard(InspectionReport report, InspectionItem item, bool busy) =>
      Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListTile(
              key: Key('inspection-item-${item.id}'),
              title: Text(_itemTitle(item.roomName, item.assetName)),
              subtitle: Text(
                [
                  conditionLabel(item.condition),
                  if ((item.notes ?? '').isNotEmpty) item.notes!,
                ].join('\n'),
              ),
              trailing: report.canEdit
                  ? IconButton(
                      key: Key('inspection-edit-item-${item.id}'),
                      tooltip: InspectionText.editItem,
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: busy ? null : () => _editItem(item),
                    )
                  : null,
            ),
            for (final media in item.media)
              ListTile(
                key: Key('inspection-photo-${media.id}'),
                dense: true,
                leading: const Icon(Icons.photo_outlined),
                title: Text(
                  media.readable
                      ? (media.title ?? InspectionText.photo)
                      : InspectionText.photoRestricted,
                ),
                subtitle: Text(photoStateLabel(media.state)),
                onTap:
                    media.readable &&
                        media.state.isUsable &&
                        widget.scope.documentContent != null
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DocumentViewerPage(
                            repository: widget.scope.documentContent!,
                            documentId: media.documentId,
                            title: media.title ?? InspectionText.photo,
                          ),
                        ),
                      )
                    : null,
                trailing: report.canEdit
                    ? IconButton(
                        key: Key('inspection-remove-photo-${media.id}'),
                        tooltip: InspectionText.removePhoto,
                        icon: const Icon(Icons.close),
                        onPressed: busy ? null : () => _removePhoto(media),
                      )
                    : null,
              ),
            if (report.canEdit)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  key: Key('inspection-add-photo-${item.id}'),
                  onPressed: busy ? null : () => _addPhoto(item),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text(InspectionText.addPhoto),
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _controller,
    builder: (context, _) {
      final report = _controller.report;
      final busy = _controller.busy;
      return Scaffold(
        appBar: AppBar(
          title: Text(
            report == null
                ? InspectionText.title
                : inspectionKindLabel(report.kind),
          ),
          actions: [
            // Scanning happens on the server: a photo turns ready later.
            IconButton(
              key: const Key('inspection-refresh'),
              tooltip: InspectionText.refresh,
              icon: const Icon(Icons.refresh),
              onPressed: busy
                  ? null
                  : () {
                      setState(() => _anchor = _Anchor.load);
                      _controller.load();
                    },
            ),
          ],
        ),
        body: busy && !_controller.loaded
            ? const AppBusy()
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  if (!_controller.loaded || _anchor == _Anchor.load)
                    _outcome(_Anchor.load),
                  if (_controller.loaded && _controller.denied)
                    const AppMessage(text: InspectionText.notAvailable)
                  else if (report != null) ...[
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              inspectionStateLabel(report.state),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              InspectionText.startedOn(
                                inspectionDate(context, report.createdAt),
                              ),
                            ),
                            if (report.finalizedAt != null)
                              Text(
                                InspectionText.finalizedAt(
                                  inspectionDateTime(
                                    context,
                                    report.finalizedAt!,
                                  ),
                                ),
                                key: const Key('inspection-finalized-at'),
                              ),
                            if (report.correctsReportId != null) ...[
                              const SizedBox(height: 8),
                              const Text(InspectionText.correctionNotice),
                            ],
                            const SizedBox(height: 8),
                            const Text(InspectionText.documentaryNotice),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    _SectionTitle(InspectionText.readings),
                    if (report.canEdit) ...[
                      TextField(
                        key: const Key('inspection-electricity'),
                        controller: _electricity,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: InspectionText.electricity,
                          helperText: InspectionText.readingHelper,
                          suffixText: 'kWh',
                        ),
                      ),
                      TextField(
                        key: const Key('inspection-water'),
                        controller: _water,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: InspectionText.water,
                          helperText: InspectionText.readingHelper,
                          suffixText: 'm³',
                        ),
                      ),
                      TextField(
                        key: const Key('inspection-keys'),
                        controller: _keys,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: InspectionText.keysCount,
                        ),
                      ),
                      TextField(
                        key: const Key('inspection-remotes'),
                        controller: _remotes,
                        keyboardType: TextInputType.number,
                        textDirection: TextDirection.ltr,
                        decoration: const InputDecoration(
                          labelText: InspectionText.remotesCount,
                        ),
                      ),
                      TextField(
                        key: const Key('inspection-notes'),
                        controller: _notes,
                        minLines: 2,
                        maxLines: 6,
                        maxLength: 4000,
                        decoration: const InputDecoration(
                          labelText: InspectionText.notes,
                        ),
                      ),
                      _outcome(_Anchor.details),
                      OutlinedButton(
                        key: const Key('inspection-save-details'),
                        onPressed: busy ? null : _saveDetails,
                        child: const Text(InspectionText.saveDetails),
                      ),
                    ] else
                      Card(
                        child: Column(
                          children: [
                            _Fact(
                              InspectionText.electricity,
                              _withUnit(
                                displayReading(report.electricityKwh),
                                'kWh',
                              ),
                            ),
                            _Fact(
                              InspectionText.water,
                              _withUnit(displayReading(report.waterM3), 'm³'),
                            ),
                            _Fact(
                              InspectionText.keysCount,
                              report.keysCount?.toString(),
                            ),
                            _Fact(
                              InspectionText.remotesCount,
                              report.remotesCount?.toString(),
                            ),
                            _Fact(InspectionText.notes, report.notes),
                          ],
                        ),
                      ),
                    const SizedBox(height: 24),
                    _SectionTitle(InspectionText.items),
                    if (report.canEdit)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(InspectionText.photosNote),
                      ),
                    if (report.items.isEmpty)
                      const Text(InspectionText.noItems)
                    else
                      for (final item in report.items)
                        _itemCard(report, item, busy),
                    if (report.canEdit)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          key: const Key('inspection-add-room'),
                          onPressed: busy ? null : _addRoom,
                          icon: const Icon(Icons.add),
                          label: const Text(InspectionText.addRoom),
                        ),
                      ),
                    if (_controller.compared != null) ...[
                      const SizedBox(height: 24),
                      _SectionTitle(InspectionText.comparison),
                      const Text(InspectionText.comparisonNotice),
                      for (final row in compareInspections(
                        _controller.compared!,
                        report,
                      ))
                        ListTile(
                          title: Text(_itemTitle(row.roomName, row.assetName)),
                          subtitle: Text(
                            InspectionText.comparisonLine(
                              before: row.before == null
                                  ? InspectionText.notInReport
                                  : conditionLabel(row.before!),
                              after: row.after == null
                                  ? InspectionText.notInReport
                                  : conditionLabel(row.after!),
                              changed: row.changed,
                            ),
                          ),
                        ),
                    ] else if (_controller.comparedUnavailable) ...[
                      const SizedBox(height: 16),
                      const Text(InspectionText.comparisonUnavailable),
                    ],
                    const SizedBox(height: 24),
                    _outcome(_Anchor.actions),
                    if (report.canEdit) ...[
                      FilledButton(
                        key: const Key('inspection-finalize'),
                        onPressed: busy ? null : _finalize,
                        child: const Text(InspectionText.finalize),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        key: const Key('inspection-delete-draft'),
                        onPressed: busy ? null : _delete,
                        child: const Text(InspectionText.deleteDraft),
                      ),
                    ],
                    if (report.canCorrect)
                      OutlinedButton(
                        key: const Key('inspection-correct'),
                        onPressed: busy ? null : _correct,
                        child: const Text(InspectionText.startCorrection),
                      ),
                    if (report.state == InspectionState.finalized &&
                        widget.scope.inspectionExports != null &&
                        widget.scope.exportSaver != null)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('تصدير نسخة PDF أو JSON'),
                        onPressed: busy
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => InspectionExportPage(
                                    homeId: widget.scope.home.id,
                                    report: report,
                                    repository: widget.scope.inspectionExports!,
                                    saver: widget.scope.exportSaver!,
                                    pdfRenderer: widget.scope.inspectionPdf,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ],
              ),
      );
    },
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

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value);

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(label),
    subtitle: Text(value ?? InspectionText.notRecorded),
  );
}

class _ConditionDialog extends StatefulWidget {
  const _ConditionDialog({required this.controller, required this.item});

  final InspectionReportController controller;
  final InspectionItem item;

  @override
  State<_ConditionDialog> createState() => _ConditionDialogState();
}

class _ConditionDialogState extends State<_ConditionDialog> {
  late ItemCondition _condition = widget.item.condition == ItemCondition.unknown
      ? ItemCondition.notInspected
      : widget.item.condition;
  late final _notes = TextEditingController(text: widget.item.notes ?? '');
  bool _attempted = false;

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _attempted = true);
    final saved = await widget.controller.setCondition(
      widget.item,
      _condition,
      _notes.text,
    );
    // Stays open on failure, so the choice and the notes are not lost.
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.item.assetName == null
          ? widget.item.roomName
          : '${widget.item.roomName} · ${widget.item.assetName}',
    ),
    content: ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<ItemCondition>(
              key: const Key('inspection-condition'),
              initialValue: _condition,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: InspectionText.condition,
              ),
              items: [
                for (final condition in ItemCondition.values)
                  if (condition != ItemCondition.unknown)
                    DropdownMenuItem(
                      value: condition,
                      child: Text(conditionLabel(condition)),
                    ),
              ],
              onChanged: (value) =>
                  setState(() => _condition = value ?? _condition),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('inspection-item-notes'),
              controller: _notes,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              decoration: const InputDecoration(
                labelText: InspectionText.itemNotes,
              ),
            ),
            if (_attempted && widget.controller.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(widget.controller.error!),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
      FilledButton(
        key: const Key('inspection-save-item'),
        onPressed: _save,
        child: const Text(AppText.save),
      ),
    ],
  );
}

/// Uploads a photo through the documents path (type check, location removal,
/// consent, gateway hash) and then attaches it to one item.
///
/// The two steps fail separately: once the photo is uploaded, a failed attach
/// retries the attach only, so the same photo is never uploaded twice.
class _PhotoDialog extends StatefulWidget {
  const _PhotoDialog({
    required this.scope,
    required this.controller,
    required this.item,
  });

  final HomeScope scope;
  final InspectionReportController controller;
  final InspectionItem item;

  @override
  State<_PhotoDialog> createState() => _PhotoDialogState();
}

class _PhotoDialogState extends State<_PhotoDialog> {
  late final DocumentUploadController _upload = DocumentUploadController(
    repository: widget.scope.documents,
    picker: widget.scope.documentPicker,
    home: widget.scope.home,
  );
  bool _consent = false;
  bool _attachAttempted = false;

  @override
  void dispose() {
    _upload.dispose();
    super.dispose();
  }

  static String _problemText(DocumentProblem problem) => switch (problem) {
    DocumentProblem.empty => DocumentText.problemEmpty,
    DocumentProblem.unsupportedType => DocumentText.problemUnsupported,
    DocumentProblem.tooLarge => DocumentText.problemTooLarge,
    DocumentProblem.damaged => DocumentText.problemDamaged,
  };

  Future<void> _submit() async {
    var documentId = _upload.uploadedDocumentId;
    if (documentId == null) {
      final uploaded = await _upload.upload(
        title: inspectionPhotoTitle(
          widget.item.roomName,
          InspectionText.photoTitleSuffix,
        ),
        kind: DocumentKind.inspectionReport,
        consent: _consent,
      );
      documentId = _upload.uploadedDocumentId;
      if (!uploaded || documentId == null || !mounted) return;
    }
    setState(() => _attachAttempted = true);
    final attached = await widget.controller.attachPhoto(
      widget.item,
      documentId,
    );
    if (attached && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_upload, widget.controller]),
    builder: (context, _) {
      final uploadedId = _upload.uploadedDocumentId;
      final file = _upload.file;
      final busy = _upload.busy || widget.controller.busy;
      final attachError = _attachAttempted && widget.controller.error != null;
      return AlertDialog(
        title: Text('${InspectionText.addPhoto} · ${widget.item.roomName}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (uploadedId == null) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      key: const Key('inspection-photo-camera'),
                      onPressed: busy
                          ? null
                          : () => _upload.choose(PickSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined),
                      label: const Text(InspectionText.photoCamera),
                    ),
                    OutlinedButton.icon(
                      key: const Key('inspection-photo-gallery'),
                      onPressed: busy
                          ? null
                          : () => _upload.choose(PickSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text(InspectionText.photoGallery),
                    ),
                  ],
                ),
                if (_upload.problem != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_problemText(_upload.problem!)),
                  ),
                if (file != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    file.metadataCleared
                        ? DocumentText.imageMetadataCleared
                        : DocumentText.pdfAsIs,
                  ),
                  CheckboxListTile(
                    key: const Key('inspection-photo-consent'),
                    value: _consent,
                    onChanged: busy
                        ? null
                        : (value) => setState(() => _consent = value ?? false),
                    title: const Text(DocumentText.consent),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
                if (_upload.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_upload.error!),
                  ),
              ] else if (attachError) ...[
                const Text(InspectionText.photoUploadedNotAttached),
                const SizedBox(height: 8),
                Text(widget.controller.error!),
              ],
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: LinearProgressIndicator(),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text(AppText.cancel),
          ),
          if (!_upload.outcomeUnknown && (file != null || uploadedId != null))
            FilledButton(
              key: const Key('inspection-photo-submit'),
              onPressed: busy ? null : _submit,
              child: Text(
                uploadedId == null
                    ? InspectionText.uploadPhoto
                    : InspectionText.retryAttach,
              ),
            ),
        ],
      );
    },
  );
}

class _AddRoomDialog extends StatefulWidget {
  const _AddRoomDialog({
    required this.controller,
    required this.assets,
    required this.homeId,
    required this.included,
  });

  final InspectionReportController controller;
  final AssetRepository assets;
  final String homeId;
  final Set<String> included;

  @override
  State<_AddRoomDialog> createState() => _AddRoomDialogState();
}

class _AddRoomDialogState extends State<_AddRoomDialog> {
  late final Future<List<Room>> _rooms = widget.assets.rooms(widget.homeId);
  bool _attempted = false;

  Future<void> _add(Room room) async {
    setState(() => _attempted = true);
    final added = await widget.controller.addRoom(room.id);
    if (added && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(InspectionText.addRoomTitle),
    content: FutureBuilder<List<Room>>(
      future: _rooms,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 80,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError) {
          return const Text(InspectionText.roomsUnavailable);
        }
        final available = [
          for (final room in snapshot.data ?? const <Room>[])
            if (!widget.included.contains(room.id)) room,
        ];
        if (available.isEmpty) {
          return const Text(InspectionText.allRoomsIncluded);
        }
        return ListenableBuilder(
          listenable: widget.controller,
          builder: (context, _) => SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final room in available)
                  ListTile(
                    key: Key('inspection-add-room-${room.id}'),
                    title: Text(room.name),
                    onTap: widget.controller.busy ? null : () => _add(room),
                  ),
                if (_attempted && widget.controller.error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(widget.controller.error!),
                  ),
              ],
            ),
          ),
        );
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
    ],
  );
}
