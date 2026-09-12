import 'document.dart';

/// Port for private documents.
///
/// Bytes are out of scope here: content travels only through the server gateway,
/// which re-checks access on every request and never hands out a link. This app
/// slice manages the records and their links; capturing and viewing files needs
/// a picker and a viewer that are not admitted yet (docs/PHASE_4C_REVIEW.md).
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
