import 'dart:typed_data';

import 'document_file.dart';

/// Content stays in memory; callers cancel reads when the viewer is hidden.
class DocumentContent {
  const DocumentContent(this.bytes, this.mime);
  final Uint8List bytes;
  final DocumentMime mime;
}

class DocumentRead {
  const DocumentRead({required this.result, required this.cancel});
  final Future<DocumentContent> result;
  final void Function() cancel;
}

abstract interface class DocumentContentRepository {
  Stream<void> get accessChanges;
  DocumentRead open(String documentId);
}
