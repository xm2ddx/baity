import 'dart:async';
import 'dart:io';

import 'package:bayti/app/app_version.dart';
import 'package:bayti/core/failure.dart';
import 'package:bayti/core/logging/error_reporter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  ErrorReporter reporter() => ErrorReporter(
    appVersion: appVersion,
    platform: 'android',
    flushDelay: const Duration(days: 1),
  );

  test('repeats are counted, and no error text ever enters a report', () {
    final errors = reporter();
    errors.record('uncaught_error', Exception('ahmed@example.com 0551234567'));
    errors.record('uncaught_error', Exception('another message'));
    errors.record('flutter_error', const AppFailure(FailureCode.conflict));
    errors.record('Bad Code!', StateError('x'));

    expect(errors.pending, [
      {
        'event_code': 'uncaught_error',
        'error_type': '_Exception',
        'error_code': null,
        'app_version': appVersion,
        'platform': 'android',
        'occurrences': 2,
      },
      {
        'event_code': 'flutter_error',
        'error_type': 'AppFailure',
        'error_code': 'conflict',
        'app_version': appVersion,
        'platform': 'android',
        'occurrences': 1,
      },
    ]);
  });

  test('a platform code that looks like a number or an id is dropped', () {
    final errors = reporter();
    errors.record('flutter_error', PlatformException(code: 'user0551234567'));
    errors.record('flutter_error', PlatformException(code: 'channel-error'));
    expect(errors.pending.map((r) => r['error_code']), [null]);
  });

  test('at most twenty kinds wait', () {
    final errors = reporter();
    for (var i = 0; i < 30; i++) {
      errors.record('event_$i', StateError('x'));
    }
    expect(errors.pending, hasLength(ErrorReporter.maxDistinct));
  });

  test(
    'a failed send keeps reports; a success clears exactly what was sent',
    () async {
      final errors = reporter();
      var fail = true;
      final release = Completer<void>();
      final batches = <List<Map<String, Object?>>>[];
      errors.attach((reports) async {
        batches.add(reports);
        if (fail) throw StateError('signed_out');
        await release.future;
      });
      addTearDown(errors.dispose);

      errors.record('uncaught_error', StateError('x'));
      await errors.flush();
      expect(errors.pending.single['occurrences'], 1);

      fail = false;
      final sending = errors.flush();
      // Happens while the first batch is on its way: must not be lost.
      errors.record('uncaught_error', StateError('x'));
      release.complete();
      await sending;
      expect(batches.last.single['occurrences'], 1);
      expect(errors.pending.single['occurrences'], 1);
    },
  );

  test('the reported version is the one in pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version: (.+)$',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1)!.trim();
    expect(appVersion, version);
  });
}
