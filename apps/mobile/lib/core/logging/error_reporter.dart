import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../failure.dart';

typedef ErrorReportSend = Future<void> Function(
  List<Map<String, Object?>> reports,
);

/// Crash and failure reports without personal data (migration 0035).
///
/// A report carries only what AppLog already allows: an event code, the error's
/// class name and machine code, the app version, the platform and how many
/// times it happened. Never the error's text, a stack trace, or anything typed.
/// Reports wait in memory (at most [maxDistinct] kinds) until a signed-in send
/// succeeds; a failed send keeps them for the next try and never throws, so an
/// error handler can call [record] safely.
class ErrorReporter {
  ErrorReporter({
    required this.appVersion,
    required this.platform,
    this.flushDelay = const Duration(seconds: 30),
  });

  final String appVersion;
  final String platform;
  final Duration flushDelay;

  static const maxDistinct = 20;

  static final _eventCode = RegExp(r'^[a-z][a-z0-9_]{0,63}$');
  static final _typeName = RegExp(r'^_?[A-Za-z][A-Za-z0-9_]{0,63}$');
  static final _codeValue = RegExp(r'^[A-Za-z][A-Za-z0-9_.]{0,47}$');
  static final _digitRun = RegExp(r'\d{4,}');

  final Map<String, _Pending> _pending = {};
  ErrorReportSend? _send;
  Timer? _timer;
  bool _sending = false;

  @visibleForTesting
  List<Map<String, Object?>> get pending => [
    for (final entry in _pending.values) entry.toReport(appVersion, platform),
  ];

  void attach(ErrorReportSend send) {
    _send = send;
    _schedule();
  }

  void record(String eventCode, Object error) {
    try {
      if (!_eventCode.hasMatch(eventCode)) return;
      final type = error.runtimeType.toString();
      final rawCode = switch (error) {
        AppFailure(:final code) => code.name,
        PlatformException(:final code) => code,
        _ => null,
      };
      final fields = {
        'event_code': eventCode,
        'error_type': _typeName.hasMatch(type) ? type : null,
        'error_code':
            rawCode != null &&
                _codeValue.hasMatch(rawCode) &&
                !_digitRun.hasMatch(rawCode)
            ? rawCode
            : null,
      };
      final key =
          '${fields['event_code']}|${fields['error_type']}|'
          '${fields['error_code']}';
      final existing = _pending[key];
      if (existing != null) {
        existing.occurrences = math.min(existing.occurrences + 1, 1000);
      } else if (_pending.length < maxDistinct) {
        _pending[key] = _Pending(fields);
      }
      _schedule();
    } catch (_) {
      // Reporting must never become a second failure.
    }
  }

  Future<void> flush() async {
    final send = _send;
    if (send == null || _pending.isEmpty || _sending) return;
    _sending = true;
    final sent = {
      for (final entry in _pending.entries) entry.key: entry.value.occurrences,
    };
    try {
      await send([
        for (final entry in _pending.values)
          entry.toReport(appVersion, platform),
      ]);
      for (final entry in sent.entries) {
        final current = _pending[entry.key];
        if (current == null) continue;
        current.occurrences -= entry.value;
        if (current.occurrences <= 0) _pending.remove(entry.key);
      }
    } catch (_) {
      // Signed out or offline: keep them for the next attempt.
    } finally {
      _sending = false;
    }
  }

  void _schedule() {
    if (_send == null || _pending.isEmpty || (_timer?.isActive ?? false)) {
      return;
    }
    _timer = Timer(flushDelay, () => unawaited(flush()));
  }

  void dispose() => _timer?.cancel();
}

class _Pending {
  _Pending(this.fields);

  final Map<String, String?> fields;
  int occurrences = 1;

  Map<String, Object?> toReport(String appVersion, String platform) => {
    ...fields,
    'app_version': appVersion,
    'platform': platform,
    'occurrences': occurrences,
  };
}
