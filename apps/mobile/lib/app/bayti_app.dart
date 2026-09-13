import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/account/presentation/account_deletion_page.dart';
import '../features/alerts/domain/push_registration.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/homes/presentation/homes_page.dart';
import '../l10n/app_text.dart';
import 'app_dependencies.dart';
import 'app_theme.dart';
import 'home_scope.dart';
import 'sign_out.dart';

/// Root widget. Arabic is the only shipped locale, so the whole tree is RTL by
/// locale rather than by a hardcoded Directionality wrapper.
class BaytiApp extends StatefulWidget {
  const BaytiApp({required this.dependencies, super.key});

  final AppDependencies dependencies;

  @override
  State<BaytiApp> createState() => _BaytiAppState();
}

class _BaytiAppState extends State<BaytiApp> {
  late final AuthController _auth = AuthController(
    widget.dependencies.authRepository,
  );

  @override
  void dispose() {
    _auth.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: AppText.appName,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: SessionGate(auth: _auth, ports: widget.dependencies.homePorts),
  );
}

/// Routes on session presence only. A local session is convenience; every read
/// and command is re-authorized on the server, so a stale gate cannot grant data.
class SessionGate extends StatelessWidget {
  const SessionGate({required this.auth, required this.ports, super.key});

  final AuthController auth;
  final HomePorts ports;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) {
      if (auth.userId == null) return SignInPage(controller: auth);
      Future<void> signOut() =>
          signOutClearingDeviceCopies(ports, auth.signOut);
      return _ResumePush(
        key: ValueKey(auth.userId),
        push: ports.pushRegistration,
        // An account scheduled for deletion sees only its pending screen.
        child: AccountGate(
          account: ports.account,
          onSignOut: signOut,
          child: HomesPage(ports: ports, onSignOut: signOut),
        ),
      );
    },
  );
}

/// Once per signed-in account: re-registers this phone for alerts if that
/// account turned them on here. It never prompts; the settings screen does.
class _ResumePush extends StatefulWidget {
  const _ResumePush({required this.push, required this.child, super.key});

  final PushRegistration? push;
  final Widget child;

  @override
  State<_ResumePush> createState() => _ResumePushState();
}

class _ResumePushState extends State<_ResumePush> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.push?.resume());
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
