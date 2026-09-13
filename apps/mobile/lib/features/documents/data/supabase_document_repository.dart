import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/document.dart';
import '../domain/document_file.dart';
import '../domain/document_repository.dart';

class SupabaseDocumentRepository
    implements DocumentRepository, EvidenceRepository {
  SupabaseDocumentRepository(this.client);

  final SupabaseClient client;

  static const _timeout = Duration(seconds: 15);
  static const _pageSize = 100;
  static const _maxPages = 5;
  static const _intakeFlag = 'private_document_upload';

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(_timeout);
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '23503' => FailureCode.conflict,
        // The server raises this while intake is switched off.
        '55000' => FailureCode.unavailable,
        '22023' || '23514' || '23502' || '23505' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  Document _document(Map<String, dynamic> row) => Document(
    id: row['id'] as String,
    title: row['title'] as String,
    kind: DocumentKind.fromCode(row['kind']),
    state: DocumentState.fromCode(row['state']),
    byteSize: (row['byte_size'] as num?)?.toInt() ?? 0,
    revision: (row['revision'] as num?)?.toInt() ?? 0,
  );

  @override
  Future<bool> intakeEnabled() => _guard(() async {
    final rows = await client.rpc('list_feature_flags') as List;
    for (final row in rows.cast<Map<String, dynamic>>()) {
      if (row['key'] == _intakeFlag) return row['enabled'] as bool? ?? false;
    }
    // An unknown flag is treated as off: a missing switch never means "allowed".
    return false;
  });

  /// The server returns one page ordered by id and takes the last id as the
  /// cursor. Paging stops at the home quota so a hostile or broken page size
  /// cannot turn one screen into an unbounded fetch.
  @override
  Future<List<Document>> list(String homeId) => _guard(() async {
    final documents = <Document>[];
    String? after;
    for (var page = 0; page < _maxPages; page++) {
      final rows = await client.rpc(
        'list_documents',
        params: {'p_home': homeId, 'p_after': after},
      ) as List;
      final batch = rows
          .cast<Map<String, dynamic>>()
          .map(_document)
          .toList(growable: false);
      documents.addAll(batch);
      if (batch.length < _pageSize) break;
      after = batch.last.id;
    }
    return List.unmodifiable(documents);
  });

  @override
  Future<List<Document>> listForAsset(String homeId, String assetId) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_asset_documents',
          params: {'p_home': homeId, 'p_asset': assetId},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(_document)
            .toList(growable: false);
      });

  @override
  Future<void> linkToAsset(String homeId, String documentId, String assetId) =>
      _guard(() => _link(homeId, documentId, assetId, link: true));

  @override
  Future<void> unlinkFromAsset(
    String homeId,
    String documentId,
    String assetId,
  ) => _guard(() => _link(homeId, documentId, assetId, link: false));

  Future<void> _link(
    String homeId,
    String documentId,
    String assetId, {
    required bool link,
  }) => client.rpc(
    'link_document',
    params: {
      'p_home': homeId,
      'p_document': documentId,
      'p_asset': assetId,
      'p_warranty': null,
      'p_link': link,
    },
  );

  @override
  Future<void> delete(String homeId, Document document) => _guard(() async {
    await client.rpc(
      'delete_document',
      params: {
        'p_home': homeId,
        'p_document': document.id,
        'p_revision': document.revision,
      },
    );
  });

  @override
  Future<String> requestUpload(
    String homeId, {
    required String title,
    required DocumentKind kind,
    required PreparedDocument file,
    required String key,
  }) => _guard(() async {
    if (kind == DocumentKind.unknown) {
      throw const AppFailure(FailureCode.invalidInput);
    }
    final intent = await client.rpc(
      'request_document_upload',
      params: {
        'p_home': homeId,
        'p_title': title,
        'p_kind': kind.code,
        'p_bytes': file.bytes.length,
        'p_mime': file.mime.code,
        'p_consent': documentUploadConsent,
        'p_key': key,
      },
    );
    return intent as String;
  });

  @override
  Future<String> uploadContent(String intent, Uint8List bytes) async {
    final FunctionResponse response;
    try {
      response = await client.functions
          .invoke(
            'documents-gateway',
            method: HttpMethod.put,
            queryParameters: {'intent': intent},
            headers: const {'Content-Type': 'application/octet-stream'},
            body: bytes,
          )
          .timeout(const Duration(seconds: 90));
    } on FunctionException catch (error) {
      // The gateway answered, so the outcome is certain.
      if (error.status >= 400 && error.status < 600) {
        throw AppFailure(switch (error.status) {
          401 || 403 || 404 => FailureCode.denied,
          400 || 413 || 416 => FailureCode.invalidInput,
          _ => FailureCode.unavailable,
        });
      }
      throw const UploadOutcomeUnknown();
    } catch (_) {
      // No answer: the bytes may or may not have arrived.
      throw const UploadOutcomeUnknown();
    }
    final data = response.data;
    final document = data is Map ? data['document'] : null;
    // Accepted, but without the id nothing can point at it: the user is sent to
    // the list, where the document appears, instead of uploading it again.
    if (document is! String || document.isEmpty) {
      throw const UploadOutcomeUnknown();
    }
    return document;
  }

  @override
  Future<List<EvidenceSource>> evidenceSources(String homeId) =>
      _guard(() async {
        final rows = await client.rpc(
          'list_home_evidence',
          params: {'p_home': homeId},
        ) as List;
        return rows
            .cast<Map<String, dynamic>>()
            .map(
              (row) => EvidenceSource(
                id: row['id'] as String,
                documentId: row['document_id'] as String,
                title: row['title'] as String,
                locator: row['locator'] as String?,
              ),
            )
            .toList(growable: false);
      });

  @override
  Future<String> createEvidenceSource(
    String homeId,
    String documentId,
    String? locator,
    String key,
  ) => _guard(() async {
    final id = await client.rpc(
      'create_evidence_source',
      params: {
        'p_home': homeId,
        'p_document': documentId,
        'p_locator': locator,
        'p_key': key,
      },
    );
    return id as String;
  });
}
