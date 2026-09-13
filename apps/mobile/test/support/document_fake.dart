import 'dart:typed_data';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:bayti/features/documents/domain/document_repository.dart';

/// In-memory document port. Links are stored the way the server stores them —
/// separately from readability — so a test can prove that attaching a document
/// does not make it readable.
class FakeDocumentRepository implements DocumentRepository, EvidenceRepository {
  final List<Document> documents = [];
  final Map<String, Set<String>> linksByAsset = {};
  final List<String> deleted = [];

  bool intake = false;
  int failuresRemaining = 0;
  Object? failure;
  int listCalls = 0;

  /// Documents the caller may not read, keyed by id: present in [linksByAsset]
  /// but never returned, mirroring `can_read_document`.
  final Set<String> unreadable = {};

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<bool> intakeEnabled() => _maybeFail(() => intake);

  @override
  Future<List<Document>> list(String homeId) => _maybeFail(() {
    listCalls++;
    return List.unmodifiable(
      documents.where((document) => !unreadable.contains(document.id)),
    );
  });

  @override
  Future<List<Document>> listForAsset(String homeId, String assetId) =>
      _maybeFail(() {
        final ids = linksByAsset[assetId] ?? const <String>{};
        return List.unmodifiable(
          documents.where(
            (document) =>
                ids.contains(document.id) && !unreadable.contains(document.id),
          ),
        );
      });

  @override
  Future<void> linkToAsset(String homeId, String documentId, String assetId) =>
      _maybeFail(
        () =>
            linksByAsset.putIfAbsent(assetId, () => <String>{}).add(documentId),
      );

  @override
  Future<void> unlinkFromAsset(
    String homeId,
    String documentId,
    String assetId,
  ) => _maybeFail(() => linksByAsset[assetId]?.remove(documentId));

  @override
  Future<void> delete(String homeId, Document document) => _maybeFail(() {
    deleted.add(document.id);
    documents.removeWhere((candidate) => candidate.id == document.id);
  });

  final uploadRequests =
      <
        ({String title, DocumentKind kind, String mime, int bytes, String key})
      >[];
  final uploadedContent = <({String intent, Uint8List bytes})>[];
  final _intentsByKey = <String, String>{};
  final _titlesByIntent = <String, String>{};
  int requestFailures = 0;

  /// Thrown once by [uploadContent], then cleared.
  Object? uploadFailure;

  @override
  Future<String> requestUpload(
    String homeId, {
    required String title,
    required DocumentKind kind,
    required PreparedDocument file,
    required String key,
  }) async {
    uploadRequests.add((
      title: title,
      kind: kind,
      mime: file.mime.code,
      bytes: file.bytes.length,
      key: key,
    ));
    if (requestFailures > 0) {
      requestFailures--;
      throw const AppFailure(FailureCode.unavailable);
    }
    final intent = _intentsByKey.putIfAbsent(
      key,
      () => 'intent-${_intentsByKey.length + 1}',
    );
    _titlesByIntent[intent] = title;
    return intent;
  }

  @override
  Future<String> uploadContent(String intent, Uint8List bytes) async {
    uploadedContent.add((intent: intent, bytes: bytes));
    final pending = uploadFailure;
    if (pending != null) {
      uploadFailure = null;
      throw pending;
    }
    documents.add(
      fakeDocument(
        'doc-$intent',
        title: _titlesByIntent[intent] ?? intent,
        state: DocumentState.quarantined,
        byteSize: bytes.length,
      ),
    );
    return 'doc-$intent';
  }

  final List<EvidenceSource> evidenceRows = [];
  final List<String> evidenceKeys = [];

  @override
  Future<List<EvidenceSource>> evidenceSources(String homeId) =>
      _maybeFail(() => List.unmodifiable(evidenceRows));

  @override
  Future<String> createEvidenceSource(
    String homeId,
    String documentId,
    String? locator,
    String key,
  ) => _maybeFail(() {
    evidenceKeys.add(key);
    final id = 'source-${evidenceRows.length + 1}';
    evidenceRows.add(
      EvidenceSource(
        id: id,
        documentId: documentId,
        title: documentId,
        locator: locator,
      ),
    );
    return id;
  });
}

Document fakeDocument(
  String id, {
  String title = 'فاتورة',
  DocumentKind kind = DocumentKind.invoice,
  DocumentState state = DocumentState.ready,
  int byteSize = 2048,
  int revision = 1,
}) => Document(
  id: id,
  title: title,
  kind: kind,
  state: state,
  byteSize: byteSize,
  revision: revision,
);
