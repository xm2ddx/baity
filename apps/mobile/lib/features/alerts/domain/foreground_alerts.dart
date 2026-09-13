import 'dart:async';

import '../../../core/logging/app_log.dart';

/// A push message that arrived while the app is open.
class IncomingAlert {
  const IncomingAlert({this.title, this.body});
  final String? title;
  final String? body;
}

/// Puts a notification on the phone's notification shade.
abstract interface class AlertPresenter {
  Future<void> show({
    required int id,
    required String title,
    required String body,
  });
}

/// Android shows nothing for a push that arrives while the app is open, so this
/// shows it. Only the words of the notification are used, never a data
/// payload; missing or oversized words fall back to the same generic text the
/// server sends.
class ForegroundAlerts {
  ForegroundAlerts({required this.incoming, required this.presenter});

  static const fallbackTitle = 'بيتي';
  static const fallbackBody = 'لديك تذكير جديد. افتح التطبيق للاطلاع عليه.';
  static const _maxLength = 200;

  final Stream<IncomingAlert> incoming;
  final AlertPresenter presenter;

  StreamSubscription<IncomingAlert>? _subscription;
  var _nextId = 0;

  void start() {
    _subscription ??= incoming.listen((alert) async {
      final id = _nextId;
      _nextId = (_nextId + 1) % 1000;
      try {
        await presenter.show(
          id: id,
          title: _words(alert.title, fallbackTitle),
          body: _words(alert.body, fallbackBody),
        );
      } catch (error) {
        AppLog.failure('foreground_alert', error);
      }
    });
  }

  Future<void> stop() async {
    final subscription = _subscription;
    _subscription = null;
    await subscription?.cancel();
  }

  static String _words(String? value, String fallback) {
    final text = value?.trim() ?? '';
    return text.isEmpty || text.length > _maxLength ? fallback : text;
  }
}
