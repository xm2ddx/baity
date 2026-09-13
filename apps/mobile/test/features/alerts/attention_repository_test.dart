import 'dart:convert';
import 'dart:io';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/alerts/data/supabase_attention_repository.dart';
import 'package:bayti/features/alerts/domain/attention.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseAttentionRepository repo;
  Object response = [];
  int status = 200;
  Map<String, dynamic>? body;
  String? path;
  setUp(() async {
    response = [];
    status = 200;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      path = request.uri.path;
      body = jsonDecode(
        await utf8.decoder.bind(request).join(),
      ) as Map<String, dynamic>;
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
    repo = SupabaseAttentionRepository(client);
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });
  test('wire mapping preserves server priority and civil date', () async {
    response = [
      {
        'source_kind': 'warranty',
        'source_id': 'w1',
        'asset_id': 'a1',
        'asset_name': 'جهاز',
        'title': 'المحرك',
        'due_on': '2028-02-29',
        'days_remaining': 7,
        'priority': 'soon',
      },
    ];
    final row = (await repo.list('h1')).single;
    expect(path, '/rest/v1/rpc/list_home_attention');
    expect(body, {'p_home': 'h1'});
    expect(row.kind, AttentionKind.warranty);
    expect(row.priority, AttentionPriority.soon);
    expect(row.dueOn, DateTime(2028, 2, 29));
    expect(row.daysRemaining, 7);
  });
  test('access denial is typed and strips provider details', () async {
    status = 403;
    response = {'code': '42501', 'message': 'private SQL details'};
    await expectLater(
      repo.list('h1'),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          FailureCode.denied,
        ),
      ),
    );
  });
  test(
    'unexpected payload fails visibly instead of an empty success',
    () async {
      response = [
        {'source_kind': 'unknown'},
      ];
      await expectLater(
        repo.list('h1'),
        throwsA(
          isA<AppFailure>().having(
            (failure) => failure.code,
            'code',
            FailureCode.unavailable,
          ),
        ),
      );
    },
  );
}
