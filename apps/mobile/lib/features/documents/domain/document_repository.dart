import 'dart:typed_data';

import 'document.dart';
import 'document_file.dart';

/// Port for private documents.
///
/// Content travels only through the server gateway, which hashes what it
/// receives itself and re-checks access on every request; no link is ever handed
/// out. Native content reads use the separate DocumentContentRepository port.
abstract interface class DocumentRepository {
  /// Whether the operator has enabled document intake at all. Disabled is a
  /// distinct answer from "no documents", and the two are never merged (§43).
  Future<bool> intakeEnabled();

  Future<List<Document>> list(String homeId);

  Future<List<Document>> listForAsset(String homeId, String assetId);

  Future<void> linkToAsset(String homeId, String documentId, String assetId);

  Future<void> unlinkFromAsset(
    String homeId,
    String documentId,
    String assetId,
  );

  Future<void> delete(String homeId, Document document);

  /// Reserves an upload and returns its intent. [key] makes a retry return the
  /// same intent instead of reserving a second document.
  Future<String> requestUpload(
    String homeId, {
    required String title,
    required DocumentKind kind,
    required PreparedDocument file,
    required String key,
  });

  /// Sends the bytes under [intent] and returns the document's id, which is
  /// now being scanned. Throws [UploadOutcomeUnknown] when no usable answer
  /// arrived, so the caller never reports a guess as a result.
  Future<String> uploadContent(String intent, Uint8List bytes);
}

/// Provenance sources derived from documents. Separated from [DocumentRepository]
/// only by concern; the same adapter implements both.
abstract interface class EvidenceRepository {
  Future<List<EvidenceSource>> evidenceSources(String homeId);

  /// Returns the source id. [key] makes a retry return the first source rather
  /// than creating a second one for the same document.
  Future<String> createEvidenceSource(
    String homeId,
    String documentId,
    String? locator,
    String key,
  );
}
