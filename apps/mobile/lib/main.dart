import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/app_config.dart';
import 'app/app_dependencies.dart';
import 'app/app_theme.dart';
import 'app/app_version.dart';
import 'app/bayti_app.dart';
import 'app/error_report_sink.dart';
import 'app/push_bootstrap.dart';
import 'core/logging/app_log.dart';
import 'core/logging/error_reporter.dart';
import 'features/auth/data/secure_pkce_storage.dart';
import 'features/auth/data/secure_session_storage.dart';
import 'l10n/app_text.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final errorReporter = ErrorReporter(
    appVersion: appVersion,
    platform: defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
  );
  FlutterError.onError = (details) {
    AppLog.failure('flutter_error', details.exception);
    errorReporter.record('flutter_error', details.exception);
    // Outside debug builds Flutter prints the raw exception text to the device
    // log, and that text can carry what the user typed. Full detail stays in
    // debug; release keeps only the allowlisted line above.
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, _) {
    AppLog.failure('uncaught_error', error);
    errorReporter.record('uncaught_error', error);
    return true;
  };

  final config = AppConfig.fromEnvironment();
  if (!config.isComplete) {
    AppLog.event('startup_configuration_missing');
    runApp(const _ConfigurationErrorApp());
    return;
  }

  // Android defaults to AES-GCM with RSA key wrapping in the keystore. On Apple
  // platforms the session must not sync to iCloud or migrate to another device.
  const storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      synchronizable: false,
    ),
  );
  await Supabase.initialize(
    url: config.supabaseUrl,
    publishableKey: config.supabasePublishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: SecureSessionStorage(storage),
      pkceAsyncStorage: SecurePkceStorage(storage),
      // No auth deep link is published in this phase; the OTP code is entered in
      // the app, so link handling stays off to keep that surface closed (§37).
      detectSessionInUri: false,
    ),
  );
  // Reports wait in memory and go out only with a signed-in session.
  errorReporter.attach(supabaseErrorReportSend(Supabase.instance.client));
  final push = await startPush(config);
  AppLog.event('startup_ready');
  runApp(
    BaytiApp(
      dependencies: AppDependencies.supabase(
        Supabase.instance.client,
        config: config,
        push: push,
      ),
    ),
  );
}

/// Shown when the build carries no backend configuration. Failing visibly beats
/// starting with a placeholder endpoint.
class _ConfigurationErrorApp extends StatelessWidget {
  const _ConfigurationErrorApp();

  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: const Scaffold(
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Text(
              AppText.configurationMissing,
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    ),
  );
}
