import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../failure.dart';

/// Structured logging on an allowlist (docs/OBSERVABILITY.md).
///
/// A log line carries fixed codes and small numbers only. Error text, provider
/// payloads, emails, tokens, ids and anything a user typed never reach a sink:
/// a regex redactor cannot recognise an FCM token, a phone number written with
/// spaces or a home name, so nothing free-form is written at all.
abstract final class AppLog {
  /// The only field names a line may carry. Anything else is dropped.
  static const allowedFields = {
    'component',
    'outcome',
    'error_code',
    'error_type',
    'correlation_id',
    'duration_ms',
    'retry_count',
    'app_version',
    'rule_version',
  };

  static const redacted = '[redacted]';

  static final _eventCode = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
  static final _codeValue = RegExp(r'^[A-Za-z][A-Za-z0-9_.]{0,47}$');
  static final _digitRun = RegExp(r'\d{4,}');
  static final _typeName = RegExp(r'^_?[A-Za-z][A-Za-z0-9_]{0,63}$');
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  );

  /// Where lines go. Replaced in tests to read what would have been logged.
  @visibleForTesting
  static void Function(String line) sink = _developerLog;

  static void _developerLog(String line) => developer.log(line, name: 'bayti');

  static void event(String code, {Map<String, Object?> fields = const {}}) {
    final parts = [_eventCode.hasMatch(code) ? code : 'invalid_event_code'];
    var dropped = 0;
    for (final entry in fields.entries) {
      if (!allowedFields.contains(entry.key)) {
        dropped++;
        continue;
      }
      parts.add('${entry.key}=${_value(entry.key, entry.value)}');
    }
    if (dropped > 0) parts.add('fields_dropped=$dropped');
    sink(parts.join(' '));
  }

  /// The error's type and, when it has one, its machine code. Never its text.
  static void failure(String code, Object error) => event(
    code,
    fields: {
      'error_type': error.runtimeType.toString(),
      if (error is AppFailure) 'error_code': error.code.name,
      if (error is PlatformException) 'error_code': error.code,
    },
  );

  static String _value(String key, Object? value) => switch (key) {
    'duration_ms' ||
    'retry_count' => value is int && value >= 0 ? '$value' : redacted,
    // A class name such as `_Exception` or `PlatformException`, never content.
    'error_type' =>
      value is String && _typeName.hasMatch(value) ? value : redacted,
    // Random per request by contract, so it identifies nobody.
    'correlation_id' =>
      value is String && _uuid.hasMatch(value) ? value : redacted,
    _ =>
      value is String &&
              _codeValue.hasMatch(value) &&
              !_digitRun.hasMatch(value)
          ? value
          : redacted,
  };
}
