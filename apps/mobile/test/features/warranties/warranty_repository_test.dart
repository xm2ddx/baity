import 'dart:convert';
import 'dart:io';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/warranties/data/supabase_warranty_repository.dart';
import 'package:bayti/features/warranties/domain/warranty.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Exercise the actual PostgREST adapter over loopback HTTP. This proves wire
// mapping and error redaction, not a hosted Supabase/Auth deployment.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseWarrantyRepository repo;
  late List<Map<String, dynamic>> requests;
  Object response = [];
  int status = 200;
  setUp(() async {
    response = [];
    status = 200;
    requests = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add({'path': request.uri.path, 'body': jsonDecode(body)});
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
    repo = SupabaseWarrantyRepository(client);
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test(
    'projection preserves dates and does not pre-confirm an edited record',
    () async {
      response = [
        {
          'id': 'w',
          'revision': 3,
          'verified_status': 'user_verified',
          'coverage_scope': 'المحرك',
          'term_kind': 'fixed',
          'start_date': null,
          'end_date': '2028-02-29',
        },
      ];
      final row = (await repo.list('h', 'a')).single;
      expect(row.revision, 3);
      expect(row.draft.endDate, '2028-02-29');
      expect(row.verification, 'user_verified');
      expect(row.draft.userConfirmed, false);
      expect(requests.single['path'], '/rest/v1/rpc/list_asset_warranties');
      expect(requests.single['body'], {'p_home': 'h', 'p_asset': 'a'});
    },
  );
  test('save sends exact revision and replay key, with no actor supplied by client', () async {
    response = 'w';
    const draft = WarrantyDraft(
      coverageScope: 'المحرك',
      term: WarrantyTerm.unknown,
    );
    await repo.save(
      'h',
      'a',
      draft.fields(),
      'key',
      existing: const Warranty(id: 'w', revision: 3, draft: draft),
    );
    expect(requests.single['body'], {
      'p_home': 'h',
      'p_asset': 'a',
      'p_warranty': 'w',
      'p_revision': 3,
      'p_key': 'key',
      'p_fields': draft.fields(),
    });
  });
  test(
    'authorization, revision and date failures are typed without provider text',
    () async {
      for (final entry in {
        '42501': FailureCode.denied,
        '40001': FailureCode.conflict,
        '22008': FailureCode.invalidInput,
      }.entries) {
        status = 400;
        response = {
          'code': entry.key,
          'message': 'private SQL with contact and secrets',
          'details': null,
          'hint': null,
        };
        await expectLater(
          repo.list('h', 'a'),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', entry.value)),
        );
      }
    },
  );
  test(
    'unknown server term is never silently converted into lifetime coverage',
    () async {
      response = [
        {
          'id': 'w',
          'revision': 1,
          'verified_status': 'future',
          'coverage_scope': 'x',
          'term_kind': 'future',
        },
      ];
      expect(
        (await repo.list('h', 'a')).single.draft.term,
        WarrantyTerm.unsupported,
      );
    },
  );
}
