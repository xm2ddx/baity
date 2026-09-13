import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/logging/app_log.dart';
import '../features/alerts/data/firebase_push_token_source.dart';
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
    return FirebasePushTokenSource();
  } catch (error) {
    AppLog.failure('push_unavailable', error);
    return null;
  }
}
