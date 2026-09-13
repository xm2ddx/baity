import 'dart:convert';
import 'dart:io';

import 'package:bayti/features/documents/domain/document.dart';
import 'package:bayti/features/inspections/data/supabase_inspection_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Kept apart from the widget tests: in a file that pumps widgets, the test
/// binding replaces HttpClient and every request would fail before reaching
/// the local server.
void main() {
  late HttpServer server;
  late SupabaseClient client;
  Object? response;
  Map<String, dynamic>? body;
  String? path;

  setUp(() async {
    response = null;
    body = null;
    path = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      path = request.uri.path;
      final raw = await utf8.decoder.bind(request).join();
      body = raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  test(
    'photos decode with their scan state, and restricted ones without a title',
    () async {
      response = {
        'id': 'r1',
        'kind': 'move_in',
        'state': 'draft',
        'created_at': '2026-09-13T08:00:00+00:00',
        'server_finalized_at': null,
        'created_by_me': true,
        'corrects_report_id': null,
        'compared_report_id': null,
        'electricity_reading_kwh': null,
        'water_reading_m3': null,
        'keys_count': null,
        'remotes_count': null,
        'notes': null,
        'revision': 1,
        'expected_media_count': 2,
        'can_edit': true,
        'can_correct': false,
        'items': [
          {
            'id': 'i1',
            'room_id': 'room-1',
            'room_name': 'الصالة',
            'asset_id': null,
            'asset_name': null,
            'condition': 'good',
            'notes': null,
            'revision': 1,
            'media': [
              {
                'id': 'm1',
                'document_id': 'd1',
                'client_media_id': 'c1',
                'server_received_at': '2026-09-13T08:30:00+00:00',
                'state': 'scanning',
                'readable': true,
                'title': 'الصالة — صورة معاينة',
              },
              {
                'id': 'm2',
                'document_id': 'd2',
                'client_media_id': 'c2',
                'server_received_at': '2026-09-13T08:31:00+00:00',
                'state': 'ready',
                'readable': false,
                'title': null,
              },
            ],
          },
        ],
      };
      final report = (await SupabaseInspectionRepository(client)
          .read('h1', 'r1'))!;
      expect(path, '/rest/v1/rpc/get_inspection_report');
      expect(report.expectedMediaCount, 2);
      final media = report.items.single.media;
      expect(media.first.state, DocumentState.scanning);
      expect(media.first.pending, isTrue);
      expect(media.first.receivedAt, DateTime.utc(2026, 9, 13, 8, 30));
      expect(media.last.readable, isFalse);
      expect(media.last.title, isNull);
      expect(report.pendingMediaCount, 1);
      expect(report.unusableMediaCount, 0);
    },
  );

  test('a report from before photos existed still decodes with none', () async {
    response = {
      'id': 'r1',
      'kind': 'periodic',
      'state': 'draft',
      'created_at': '2026-09-13T08:00:00+00:00',
      'server_finalized_at': null,
      'created_by_me': true,
      'corrects_report_id': null,
      'compared_report_id': null,
      'electricity_reading_kwh': null,
      'water_reading_m3': null,
      'keys_count': null,
      'remotes_count': null,
      'notes': null,
      'revision': 1,
      'can_edit': true,
      'can_correct': false,
      'items': [
        {
          'id': 'i1',
          'room_id': 'room-1',
          'room_name': 'الصالة',
          'asset_id': null,
          'asset_name': null,
          'condition': 'not_inspected',
          'notes': null,
          'revision': 1,
        },
      ],
    };
    final report = (await SupabaseInspectionRepository(client)
        .read('h1', 'r1'))!;
    expect(report.expectedMediaCount, 0);
    expect(report.items.single.media, isEmpty);
  });

  test('attaching sends the item, the document and the client id', () async {
    response = 'm1';
    final id = await SupabaseInspectionRepository(client).attachMedia(
      'h1',
      'r1',
      itemId: 'i1',
      documentId: 'd1',
      clientMediaId: 'c1',
    );
    expect(id, 'm1');
    expect(path, '/rest/v1/rpc/attach_inspection_media');
    expect(body, {
      'p_home': 'h1',
      'p_report': 'r1',
      'p_item': 'i1',
      'p_document': 'd1',
      'p_client_media': 'c1',
    });
  });
}
