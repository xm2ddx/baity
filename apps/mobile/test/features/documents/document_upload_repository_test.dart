import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/documents/data/supabase_document_repository.dart';
import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/documents/domain/document_file.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/document_picker_fake.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseDocumentRepository repo;
  Object? response;
  int status = 200;
  String? method;
  String? path;
  Map<String, String> query = {};
  String? contentType;
  Uint8List? received;

  setUp(() async {
    response = null;
    status = 200;
    // Captured request details persist across tests unless reset, which would
    // let "no request was made" pass on a previous test's leftovers.
    method = null;
    path = null;
    query = {};
    contentType = null;
    received = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      method = request.method;
      path = request.uri.path;
      query = request.uri.queryParameters;
      contentType = request.headers.contentType?.mimeType;
      final builder = BytesBuilder();
      await for (final chunk in request) {
        builder.add(chunk);
      }
      received = builder.toBytes();
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
    repo = SupabaseDocumentRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  Matcher failsWith(FailureCode code) => throwsA(
    isA<AppFailure>().having((failure) => failure.code, 'code', code),
  );

  test('reserving declares the cleared size, the detected type and the consent version', () async {
    response = 'intent-1';
    final prepared = prepareDocument(jpegWithMetadata()).document!;
    final intent = await repo.requestUpload(
      'h1',
      title: 'فاتورة',
      kind: DocumentKind.maintenanceReceipt,
      file: prepared,
      key: 'k1',
    );
    expect(intent, 'intent-1');
    expect(path, '/rest/v1/rpc/request_document_upload');
    expect(jsonDecode(utf8.decode(received!)), {
      'p_home': 'h1',
      'p_title': 'فاتورة',
      'p_kind': 'maintenance_receipt',
      'p_bytes': prepared.bytes.length,
      'p_mime': 'image/jpeg',
      'p_consent': documentUploadConsent,
      'p_key': 'k1',
    });
  });

  test('the bytes go to the gateway as-is, under the intent, by PUT', () async {
    response = {'document': 'd1', 'state': 'quarantined'};
    status = 202;
    final bytes = pdfBytes();
    expect(
      await repo.uploadContent('11111111-1111-4111-8111-111111111111', bytes),
      'd1',
      reason: 'the gateway names the document it created',
    );

    expect(method, 'PUT');
    expect(path, '/functions/v1/documents-gateway');
    expect(query, {'intent': '11111111-1111-4111-8111-111111111111'});
    expect(contentType, 'application/octet-stream');
    expect(received, bytes);
  });

  test('a refusal from the gateway is certain and typed', () async {
    status = 404;
    response = {'error': 'not_found'};
    await expectLater(
      repo.uploadContent('i', pdfBytes()),
      failsWith(FailureCode.denied),
    );
    status = 413;
    response = {'error': 'too_large'};
    await expectLater(
      repo.uploadContent('i', pdfBytes()),
      failsWith(FailureCode.invalidInput),
    );
    status = 503;
    response = {'error': 'unavailable'};
    await expectLater(
      repo.uploadContent('i', pdfBytes()),
      failsWith(FailureCode.unavailable),
    );
  });

  test('no answer at all is an unknown outcome, never a failure', () async {
    final probe = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final deadPort = probe.port;
    await probe.close(force: true);
    final offline = SupabaseClient(
      'http://127.0.0.1:$deadPort',
      'local-test-key',
    );
    addTearDown(offline.dispose);

    await expectLater(
      SupabaseDocumentRepository(offline).uploadContent('i', pdfBytes()),
      throwsA(isA<UploadOutcomeUnknown>()),
    );
  });

  test('an unknown kind is refused before any request', () async {
    await expectLater(
      repo.requestUpload(
        'h1',
        title: 'x',
        kind: DocumentKind.unknown,
        file: prepareDocument(pdfBytes()).document!,
        key: 'k1',
      ),
      failsWith(FailureCode.invalidInput),
    );
    expect(path, isNull);
  });
}
