import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../app/widgets/app_states.dart';
import '../../../core/failure.dart';
import '../../../l10n/document_text.dart';
import '../domain/document_content.dart';
import '../domain/document_file.dart';
import 'pdf_document_preview.dart';

class DocumentViewerPage extends StatefulWidget {
  const DocumentViewerPage({
    required this.repository,
    required this.documentId,
    required this.title,
    super.key,
  });
  final DocumentContentRepository repository;
  final String documentId;
  final String title;

  @override
  State<DocumentViewerPage> createState() => _DocumentViewerPageState();
}

class _DocumentViewerPageState extends State<DocumentViewerPage>
    with WidgetsBindingObserver {
  DocumentRead? _read;
  StreamSubscription<void>? _access;
  ui.Image? _image;
  Uint8List? _pdf;
  int _generation = 0;
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _access = widget.repository.accessChanges.listen((_) => _hide());
    _load();
  }

  void _clear() {
    _generation++;
    _read?.cancel();
    _read = null;
    _image?.dispose();
    _image = null;
    _pdf = null;
  }

  void _hide() {
    if (!mounted) return;
    setState(() {
      _clear();
      _busy = false;
      _message = DocumentText.previewHidden;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _hide();
  }

  Future<void> _load() async {
    _clear();
    final generation = _generation;
    setState(() {
      _busy = true;
      _message = null;
    });
    ui.Image? decoded;
    try {
      _read = widget.repository.open(widget.documentId);
      final content = await _read!.result;
      if (!mounted || generation != _generation) return;
      if (content.mime == DocumentMime.pdf) {
        setState(() => _pdf = content.bytes);
        return;
      }
      final buffer = await ui.ImmutableBuffer.fromUint8List(content.bytes);
      try {
        final descriptor = await ui.ImageDescriptor.encoded(buffer);
        try {
          if (descriptor.width * descriptor.height > 40000000) {
            throw const AppFailure(FailureCode.unavailable);
          }
          final scale = math.min(
            1.0,
            2048 / math.max(descriptor.width, descriptor.height),
          );
          final codec = await descriptor.instantiateCodec(
            targetWidth: math.max(1, (descriptor.width * scale).round()),
            targetHeight: math.max(1, (descriptor.height * scale).round()),
          );
          try {
            decoded = (await codec.getNextFrame()).image;
          } finally {
            codec.dispose();
          }
        } finally {
          descriptor.dispose();
        }
      } finally {
        buffer.dispose();
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _image = decoded;
        decoded = null;
      });
    } catch (error) {
      if (!mounted || generation != _generation) return;
      setState(
        () => _message = error is AppFailure && error.code == FailureCode.denied
            ? DocumentText.previewDenied
            : DocumentText.previewFailed,
      );
    } finally {
      decoded?.dispose();
      if (mounted && generation == _generation) {
        _read = null;
        setState(() => _busy = false);
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _access?.cancel();
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title)),
    body: _busy
        ? const AppBusy()
        : _pdf != null
        ? PdfDocumentPreview(
            key: ValueKey(_generation),
            bytes: _pdf!,
            onReload: _load,
          )
        : _image != null
        ? Column(
            children: [
              const Padding(
                padding: EdgeInsets.all(12),
                child: Text(DocumentText.previewHint),
              ),
              Expanded(
                child: SizedBox.expand(
                  child: InteractiveViewer(
                    key: ValueKey(_generation),
                    minScale: 1,
                    maxScale: 5,
                    child: Semantics(
                      label: widget.title,
                      image: true,
                      child: RawImage(image: _image, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
            ],
          )
        : Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _message ?? DocumentText.previewFailed,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton(
                    onPressed: _load,
                    child: const Text(DocumentText.reloadPreview),
                  ),
                ],
              ),
            ),
          ),
  );
}
