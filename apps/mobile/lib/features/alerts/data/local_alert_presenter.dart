import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../domain/foreground_alerts.dart';

/// Android notification shade through flutter_local_notifications.
class LocalAlertPresenter implements AlertPresenter {
  LocalAlertPresenter([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const channelId = 'reminders';
  static const channelName = 'التذكيرات';

  final FlutterLocalNotificationsPlugin _plugin;

  /// The launcher icon doubles as the notification icon until a dedicated
  /// monochrome icon is designed.
  Future<bool> initialize() async =>
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
      ) ??
      false;

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
  }) => _plugin.show(
    id: id,
    title: title,
    body: body,
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: 'تذكيرات الصيانة والضمانات',
      ),
    ),
  );
}
