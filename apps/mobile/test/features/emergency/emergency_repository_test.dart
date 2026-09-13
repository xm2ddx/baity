import 'dart:convert';
import 'dart:io';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/emergency/data/supabase_emergency_repository.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseEmergencyRepository repo;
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
    repo = SupabaseEmergencyRepository(client);
  });

  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });

  Matcher failsWith(FailureCode code) => throwsA(
    isA<AppFailure>().having((failure) => failure.code, 'code', code),
  );

  test('the whole record maps, including a restricted policy', () async {
    response = {
      'information': {
        'main_breaker_location': 'خلف باب المطبخ',
        'water_shutoff_location': null,
        'extinguisher_locations': ['المطبخ', 'الممر'],
        'smoke_alarm_locations': <String>[],
        'instructions': null,
        'insurance_document_id': null,
        'insurance_document_restricted': true,
        'revision': 5,
        'updated_at': '2026-09-13T08:00:00+00:00',
      },
      'contacts': [
        {
          'id': 'c1',
          'name': 'الدفاع المدني',
          'phone': '998',
          'kind': 'emergency_service',
          'sort_order': 0,
          'revision': 2,
        },
      ],
      'can_manage_contacts': false,
    };

    final snapshot = await repo.read('h1');

    expect(path, '/rest/v1/rpc/get_home_emergency');
    expect(body, {'p_home': 'h1'});
    final info = snapshot!.information!;
    expect(info.mainBreakerLocation, 'خلف باب المطبخ');
    expect(info.waterShutoffLocation, isNull);
    expect(info.extinguisherLocations, ['المطبخ', 'الممر']);
    expect(info.insuranceDocumentId, isNull);
    expect(info.insuranceDocumentRestricted, isTrue);
    expect(info.revision, 5);
    expect(
      snapshot.contacts.single.kind,
      EmergencyContactKind.emergencyService,
    );
    expect(snapshot.contacts.single.phone, '998');
    expect(snapshot.canManageContacts, isFalse);
  });

  test('a null response means no access, not an empty record', () async {
    response = null;
    expect(await repo.read('h1'), isNull);
  });

  test('a record with nothing stored yet reads as no information', () async {
    response = {
      'information': null,
      'contacts': <Object>[],
      'can_manage_contacts': true,
    };
    final snapshot = await repo.read('h1');
    expect(snapshot, isNotNull);
    expect(snapshot!.information, isNull);
    expect(snapshot.contacts, isEmpty);
  });

  test('saving sends every field and the revision it was based on', () async {
    response = 6;
    final revision = await repo.saveInformation(
      'h1',
      const EmergencyDraft(
        mainBreakerLocation: 'خلف باب المطبخ',
        extinguisherLocations: ['المطبخ'],
        insuranceDocumentId: 'd1',
      ),
      revision: 5,
    );
    expect(revision, 6);
    expect(path, '/rest/v1/rpc/save_emergency_information');
    expect(body, {
      'p_home': 'h1',
      'p_main_breaker': 'خلف باب المطبخ',
      'p_water_shutoff': null,
      'p_extinguishers': ['المطبخ'],
      'p_smoke_alarms': <String>[],
      'p_instructions': null,
      'p_insurance_document': 'd1',
      'p_revision': 5,
    });
  });

  test('adding sends a key and no revision; editing the reverse', () async {
    response = 'c9';
    await repo.saveContact(
      'h1',
      name: 'جار',
      phone: '0551112222',
      kind: EmergencyContactKind.neighbor,
      sortOrder: 2,
      key: 'k1',
    );
    expect(body!['p_contact'], isNull);
    expect(body!['p_key'], 'k1');
    expect(body!['p_revision'], isNull);
    expect(body!['p_kind'], 'neighbor');

    const existing = EmergencyContact(
      id: 'c1',
      name: 'جار',
      phone: '0551112222',
      kind: EmergencyContactKind.neighbor,
      sortOrder: 2,
      revision: 3,
    );
    response = 'c1';
    await repo.saveContact(
      'h1',
      name: 'جار',
      phone: '0551112222',
      kind: EmergencyContactKind.neighbor,
      sortOrder: 2,
      existing: existing,
      key: 'ignored',
    );
    expect(body!['p_contact'], 'c1');
    expect(body!['p_revision'], 3);
    expect(body!['p_key'], isNull);
  });

  test('an addition without a key is refused before any request', () async {
    await expectLater(
      repo.saveContact(
        'h1',
        name: 'جار',
        phone: '0551112222',
        kind: EmergencyContactKind.neighbor,
        sortOrder: 0,
      ),
      failsWith(FailureCode.invalidInput),
    );
    expect(path, isNull);
  });

  test('server errors are typed and strip provider details', () async {
    status = 409;
    response = {'code': '40001', 'message': 'private SQL details'};
    await expectLater(
      repo.saveInformation('h1', const EmergencyDraft(), revision: 1),
      failsWith(FailureCode.conflict),
    );
    status = 403;
    response = {'code': '42501', 'message': 'private SQL details'};
    await expectLater(repo.read('h1'), failsWith(FailureCode.denied));
  });

  test(
    'an unexpected payload fails visibly instead of half a record',
    () async {
      response = {
        'information': null,
        'contacts': [
          {'id': 'c1'},
        ],
        'can_manage_contacts': true,
      };
      await expectLater(repo.read('h1'), failsWith(FailureCode.unavailable));
    },
  );
}
