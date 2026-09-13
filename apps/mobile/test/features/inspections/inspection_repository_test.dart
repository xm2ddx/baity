import 'dart:convert';
import 'dart:io';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/inspections/data/supabase_inspection_repository.dart';
import 'package:bayti/features/inspections/domain/inspection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/inspection_fake.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseInspectionRepository repo;
  Object? response;
  int status = 200;
  Map<String, dynamic>? body;
  String? path;

  setUp(() async {
    response = null;
    status = 200;
    body = null;
    path = null;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      path = request.uri.path;
      final raw = await utf8.decoder.bind(request).join();
      body = raw.isEmpty ? null : jsonDecode(raw) as Map<String, dynamic>;
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
    repo = SupabaseInspectionRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  Matcher failsWith(FailureCode code) => throwsA(
    isA<AppFailure>().having((failure) => failure.code, 'code', code),
  );

  test('the list maps counts and states; null means no access', () async {
    response = [
      {
        'id': 'r1',
        'kind': 'move_in',
        'state': 'finalized',
        'created_at': '2026-09-01T08:00:00+00:00',
        'server_finalized_at': '2026-09-01T09:30:00+00:00',
        'corrects_report_id': null,
        'created_by_me': true,
        'items': 4,
        'not_inspected': 3,
        'damaged': 1,
      },
    ];
    final summary = (await repo.list('h1'))!.single;
    expect(path, '/rest/v1/rpc/list_inspection_reports');
    expect(body, {'p_home': 'h1'});
    expect(summary.kind, InspectionKind.moveIn);
    expect(summary.state, InspectionState.finalized);
    expect(summary.finalizedAt, DateTime.utc(2026, 9, 1, 9, 30));
    expect(summary.damaged, 1);

    response = null;
    expect(await repo.list('h1'), isNull);
  });

  test('a report keeps readings as exact text and items in order', () async {
    response = {
      'id': 'r1',
      'kind': 'periodic',
      'state': 'draft',
      'created_at': '2026-09-13T08:00:00+00:00',
      'server_finalized_at': null,
      'created_by_me': true,
      'corrects_report_id': null,
      'compared_report_id': 'r0',
      'electricity_reading_kwh': '12345.500',
      'water_reading_m3': null,
      'keys_count': 3,
      'remotes_count': null,
      'notes': null,
      'revision': 2,
      'can_edit': true,
      'can_correct': false,
      'items': [
        {
          'id': 'i1',
          'room_id': null,
          'room_name': 'غرفة النوم',
          'asset_id': null,
          'asset_name': null,
          'condition': 'minor_damage',
          'notes': 'خدش',
          'revision': 3,
        },
      ],
    };
    final report = (await repo.read('h1', 'r1'))!;
    expect(path, '/rest/v1/rpc/get_inspection_report');
    expect(body, {'p_home': 'h1', 'p_report': 'r1'});
    expect(report.electricityKwh, '12345.500');
    expect(report.keysCount, 3);
    expect(report.comparedReportId, 'r0');
    expect(report.canEdit, isTrue);
    final item = report.items.single;
    expect(item.roomId, isNull);
    expect(item.roomName, 'غرفة النوم');
    expect(item.condition, ItemCondition.minorDamage);
  });

  test('starting sends the kind code, the comparison and the key', () async {
    response = 'r9';
    expect(
      await repo.start(
        'h1',
        kind: InspectionKind.moveOut,
        comparedReportId: 'r1',
        key: 'k1',
      ),
      'r9',
    );
    expect(path, '/rest/v1/rpc/start_inspection');
    expect(body, {
      'p_home': 'h1',
      'p_kind': 'move_out',
      'p_compared_report': 'r1',
      'p_key': 'k1',
    });
  });

  test('an unknown kind or condition is refused before any request', () async {
    await expectLater(
      repo.start('h1', kind: InspectionKind.unknown, key: 'k1'),
      failsWith(FailureCode.invalidInput),
    );
    await expectLater(
      repo.updateItem(
        'h1',
        'r1',
        fakeItem('i1'),
        condition: ItemCondition.unknown,
      ),
      failsWith(FailureCode.invalidInput),
    );
    expect(path, isNull);
  });

  test(
    'item updates carry the item revision; finalising returns server time',
    () async {
      response = 5;
      await repo.updateItem(
        'h1',
        'r1',
        fakeItem('i1', revision: 4),
        condition: ItemCondition.good,
        notes: 'سليمة',
      );
      expect(body, {
        'p_home': 'h1',
        'p_report': 'r1',
        'p_item': 'i1',
        'p_condition': 'good',
        'p_notes': 'سليمة',
        'p_revision': 4,
      });

      response = '2026-09-13T09:00:00.123+00:00';
      final at = await repo.finalize('h1', fakeReport('r1', revision: 7));
      expect(path, '/rest/v1/rpc/finalize_inspection');
      expect(body!['p_revision'], 7);
      expect(at, DateTime.utc(2026, 9, 13, 9, 0, 0, 123));
    },
  );

  test('server errors are typed and strip provider details', () async {
    status = 400;
    response = {'code': '22023', 'message': 'inspection_finalized'};
    await expectLater(
      repo.updateDetails('h1', fakeReport('r1'), const ReportDetailsDraft()),
      failsWith(FailureCode.invalidInput),
    );
    status = 409;
    response = {'code': '40001', 'message': 'revision_conflict'};
    await expectLater(
      repo.finalize('h1', fakeReport('r1')),
      failsWith(FailureCode.conflict),
    );
    status = 403;
    response = {'code': '42501', 'message': 'private SQL details'};
    await expectLater(repo.read('h1', 'r1'), failsWith(FailureCode.denied));
  });

  test(
    'an unexpected payload fails visibly instead of half a report',
    () async {
      response = {'id': 'r1', 'items': 'not a list'};
      await expectLater(
        repo.read('h1', 'r1'),
        failsWith(FailureCode.unavailable),
      );
    },
  );
}
