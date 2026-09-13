import 'package:bayti/core/failure.dart';
import 'package:bayti/features/alerts/domain/notification_preferences.dart';
import 'package:bayti/features/alerts/presentation/notification_settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/notification_preferences_fake.dart';
import '../../support/scope.dart';

void main() {
  test(
    'Arabic and English thresholds normalize; invalid values never save',
    () {
      expect(parseReminderThresholds('٧، ٩٠،٣٠'), [90, 30, 7]);
      expect(parseReminderThresholds(''), isEmpty);
      for (final value in [
        '7,7',
        '-1',
        '366',
        '1.5',
        '7,',
        'a',
        '0,1,2,3,4,5,6,7,8',
      ]) {
        expect(parseReminderThresholds(value), isNull, reason: value);
      }
    },
  );
  Future<void> show(
    WidgetTester tester,
    FakeNotificationPreferencesRepository repo, {
    double scale = 1,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: NotificationSettingsPage(
          scope: testScope(notificationPreferences: repo),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    // The screen's intro header pushes the buttons below the fold, where the
    // list has not built them yet; scroll until built, then centre it.
    await tester.scrollUntilVisible(
      find.text(label),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await Scrollable.ensureVisible(
      tester.element(find.text(label)),
      alignment: 0.5,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'own registered device can be disabled and its token is never displayed',
    (tester) async {
      final repo = FakeNotificationPreferencesRepository()
        ..registeredDevices = [
          NotificationDevice(
            id: 'd1',
            platform: 'android',
            lastSeen: DateTime(2026, 9, 13),
            active: true,
          ),
        ];
      await show(tester, repo, scale: 2);
      await tap(tester, 'أجهزة التنبيهات');
      // scrollUntilVisible stopped as soon as the card was built inside the
      // cache extent, which is not the same as on screen; the tap then missed.
      final revoke = find.byKey(const ValueKey('revoke-device-d1'));
      await tester.ensureVisible(revoke);
      await tester.pumpAndSettle();
      await tester.tap(revoke);
      await tester.pumpAndSettle();
      expect(
        repo.revokedDevices,
        isEmpty,
        reason: 'nothing is stopped before the user confirms',
      );
      await tester.tap(find.byKey(const Key('confirm-revoke-device')));
      await tester.pumpAndSettle();
      expect(repo.revokedDevices, ['d1']);
      final stopped = find.text('التنبيهات متوقفة لهذا الجهاز');
      await tester.ensureVisible(stopped);
      await tester.pumpAndSettle();
      expect(stopped, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('acceptance is distinguished from phone delivery', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository()
      ..counts = {'accepted': 2, 'uncertain': 1};
    await show(tester, repo);
    await tap(tester, 'حالة التذكيرات');
    await tester.scrollUntilVisible(
      find.text('قبلتها خدمة الإشعارات'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('قبلتها خدمة الإشعارات'), findsOneWidget);
    expect(find.text('نتيجة الإرسال غير مؤكدة'), findsOneWidget);
  });

  testWidgets('saves normalized values with the loaded revision', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository()
      ..value = const NotificationPreferences(revision: 8);
    await show(tester, repo);
    await tester.enterText(
      find.byKey(const Key('reminder-thresholds')),
      '٣٠،٧',
    );
    await tap(tester, 'حفظ الإعدادات');
    expect(repo.value.thresholds, [30, 7]);
    expect(repo.value.revision, 8);
    expect(find.byKey(const Key('preferences-saved')), findsOneWidget);
  });
  testWidgets('cancelling the confirmation keeps the device active', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository()
      ..registeredDevices = [
        NotificationDevice(
          id: 'd1',
          platform: 'ios',
          lastSeen: DateTime(2026, 9, 13),
          active: true,
        ),
      ];
    await show(tester, repo);
    await tap(tester, 'أجهزة التنبيهات');
    final revoke = find.byKey(const ValueKey('revoke-device-d1'));
    await tester.ensureVisible(revoke);
    await tester.pumpAndSettle();
    await tester.tap(revoke);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(repo.revokedDevices, isEmpty);
    expect(revoke, findsOneWidget);
  });

  testWidgets('the saved notice is on screen where the user pressed save', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository();
    await show(tester, repo, scale: 2);
    await tap(tester, 'حفظ الإعدادات');
    final notice = find.byKey(const Key('preferences-saved'));
    expect(notice, findsOneWidget);
    // Built is not enough: the notice must be inside the visible viewport.
    final viewport = tester.getRect(find.byType(Scaffold));
    expect(viewport.overlaps(tester.getRect(notice)), isTrue);
  });

  testWidgets('invalid draft never reaches repository', (tester) async {
    final repo = FakeNotificationPreferencesRepository();
    await show(tester, repo);
    await tester.enterText(find.byKey(const Key('reminder-thresholds')), '7,7');
    await tap(tester, 'حفظ الإعدادات');
    expect(repo.saves, 0);
  });
  testWidgets('failed save retains draft and permits explicit retry', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository();
    await show(tester, repo);
    await tester.enterText(find.byKey(const Key('reminder-thresholds')), '14');
    repo.failure = const AppFailure(FailureCode.unavailable);
    await tap(tester, 'حفظ الإعدادات');
    expect(find.byKey(const Key('preferences-saved')), findsNothing);
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('reminder-thresholds')))
          .controller!
          .text,
      '14',
    );
    repo.failure = null;
    await tap(tester, 'حفظ الإعدادات');
    expect(repo.value.thresholds, [14]);
  });
  testWidgets('Arabic settings support 200% text and an empty preview', (
    tester,
  ) async {
    final repo = FakeNotificationPreferencesRepository();
    await show(tester, repo, scale: 2);
    expect(tester.takeException(), isNull);
    await tap(tester, 'معاينة بالإعدادات المحفوظة');
    await tester.scrollUntilVisible(
      find.text('لا توجد مواعيد قادمة وفق الإعدادات المحفوظة.'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('لا توجد مواعيد قادمة وفق الإعدادات المحفوظة.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
