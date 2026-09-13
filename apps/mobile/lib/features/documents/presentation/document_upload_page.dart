import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/document_text.dart';
import '../domain/document.dart';
import '../domain/document_file.dart';
import '../domain/document_picker.dart';
import 'document_labels.dart';
import 'document_upload_controller.dart';

/// Pops `true` when a document was uploaded and is being scanned.
class DocumentUploadPage extends StatefulWidget {
  const DocumentUploadPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<DocumentUploadPage> createState() => _DocumentUploadPageState();
}

class _DocumentUploadPageState extends State<DocumentUploadPage> {
  late final DocumentUploadController _controller = DocumentUploadController(
    repository: widget.scope.documents,
    picker: widget.scope.documentPicker,
    home: widget.scope.home,
  );
  final _title = TextEditingController();
  DocumentKind _kind = DocumentKind.invoice;
  bool _consent = false;
  String? _prefilledFrom;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_prefillTitle);
  }

  @override
  void dispose() {
    _controller.removeListener(_prefillTitle);
    _controller.dispose();
    _title.dispose();
    super.dispose();
  }

  void _prefillTitle() {
    final name = _controller.fileName;
    if (name == null || name == _prefilledFrom) return;
    _prefilledFrom = name;
    _title.text = suggestedTitle(name);
  }

  Future<void> _upload() async {
    final uploaded = await _controller.upload(
      title: _title.text,
      kind: _kind,
      consent: _consent,
    );
    if (uploaded && mounted) Navigator.of(context).pop(true);
  }

  static String _problemText(DocumentProblem problem) => switch (problem) {
    DocumentProblem.empty => DocumentText.problemEmpty,
    DocumentProblem.unsupportedType => DocumentText.problemUnsupported,
    DocumentProblem.tooLarge => DocumentText.problemTooLarge,
    DocumentProblem.damaged => DocumentText.problemDamaged,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(DocumentText.uploadTitle)),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final file = _controller.file;
        final busy = _controller.busy;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(DocumentText.acceptedTypes),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  key: const Key('upload-pick-camera'),
                  onPressed: busy
                      ? null
                      : () => _controller.choose(PickSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text(DocumentText.pickCamera),
                ),
                OutlinedButton.icon(
                  key: const Key('upload-pick-gallery'),
                  onPressed: busy
                      ? null
                      : () => _controller.choose(PickSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text(DocumentText.pickGallery),
                ),
                OutlinedButton.icon(
                  key: const Key('upload-pick-file'),
                  onPressed: busy
                      ? null
                      : () => _controller.choose(PickSource.files),
                  icon: const Icon(Icons.attach_file),
                  label: const Text(DocumentText.pickFile),
                ),
              ],
            ),
            if (_controller.problem != null) ...[
              const SizedBox(height: 12),
              AppMessage(text: _problemText(_controller.problem!)),
            ],
            if (file == null && _controller.error != null) ...[
              const SizedBox(height: 12),
              AppMessage(text: _controller.error!),
            ],
            if (file != null) ...[
              const SizedBox(height: 16),
              Card(
                child: ListTile(
                  key: const Key('upload-file'),
                  leading: Icon(
                    file.mime == DocumentMime.pdf
                        ? Icons.picture_as_pdf_outlined
                        : Icons.image_outlined,
                  ),
                  title: Text(_controller.fileName ?? ''),
                  subtitle: Text(
                    '${file.mime == DocumentMime.pdf ? 'PDF' : 'صورة'} · '
                    '${documentSizeLabel(file.bytes.length)}\n'
                    '${file.metadataCleared ? DocumentText.imageMetadataCleared : DocumentText.pdfAsIs}',
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('upload-title'),
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(
                  labelText: DocumentText.documentTitle,
                ),
              ),
              DropdownButtonFormField<DocumentKind>(
                key: const Key('upload-kind'),
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: DocumentText.documentKind,
                ),
                items: [
                  for (final kind in DocumentKind.values)
                    if (kind != DocumentKind.unknown)
                      DropdownMenuItem(
                        value: kind,
                        child: Text(documentKindLabel(kind)),
                      ),
                ],
                onChanged: (value) => setState(() => _kind = value ?? _kind),
              ),
              const SizedBox(height: 12),
              CheckboxListTile(
                key: const Key('upload-consent'),
                value: _consent,
                onChanged: busy
                    ? null
                    : (value) => setState(() => _consent = value ?? false),
                title: const Text(DocumentText.consent),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
              ),
              const Text(DocumentText.scanNote),
              // The outcome sits next to the button that produced it.
              if (_controller.error != null) ...[
                const SizedBox(height: 12),
                AppMessage(text: _controller.error!),
              ],
              const SizedBox(height: 16),
              if (_controller.outcomeUnknown)
                OutlinedButton(
                  key: const Key('upload-back'),
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text(DocumentText.backToList),
                )
              else
                FilledButton(
                  key: const Key('upload-submit'),
                  onPressed: busy ? null : _upload,
                  child: Text(
                    busy ? DocumentText.uploading : DocumentText.upload,
                  ),
                ),
              if (busy)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(),
                ),
            ],
          ],
        );
      },
    ),
  );
}
