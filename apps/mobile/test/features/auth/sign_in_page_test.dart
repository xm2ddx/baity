import 'package:bayti/features/auth/presentation/auth_controller.dart';
import 'package:bayti/features/auth/presentation/sign_in_page.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/pump.dart';

void main() {
  late FakeAuthRepository repository;
  late AuthController controller;

  setUp(() {
    repository = FakeAuthRepository();
    controller = AuthController(repository);
  });

  tearDown(() async {
    controller.dispose();
    await repository.close();
  });

  Future<void> pumpSignIn(WidgetTester tester, {double textScale = 1}) =>
      pumpScreen(
        tester,
        SignInPage(controller: controller),
        textScale: textScale,
      );

  testWidgets('renders right to left with only the email step visible', (
    tester,
  ) async {
    await pumpSignIn(tester);
    final context = tester.element(find.byType(SignInPage));
    expect(Directionality.of(context), TextDirection.rtl);
    expect(find.byKey(const Key('sign-in-email-field')), findsOneWidget);
    expect(find.byKey(const Key('sign-in-code-field')), findsNothing);
    expect(find.text(AppText.sendCode), findsOneWidget);
  });

  testWidgets('sending a code reveals the code step and keeps the address', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await tester.enterText(
      find.byKey(const Key('sign-in-email-field')),
      'owner@example.test',
    );
    await tester.tap(find.byKey(const Key('sign-in-submit')));
    await tester.pumpAndSettle();
    expect(repository.requestedCodes, ['owner@example.test']);
    expect(find.byKey(const Key('sign-in-code-field')), findsOneWidget);
    expect(find.text(AppText.resendCode), findsOneWidget);
  });

  testWidgets('a rejected address is announced instead of silently ignored', (
    tester,
  ) async {
    await pumpSignIn(tester);
    await tester.enterText(
      find.byKey(const Key('sign-in-email-field')),
      'broken',
    );
    await tester.tap(find.byKey(const Key('sign-in-submit')));
    await tester.pumpAndSettle();
    expect(repository.requestedCodes, isEmpty);
    final announced = tester
        .widgetList<Semantics>(find.byType(Semantics))
        .where((semantics) => semantics.properties.liveRegion ?? false);
    expect(announced, isNotEmpty);
  });

  testWidgets('survives a large font setting without overflowing', (
    tester,
  ) async {
    await pumpSignIn(tester, textScale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text(AppText.appName), findsOneWidget);
  });
}
