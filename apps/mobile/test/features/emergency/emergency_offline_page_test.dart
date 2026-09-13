import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/presentation/emergency_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:bayti/l10n/emergency_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/emergency_fake.dart';
import '../../support/emergency_offline_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeEmergencyRepository emergency;
  late FakeEmergencyOfflineStore store;
  late FakeMonotonicClock clock;

  setUp(() {
    emergency = FakeEmergencyRepository()
      ..snapshot = EmergencySnapshot(
        information: fakeInformation(mainBreaker: 'خلف باب المطبخ'),
        contacts: [fakeContact('c1')],
        canManageContacts: true,
      );
    store = FakeEmergencyOfflineStore();
    clock = FakeMonotonicClock();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    bool withOffline = true,
    double scale = 1,
  }) => pumpScreen(
    tester,
    EmergencyPage(
      scope: testScope(
        role: HomeRole.owner,
        emergency: emergency,
        emergencyOffline: withOffline
            ? fakeOfflineServices(store: store, clock: clock)
            : null,
      ),
    ),
    textScale: scale,
  );

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('turning the offline copy on asks for consent first', (
    tester,
  ) async {
    await pumpPage(tester);
    final toggle = find.byKey(const Key('emergency-offline-switch'));
    await scrollTo(tester, toggle);

    await tapVisible(tester, toggle);
    expect(find.text(EmergencyText.offlineConsentTitle), findsOneWidget);
    await tester.tap(find.text(AppText.cancel));
    await tester.pumpAndSettle();
    expect(store.copies, isEmpty, reason: 'cancelling saves nothing');

    await tapVisible(tester, toggle);
    await tester.tap(find.byKey(const Key('emergency-offline-confirm')));
    await tester.pumpAndSettle();

    expect(store.copies, hasLength(1));
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
  });

  testWidgets('offline, the saved copy is shown with a warning and no edits', (
    tester,
  ) async {
    await pumpPage(tester);
    final toggle = find.byKey(const Key('emergency-offline-switch'));
    await scrollTo(tester, toggle);
    await tapVisible(tester, toggle);
    await tester.tap(find.byKey(const Key('emergency-offline-confirm')));
    await tester.pumpAndSettle();

    emergency.failuresRemaining = 1;
    await pumpScreen(
      tester,
      EmergencyPage(
        key: const ValueKey('reopened'),
        scope: testScope(
          emergency: emergency,
          emergencyOffline: fakeOfflineServices(store: store, clock: clock),
        ),
      ),
    );

    expect(find.byKey(const Key('emergency-offline-banner')), findsOneWidget);
    expect(find.text('خلف باب المطبخ'), findsOneWidget);
    expect(find.byKey(const Key('emergency-edit-information')), findsNothing);
    expect(find.byKey(const Key('emergency-add-contact')), findsNothing);
  });

  testWidgets('a copy locked by a restart says why, and shows nothing', (
    tester,
  ) async {
    await pumpPage(tester);
    final toggle = find.byKey(const Key('emergency-offline-switch'));
    await scrollTo(tester, toggle);
    await tapVisible(tester, toggle);
    await tester.tap(find.byKey(const Key('emergency-offline-confirm')));
    await tester.pumpAndSettle();

    clock.restart();
    emergency.failuresRemaining = 1;
    await pumpScreen(
      tester,
      EmergencyPage(
        key: const ValueKey('after-restart'),
        scope: testScope(
          emergency: emergency,
          emergencyOffline: fakeOfflineServices(store: store, clock: clock),
        ),
      ),
    );

    expect(find.text(EmergencyText.offlineLockedRestarted), findsOneWidget);
    expect(find.text('خلف باب المطبخ'), findsNothing);
  });

  testWidgets(
    'without a trusted clock the page says the option is Android-only',
    (tester) async {
      clock.value = null;
      await pumpPage(tester);
      await scrollTo(tester, find.text(EmergencyText.offlineUnsupported));
      expect(find.text(EmergencyText.offlineUnsupported), findsOneWidget);
      expect(find.byKey(const Key('emergency-offline-switch')), findsNothing);
    },
  );

  testWidgets(
    'without offline services the page still says it needs a connection',
    (tester) async {
      await pumpPage(tester, withOffline: false);
      await scrollTo(tester, find.text(EmergencyText.needsConnection));
      expect(find.text(EmergencyText.needsConnection), findsOneWidget);
    },
  );

  testWidgets('the offline banner survives the largest font setting', (
    tester,
  ) async {
    await pumpPage(tester);
    final toggle = find.byKey(const Key('emergency-offline-switch'));
    await scrollTo(tester, toggle);
    await tapVisible(tester, toggle);
    await tester.tap(find.byKey(const Key('emergency-offline-confirm')));
    await tester.pumpAndSettle();

    emergency.failuresRemaining = 1;
    await pumpScreen(
      tester,
      EmergencyPage(
        key: const ValueKey('large-font'),
        scope: testScope(
          emergency: emergency,
          emergencyOffline: fakeOfflineServices(store: store, clock: clock),
        ),
      ),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('emergency-offline-banner')), findsOneWidget);
  });
}
