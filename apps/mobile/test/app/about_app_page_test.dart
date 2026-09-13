import 'dart:io';

import 'package:bayti/app/about_app_page.dart';
import 'package:bayti/features/auth/presentation/auth_controller.dart';
import 'package:bayti/features/auth/presentation/sign_in_page.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes.dart';
import '../support/pump.dart';

class _RetryBundle extends CachingAssetBundle {
  int attempts = 0;
  @override
  Future<ByteData> load(String key) => throw UnimplementedError();
  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    expect(key, 'assets/fonts/amiri/OFL.txt');
    attempts++;
    if (attempts == 1) throw StateError('internal-path-not-for-display');
    return 'Recovered bundled license';
  }
}

void main() {
  testWidgets('bundled Amiri license is displayed verbatim and LTR at 200%', (
    tester,
  ) async {
    final original = File('assets/fonts/amiri/OFL.txt').readAsStringSync();
    await pumpScreen(tester, const AboutAppPage(), textScale: 2);
    final link = find.byKey(const Key('app-amiri-license'));
    await tester.scrollUntilVisible(link, 200);
    await tester.pumpAndSettle();
    await Scrollable.ensureVisible(tester.element(link), alignment: 0.5);
    await tester.pumpAndSettle();
    await tester.tap(link);
    await tester.pumpAndSettle();
    final text = tester.widget<SelectableText>(
      find.byKey(const Key('amiri-license-text')),
    );
    expect(text.data, original);
    expect(text.textDirection, TextDirection.ltr);
    expect(original, contains('SIL OPEN FONT LICENSE'));
    expect(tester.takeException(), isNull);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(AboutAppPage), findsOneWidget);
  });

  testWidgets(
    'failed local license load has a safe retry instead of raw details',
    (tester) async {
      final bundle = _RetryBundle();
      await pumpScreen(
        tester,
        DefaultAssetBundle(bundle: bundle, child: const AmiriLicensePage()),
      );
      expect(find.text(AppText.licenseUnavailable), findsOneWidget);
      expect(find.textContaining('internal-path'), findsNothing);
      await tester.tap(find.text(AppText.retry));
      await tester.pumpAndSettle();
      expect(find.text('Recovered bundled license'), findsOneWidget);
      expect(bundle.attempts, 2);
    },
  );

  testWidgets('about and licenses are reachable before authentication', (
    tester,
  ) async {
    final repo = FakeAuthRepository();
    final auth = AuthController(repo);
    addTearDown(auth.dispose);
    await pumpScreen(tester, SignInPage(controller: auth));
    await tester.tap(find.byKey(const Key('sign-in-about')));
    await tester.pumpAndSettle();
    expect(find.byType(AboutAppPage), findsOneWidget);
    expect(repo.requestedCodes, isEmpty);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign-in-email-field')), findsOneWidget);
  });

  testWidgets('about page opens the bundled package license browser', (
    tester,
  ) async {
    await pumpScreen(tester, const AboutAppPage());
    await tester.tap(find.byKey(const Key('app-package-licenses')));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
  });
}
