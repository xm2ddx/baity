import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../app/widgets/section_intro.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/document_text.dart';
import '../domain/document.dart';
import 'document_labels.dart';
import 'document_upload_page.dart';
import 'documents_controller.dart';
import 'document_viewer_page.dart';

/// Private documents of one home, with gateway-backed image previews.
class DocumentsPage extends StatefulWidget {
  const DocumentsPage({required this.scope, super.key});

  final HomeScope scope;

  @override
  State<DocumentsPage> createState() => _DocumentsPageState();
}

class _DocumentsPageState extends State<DocumentsPage> {
  late final DocumentsController _controller = DocumentsController(
    repository: widget.scope.documents,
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

  Future<void> _openUpload() async {
    final uploaded = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => DocumentUploadPage(scope: widget.scope),
      ),
    );
    if (!mounted) return;
    // Reload either way: an unknown outcome may still have produced a document.
    await _controller.load();
    if (uploaded == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(DocumentText.uploadedScanning)),
      );
    }
  }

  Future<void> _delete(Document document) async {
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text(DocumentText.delete),
            content: const Text(DocumentText.deleteWarning),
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
    if (!confirmed) return;
    await _controller.delete(document);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    floatingActionButton: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) =>
          _controller.loaded &&
              _controller.intakeEnabled &&
              _controller.canUpload
          ? FloatingActionButton.extended(
              key: const Key('documents-add'),
              onPressed: _controller.busy ? null : _openUpload,
              icon: const Icon(Icons.add),
              label: const Text(DocumentText.add),
            )
          : const SizedBox.shrink(),
    ),
    appBar: AppBar(
      title: const Text(DocumentText.title),
      actions: [
        IconButton(
          onPressed: _controller.load,
          icon: const Icon(Icons.refresh),
          tooltip: AppText.refresh,
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1008),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
              children: [
                const SectionIntro(
                  title: DocumentText.title,
                  description: DocumentText.overviewIntro,
                  icon: Icons.folder_outlined,
                ),
                if (_controller.error != null) ...[
                  AppMessage(
                    text: _controller.error!,
                    onRetry: _controller.load,
                  ),
                  const SizedBox(height: 16),
                ],
                // Two different reasons, two different messages: switched off by the
                // operator, or switched on but not yet reachable from this app.
                Card(
                  child: ListTile(
                    key: const Key('documents-intake-notice'),
                    leading: Icon(
                      _controller.intakeEnabled
                          ? Icons.info_outline
                          : Icons.cloud_off_outlined,
                    ),
                    title: Text(
                      _controller.intakeEnabled
                          ? DocumentText.uploadHint
                          : DocumentText.intakeDisabledTitle,
                    ),
                    subtitle: _controller.intakeEnabled
                        ? null
                        : const Text(DocumentText.intakeDisabledBody),
                  ),
                ),
                const SizedBox(height: 16),
                if (_controller.loaded && _controller.documents.isEmpty)
                  const AppEmptyState(
                    icon: Icons.folder_off_outlined,
                    title: DocumentText.emptyTitle,
                    body: DocumentText.emptyBody,
                  )
                else
                  for (final document in _controller.documents)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(20),
                          leading: Icon(
                            document.isUsable
                                ? Icons.description_outlined
                                : Icons.hourglass_empty,
                          ),
                          title: Text(
                            document.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          onTap:
                              document.isUsable &&
                                  widget.scope.documentContent != null
                              ? () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => DocumentViewerPage(
                                      repository: widget.scope.documentContent!,
                                      documentId: document.id,
                                      title: document.title,
                                    ),
                                  ),
                                )
                              : null,
                          subtitle: Text(
                            [
                              documentKindLabel(document.kind),
                              documentStateLabel(document.state),
                              documentSizeLabel(document.byteSize),
                            ].join(' · '),
                          ),
                          trailing: _controller.canDelete
                              ? IconButton(
                                  tooltip: DocumentText.delete,
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => _delete(document),
                                )
                              : null,
                        ),
                      ),
                    ),
                if (_controller.documents.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text(DocumentText.contentUnavailable),
                ],
              ],
            ),
          ),
        );
      },
    ),
  );
}
