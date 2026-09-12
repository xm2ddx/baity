import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import '../features/assets/domain/asset_repository.dart';
import '../features/warranties/domain/warranty_repository.dart';
import '../features/auth/presentation/auth_controller.dart';
import '../features/auth/presentation/sign_in_page.dart';
import '../features/homes/domain/home_repository.dart';
import '../features/homes/presentation/homes_page.dart';
import '../l10n/app_text.dart';
import 'app_dependencies.dart';
import 'app_theme.dart';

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
    home: SessionGate(
      auth: _auth,
      homeRepository: widget.dependencies.homeRepository,
      assetRepository: widget.dependencies.assetRepository,
      warrantyRepository: widget.dependencies.warrantyRepository,
    ),
  );
}

/// Routes on session presence only. A local session is convenience; every read
/// and command is re-authorized on the server, so a stale gate cannot grant data.
class SessionGate extends StatelessWidget {
  const SessionGate({
    required this.auth,
    required this.homeRepository,
    required this.assetRepository,
    required this.warrantyRepository,
    super.key,
  });

  final AuthController auth;
  final HomeRepository homeRepository;
  final AssetRepository assetRepository;
  final WarrantyRepository warrantyRepository;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) => auth.userId == null
        ? SignInPage(controller: auth)
        : HomesPage(
            key: ValueKey(auth.userId),
            repository: homeRepository,
            assetRepository: assetRepository,
            warrantyRepository: warrantyRepository,
            onSignOut: auth.signOut,
          ),
  );
}
