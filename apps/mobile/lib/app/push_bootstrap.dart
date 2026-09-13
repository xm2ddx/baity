import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/logging/app_log.dart';
import '../features/alerts/data/firebase_push_token_source.dart';
import '../features/alerts/data/local_alert_presenter.dart';
import '../features/alerts/domain/foreground_alerts.dart';
import '../features/alerts/domain/push_registration.dart';
import 'app_config.dart';

/// Starts Firebase from build-time values instead of a google-services.json
/// build step, so a build without Firebase settings still compiles and simply
/// offers no phone alerts. Android only for now.
Future<PushTokenSource?> startPush(AppConfig config) async {
  if (kIsWeb ||
      defaultTargetPlatform != TargetPlatform.android ||
      !config.hasFirebase) {
    return null;
  }
  try {
    await Firebase.initializeApp(
      options: FirebaseOptions(
        apiKey: config.firebaseApiKey,
        appId: config.firebaseAppId,
        messagingSenderId: config.firebaseSenderId,
        projectId: config.firebaseProjectId,
      ),
    );
  } catch (error) {
    AppLog.failure('push_unavailable', error);
    return null;
  }
  await _startForegroundAlerts();
  return FirebasePushTokenSource();
}

/// Alerts arriving while the app is open. A failure here leaves background
/// notifications, which Android shows by itself, untouched.
Future<void> _startForegroundAlerts() async {
  try {
    final presenter = LocalAlertPresenter();
    if (!await presenter.initialize()) return;
    ForegroundAlerts(
      incoming: FirebaseMessaging.onMessage.map(
        (message) => IncomingAlert(
          title: message.notification?.title,
          body: message.notification?.body,
        ),
      ),
      presenter: presenter,
    ).start();
  } catch (error) {
    AppLog.failure('foreground_alerts_unavailable', error);
  }
}
