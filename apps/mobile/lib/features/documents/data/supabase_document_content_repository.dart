import 'dart:io';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../app/app_config.dart';
import '../../../core/failure.dart';
import '../domain/document_content.dart';
import '../domain/document_file.dart';

/// Native streaming transport: FunctionsClient decodes image MIME as UTF-8.
/// Only the fixed gateway is used, never a Storage URL supplied by a caller.
class SupabaseDocumentContentRepository implements DocumentContentRepository {
  SupabaseDocumentContentRepository(this.client, this.config);
  final SupabaseClient client;
  final AppConfig config;

  @override
  Stream<void> get accessChanges => client.auth.onAuthStateChange
      .where(
        (state) =>
            state.event != AuthChangeEvent.tokenRefreshed &&
            state.event != AuthChangeEvent.initialSession,
      )
      .map((_) {});

  @override
  DocumentRead open(String documentId) {
    final transport = HttpClient()
      ..autoUncompress = false
      ..connectionTimeout = const Duration(seconds: 15);
    var cancelled = false;
    void cancel() {
      cancelled = true;
      transport.close(force: true);
    }

    Future<DocumentContent> read() async {
      try {
        final session = client.auth.currentSession;
        if (session == null || !config.isComplete) {
          throw const AppFailure(FailureCode.denied);
        }
        if (!RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
        ).hasMatch(documentId)) {
          throw const AppFailure(FailureCode.invalidInput);
        }
        final uri = Uri.parse(config.supabaseUrl).replace(
          path: '/functions/v1/documents-gateway',
          queryParameters: {'document': documentId},
          fragment: '',
        );
        final request = await transport.getUrl(uri);
        request.followRedirects = false;
        request.headers.set('apikey', config.supabasePublishableKey);
        request.headers.set('Authorization', 'Bearer ${session.accessToken}');
        request.headers.set('Cache-Control', 'no-store');
        request.headers.set('Accept-Encoding', 'identity');
        final response = await request.close();
        if (response.statusCode != 200) {
          throw AppFailure(switch (response.statusCode) {
            401 || 403 || 404 => FailureCode.denied,
            _ => FailureCode.unavailable,
          });
        }
        final mime = switch (response.headers.contentType?.mimeType) {
          'image/jpeg' => DocumentMime.jpeg,
          'image/png' => DocumentMime.png,
          'application/pdf' => DocumentMime.pdf,
          _ => null,
        };
        if (mime == null) throw const AppFailure(FailureCode.unavailable);
        final limit = mime == DocumentMime.pdf ? maxPdfBytes : maxImageBytes;
        if (response.contentLength > limit) {
          throw const AppFailure(FailureCode.unavailable);
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (cancelled || bytes.length + chunk.length > limit) {
            throw const AppFailure(FailureCode.unavailable);
          }
          bytes.add(chunk);
        }
        final result = bytes.takeBytes();
        if (cancelled || client.auth.currentUser?.id != session.user.id) {
          throw const AppFailure(FailureCode.denied);
        }
        if (result.isEmpty ||
            sniffDocumentType(result) != mime ||
            (response.contentLength >= 0 &&
                result.length != response.contentLength)) {
          throw const AppFailure(FailureCode.unavailable);
        }
        return DocumentContent(result, mime);
      } on AppFailure {
        rethrow;
      } catch (_) {
        throw const AppFailure(FailureCode.unavailable);
      } finally {
        transport.close(force: true);
      }
    }

    return DocumentRead(
      result: read().timeout(
        const Duration(seconds: 30),
        onTimeout: () {
          cancel();
          throw const AppFailure(FailureCode.unavailable);
        },
      ),
      cancel: cancel,
    );
  }
}
