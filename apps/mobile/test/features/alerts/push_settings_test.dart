import 'package:bayti/app/sign_out.dart';
import 'package:bayti/features/alerts/domain/push_registration.dart';
import 'package:bayti/features/alerts/presentation/notification_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump.dart';
import '../../support/push_fake.dart';
import '../../support/scope.dart';

void main() {
  late RecordingNotificationRepository repository;
  late FakePushTokenSource source;
  late FakePushDeviceStore store;
  late PushRegistration push;

  setUp(() {
    repository = RecordingNotificationRepository();
    source = FakePushTokenSource();
    store = FakePushDeviceStore();
    push = PushRegistration(
      repository: repository,
      source: source,
      store: store,
      currentUserId: () => 'user-1',
    );
  });
  tearDown(() => push.stop());

  Future<void> show(
    WidgetTester tester, {
    bool withPush = true,
    double scale = 1,
  }) => pumpScreen(
    tester,
    NotificationSettingsPage(
      scope: testScope(
        notificationPreferences: repository,
        pushRegistration: withPush ? push : null,
      ),
    ),
    textScale: scale,
  );

  Future<void> tapEnable(WidgetTester tester) async {
    final button = find.byKey(const Key('push-enable'));
    await tester.scrollUntilVisible(
      button,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'turning alerts on registers this phone and says sending is not live yet',
    (tester) async {
      await show(tester);
      expect(source.prompts, 0, reason: 'no prompt before the user asks');

      await tapEnable(tester);

      expect(source.prompts, 1);
      expect(repository.registrations, hasLength(1));
      expect(find.textContaining('سُجّل هذا الجهاز للتنبيهات'), findsOneWidget);
      expect(find.textContaining('لم يُشغَّل بعد'), findsWidgets);
    },
  );

  testWidgets('a refused permission is explained and nothing is registered', (
    tester,
  ) async {
    source.afterPrompt = PushPermission.denied;
    await show(tester);
    await tapEnable(tester);

    expect(repository.registrations, isEmpty);
    expect(find.textContaining('لم يُسمح بالإشعارات'), findsOneWidget);
  });

  testWidgets('a build without Firebase says phone alerts are not set up', (
    tester,
  ) async {
    await show(tester, withPush: false);
    final note = find.byKey(const Key('push-unavailable'));
    await tester.scrollUntilVisible(
      note,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(note, findsOneWidget);
    expect(find.byKey(const Key('push-enable')), findsNothing);
  });

  testWidgets('turning alerts on works at 200% text', (tester) async {
    await show(tester, scale: 2);
    await tapEnable(tester);
    expect(tester.takeException(), isNull);
    expect(repository.registrations, hasLength(1));
  });

  test('signing out stops re-sending the token and keeps the opt-in for the next sign-in', () async {
    await push.enable();
    var signedOut = false;
    await signOutClearingDeviceCopies(
      testScope(pushRegistration: push).ports,
      () async => signedOut = true,
    );

    source.refreshes.add('rotated-${'z' * 40}');
    await Future<void>.delayed(Duration.zero);

    expect(signedOut, isTrue);
    expect(repository.registrations, hasLength(1));
    expect(store.enabled, {'user-1'});
  });
}
