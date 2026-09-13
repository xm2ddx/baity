import 'package:bayti/core/failure.dart';
import 'package:bayti/core/logging/app_log.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Values that must never appear in a log line, whatever route they take.
const _canaries = [
  'owner@example.test',
  'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature-part',
  'fcm:APA91bHPRgkF3JUikC4ENAHEeMrd41Zxv3hVZjC9KtT8OvPVGJ',
  'sb_secret_canary',
  '+966 55 123 4567',
  'فيلا الرياض',
  '3f1c2d4e-5a6b-4c7d-8e9f-0a1b2c3d4e5f',
  '482913',
];

void main() {
  late List<String> lines;
  late void Function(String) original;

  setUp(() {
    lines = [];
    original = AppLog.sink;
    AppLog.sink = lines.add;
  });
  tearDown(() => AppLog.sink = original);

  void expectNoCanary() {
    for (final line in lines) {
      for (final canary in _canaries) {
        expect(line, isNot(contains(canary)), reason: 'leaked "$canary"');
      }
    }
  }

  test('a failure logs its type and code, never its text', () {
    AppLog.failure(
      'push_registration',
      Exception('failed for ${_canaries.join(' ')}'),
    );
    AppLog.failure('sync', const AppFailure(FailureCode.denied));
    AppLog.failure(
      'push_unavailable',
      PlatformException(code: 'no_options', message: _canaries.join(' ')),
    );

    expect(lines, [
      'push_registration error_type=_Exception',
      'sync error_type=AppFailure error_code=denied',
      'push_unavailable error_type=PlatformException error_code=no_options',
    ]);
    expectNoCanary();
  });

  test('fields outside the allowlist are dropped and counted', () {
    AppLog.event(
      'home_renamed',
      fields: {'email': _canaries[0], 'name': _canaries[5], 'outcome': 'ok'},
    );
    expect(lines.single, 'home_renamed outcome=ok fields_dropped=2');
    expectNoCanary();
  });

  test('allowed fields still refuse values that are not plain codes', () {
    AppLog.event(
      'export_saved',
      fields: {
        'component': _canaries[0],
        'outcome': _canaries[5],
        'error_code': _canaries[7],
        'app_version': 'v1.4.2',
        'rule_version': 'health.v2',
      },
    );
    expect(
      lines.single,
      'export_saved component=[redacted] outcome=[redacted] '
      'error_code=[redacted] app_version=v1.4.2 rule_version=health.v2',
    );
    expectNoCanary();
  });

  test('numbers and correlation ids are accepted only in their own shape', () {
    AppLog.event(
      'request_done',
      fields: {
        'duration_ms': 1200,
        'retry_count': -1,
        'correlation_id': '0b6c2f1e-7d3a-4c1b-9e2f-5a6b7c8d9e0f',
      },
    );
    AppLog.event(
      'request_done',
      fields: {'duration_ms': '1200', 'correlation_id': 'user-42'},
    );
    expect(lines, [
      'request_done duration_ms=1200 retry_count=[redacted] '
          'correlation_id=0b6c2f1e-7d3a-4c1b-9e2f-5a6b7c8d9e0f',
      'request_done duration_ms=[redacted] correlation_id=[redacted]',
    ]);
  });

  test('an event code that is not a plain code is replaced', () {
    AppLog.event('Home renamed to ${_canaries[5]}');
    AppLog.event('startup_ready');
    expect(lines, ['invalid_event_code', 'startup_ready']);
    expectNoCanary();
  });
}
