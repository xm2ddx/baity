import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../app/widgets/app_states.dart';
import '../../../l10n/document_text.dart';
import '../domain/document_file.dart';

/// Removed by the parent on session change or backgrounding. Each mount gets
/// its own document reference; no file paths or remote URLs reach PDFium.
class PdfDocumentPreview extends StatefulWidget {
  const PdfDocumentPreview({
    required this.bytes,
    required this.onReload,
    super.key,
  });
  final Uint8List bytes;
  final VoidCallback onReload;

  @override
  State<PdfDocumentPreview> createState() => _PdfDocumentPreviewState();
}

class _PdfDocumentPreviewState extends State<PdfDocumentPreview> {
  static int _nextPreview = 0;
  final _controller = PdfViewerController();
  late final _document = PdfDocumentRefData(
    widget.bytes,
    sourceName: 'memory:private-preview-${_nextPreview++}',
    // Override the native 1 MiB threshold for every accepted PDF.
    maxSizeToCacheOnMemory: maxPdfBytes,
    useProgressiveLoading: false,
  );
  int _page = 1;
  int _pageCount = 0;
  bool _moving = false;

  void _updatePage(int? page) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.isReady) return;
      setState(() {
        _pageCount = _controller.pageCount;
        _page = (page ?? _controller.pageNumber ?? 1).clamp(
          1,
          _pageCount == 0 ? 1 : _pageCount,
        );
      });
    });
  }

  Future<void> _move(int page) async {
    if (_moving || !_controller.isReady || page < 1 || page > _pageCount) {
      return;
    }
    setState(() => _moving = true);
    try {
      await _controller.goToPage(pageNumber: page);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(DocumentText.previewFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (_pageCount > 0)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.center,
            children: [
              IconButton(
                key: const Key('pdf-previous'),
                tooltip: DocumentText.previousPage,
                onPressed: _moving || _page <= 1
                    ? null
                    : () => _move(_page - 1),
                icon: const Icon(Icons.navigate_before),
              ),
              Text(
                DocumentText.pdfPage(_page, _pageCount),
                key: const Key('pdf-page-count'),
              ),
              IconButton(
                key: const Key('pdf-next'),
                tooltip: DocumentText.nextPage,
                onPressed: _moving || _page >= _pageCount
                    ? null
                    : () => _move(_page + 1),
                icon: const Icon(Icons.navigate_next),
              ),
            ],
          ),
        ),
      Expanded(
        child: PdfViewer(
          _document,
          controller: _controller,
          params: PdfViewerParams(
            backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
            maxImageBytesCachedOnMemory: 32 * 1024 * 1024,
            textSelectionParams: const PdfTextSelectionParams(enabled: false),
            // No link handler, external viewer, editing controls or clipboard.
            onViewerReady: (_, _) => _updatePage(1),
            onPageChanged: _updatePage,
            loadingBannerBuilder: (_, _, _) => const AppBusy(),
            errorBannerBuilder: (_, _, _, _) => Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      DocumentText.pdfOpenFailed,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    OutlinedButton(
                      onPressed: widget.onReload,
                      child: const Text(DocumentText.reloadPreview),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
