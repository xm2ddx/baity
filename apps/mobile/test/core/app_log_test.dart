import 'package:bayti/core/logging/app_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppLog.redact', () {
    test('removes email addresses', () {
      expect(
        AppLog.redact('invite sent to owner@example.test'),
        isNot(contains('example.test')),
      );
      expect(AppLog.redact('owner@example.test'), contains('[email]'));
    });

    test('removes invitation tokens and JWTs', () {
      final token = 'f' * 64;
      expect(AppLog.redact('token=$token'), 'token=[token]');
      const jwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.signature-part';
      expect(AppLog.redact(jwt), '[token]');
    });

    test('removes verification codes and other digit runs', () {
      expect(AppLog.redact('code 123456 entered'), 'code [number] entered');
    });

    test('keeps non sensitive text readable', () {
      expect(
        AppLog.redact('home_renamed role=OWNER'),
        'home_renamed role=OWNER',
      );
    });
  });
}
