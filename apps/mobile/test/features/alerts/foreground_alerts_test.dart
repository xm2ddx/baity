import 'dart:async';

import 'package:bayti/core/logging/app_log.dart';
import 'package:bayti/features/alerts/domain/foreground_alerts.dart';
import 'package:flutter_test/flutter_test.dart';

class _Presenter implements AlertPresenter {
  final shown = <(int, String, String)>[];
  Object? failure;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) async {
    final pending = failure;
    if (pending != null) throw pending;
    shown.add((id, title, body));
  }
}

void main() {
  late StreamController<IncomingAlert> incoming;
  late _Presenter presenter;
  late ForegroundAlerts alerts;

  setUp(() {
    incoming = StreamController<IncomingAlert>();
    presenter = _Presenter();
    alerts = ForegroundAlerts(incoming: incoming.stream, presenter: presenter)
      ..start();
  });
  tearDown(() async {
    await alerts.stop();
    await incoming.close();
  });

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test(
    'an alert arriving while the app is open is shown with its words',
    () async {
      incoming.add(
        const IncomingAlert(title: 'بيتي', body: 'لديك تذكير جديد.'),
      );
      await settle();
      expect(presenter.shown, [(0, 'بيتي', 'لديك تذكير جديد.')]);
    },
  );

  test(
    'missing, blank or oversized words fall back to the generic text',
    () async {
      incoming
        ..add(const IncomingAlert())
        ..add(const IncomingAlert(title: '  ', body: ''))
        ..add(IncomingAlert(title: 'x' * 201, body: 'y' * 201));
      await settle();
      for (final (_, title, body) in presenter.shown) {
        expect(title, ForegroundAlerts.fallbackTitle);
        expect(body, ForegroundAlerts.fallbackBody);
      }
      expect(presenter.shown.map((s) => s.$1), [0, 1, 2]);
    },
  );

  test('a failure to show is logged without its text and does not stop later alerts', () async {
    final lines = <String>[];
    final original = AppLog.sink;
    AppLog.sink = lines.add;
    addTearDown(() => AppLog.sink = original);

    presenter.failure = Exception('channel for owner@example.test');
    incoming.add(const IncomingAlert(title: 'بيتي', body: 'أول'));
    await settle();
    presenter.failure = null;
    incoming.add(const IncomingAlert(title: 'بيتي', body: 'ثاني'));
    await settle();

    expect(lines, ['foreground_alert error_type=_Exception']);
    expect(presenter.shown.single.$3, 'ثاني');
  });

  test('after stop nothing more is shown', () async {
    await alerts.stop();
    incoming.add(const IncomingAlert(title: 'بيتي', body: 'بعد الإيقاف'));
    await settle();
    expect(presenter.shown, isEmpty);
  });
}
