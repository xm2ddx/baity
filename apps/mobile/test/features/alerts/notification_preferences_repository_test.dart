import 'dart:convert';
import 'dart:io';

import 'package:bayti/core/failure.dart';
import 'package:bayti/features/alerts/data/supabase_notification_preferences_repository.dart';
import 'package:bayti/features/alerts/domain/notification_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late HttpServer server;
  late SupabaseClient client;
  late SupabaseNotificationPreferencesRepository repo;
  Object response = {};
  int status = 200;
  String? path;
  Map<String, dynamic>? body;
  final settings = {
    'timezone': 'Asia/Riyadh',
    'enabled': true,
    'quiet_start': '22:00:00',
    'quiet_end': '08:00:00',
    'warranty_thresholds': [90, 30, 7],
    'revision': 3,
  };
  setUp(() async {
    status = 200;
    response = settings;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      path = request.uri.path;
      final text = await utf8.decoder.bind(request).join();
      body = text.isEmpty
          ? {}
          : (jsonDecode(text) as Map<String, dynamic>?) ?? {};
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode(response));
      await request.response.close();
    });
    client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'local-test-key',
    );
    repo = SupabaseNotificationPreferencesRepository(client);
  });
  tearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });
  test(
    'read preserves server revision and save never supplies a user id',
    () async {
      final prefs = await repo.read();
      expect(path, '/rest/v1/rpc/get_notification_preferences');
      expect(prefs.revision, 3);
      expect(prefs.quietStart, '22:00');
      await repo.save(prefs);
      expect(path, '/rest/v1/rpc/save_notification_preferences');
      expect(body, {
        'p_timezone': 'Asia/Riyadh',
        'p_enabled': true,
        'p_quiet_start': '22:00',
        'p_quiet_end': '08:00',
        'p_thresholds': [90, 30, 7],
        'p_revision': 3,
      });
    },
  );
  test(
    'preview renders recipient civil time without converting to phone time',
    () async {
      response = [
        {
          'source_kind': 'warranty',
          'threshold_days': 7,
          'recipient_timezone': 'America/New_York',
          'scheduled_local': '2026-11-01 09:00',
          'scheduled_at': '2026-11-01T14:00:00Z',
        },
      ];
      final row = (await repo.preview('h1')).single;
      expect(path, '/rest/v1/rpc/preview_home_notifications');
      expect(body, {'p_home': 'h1'});
      expect(row.localTime, '2026-11-01 09:00');
      expect(row.timezone, 'America/New_York');
    },
  );
  test(
    'conflict, invalid input and denial are typed without SQL details',
    () async {
      for (final pair in {
        '40001': FailureCode.conflict,
        '22023': FailureCode.invalidInput,
        '42501': FailureCode.denied,
      }.entries) {
        status = 400;
        response = {'code': pair.key, 'message': 'private details'};
        await expectLater(
          repo.save(const NotificationPreferences()),
          throwsA(isA<AppFailure>().having((e) => e.code, 'code', pair.value)),
        );
      }
    },
  );
  test('device projection and revocation use only metadata', () async {
    response = [
      {
        'id': 'd1',
        'platform': 'ios',
        'active': true,
        'last_seen_at': '2026-09-13T00:00:00Z',
      },
    ];
    final devices = await repo.devices();
    expect(devices.single.platform, 'ios');
    expect(path, '/rest/v1/rpc/list_my_notification_devices');
    response = true;
    expect(await repo.revokeDevice('d1'), true);
    expect(path, '/rest/v1/rpc/revoke_notification_device');
    expect(body, {'p_device': 'd1'});
  });
  test('native token registration goes to the gateway without client-supplied identity', () async {
    response = {'id': 'd1'};
    expect(
      await repo.registerDevice(
        installation: 'installation',
        platform: 'android',
        token: 'local-native-token',
      ),
      'd1',
    );
    expect(path, '/functions/v1/notification-device');
    expect(body, {
      'installation': 'installation',
      'platform': 'android',
      'token': 'local-native-token',
    });
  });
  test('status maps only the home parameter and server counts', () async {
    response = {'accepted': 2, 'uncertain': 1};
    expect(await repo.status('home-1'), {'accepted': 2, 'uncertain': 1});
    expect(path, '/rest/v1/rpc/get_notification_status');
    expect(body, {'p_home': 'home-1'});
  });
  test(
    'malformed preferences are an error rather than writable defaults',
    () async {
      response = {};
      await expectLater(repo.read(), throwsA(isA<AppFailure>()));
    },
  );
}
