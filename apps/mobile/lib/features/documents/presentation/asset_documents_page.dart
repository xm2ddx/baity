import 'package:flutter/material.dart';

import '../../../app/home_scope.dart';
import '../../../app/widgets/app_states.dart';
import '../../../l10n/app_text.dart';
import '../../../l10n/document_text.dart';
import '../domain/document.dart';
import 'asset_documents_controller.dart';
import 'document_labels.dart';
import 'document_viewer_page.dart';

/// Documents attached to one asset, with the ability to attach a document the
/// caller can already read. Attaching is not sharing: it never changes who may
/// open the file.
class AssetDocumentsPage extends StatefulWidget {
  const AssetDocumentsPage({
    required this.scope,
    required this.assetId,
    required this.assetName,
    super.key,
  });

  final HomeScope scope;
  final String assetId;
  final String assetName;

  @override
  State<AssetDocumentsPage> createState() => _AssetDocumentsPageState();
}

class _AssetDocumentsPageState extends State<AssetDocumentsPage> {
  late final AssetDocumentsController _controller = AssetDocumentsController(
    repository: widget.scope.documents,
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

  Future<void> _link() async {
    final document = await showDialog<Document>(
      context: context,
      builder: (context) => _LinkDialog(candidates: _controller.candidates),
    );
    if (document == null) return;
    await _controller.link(document);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text(DocumentText.assetDocuments)),
    floatingActionButton: _controller.canLink
        ? FloatingActionButton.extended(
            key: const Key('asset-documents-link'),
            onPressed: _link,
            icon: const Icon(Icons.attach_file),
            label: const Text(DocumentText.link),
          )
        : null,
    body: ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        if (_controller.busy && !_controller.loaded) return const AppBusy();
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          children: [
            Card(
              child: ListTile(
                title: Text(widget.assetName),
                subtitle: const Text(DocumentText.linkHint),
              ),
            ),
            const SizedBox(height: 16),
            if (_controller.error != null) ...[
              AppMessage(text: _controller.error!, onRetry: _controller.load),
              const SizedBox(height: 16),
            ],
            if (_controller.loaded && _controller.linked.isEmpty)
              const AppEmptyState(
                icon: Icons.attachment_outlined,
                title: DocumentText.emptyTitle,
                body: DocumentText.assetEmptyBody,
              )
            else
              for (final document in _controller.linked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(document.title),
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
                        ].join(' · '),
                      ),
                      trailing: _controller.canUnlink
                          ? IconButton(
                              tooltip: DocumentText.unlink,
                              icon: const Icon(Icons.link_off),
                              onPressed: () => _controller.unlink(document),
                            )
                          : null,
                    ),
                  ),
                ),
            if (_controller.loaded && _controller.linked.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text(DocumentText.contentUnavailable),
            ],
          ],
        );
      },
    ),
  );
}

class _LinkDialog extends StatelessWidget {
  const _LinkDialog({required this.candidates});

  final List<Document> candidates;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text(DocumentText.link),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (candidates.isEmpty)
            const Text(DocumentText.noLinkCandidates)
          else
            for (final document in candidates)
              ListTile(
                title: Text(document.title),
                subtitle: Text(documentKindLabel(document.kind)),
                onTap: () => Navigator.of(context).pop(document),
              ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text(AppText.cancel),
      ),
    ],
  );
}
