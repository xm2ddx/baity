import 'package:bayti/core/failure.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/presentation/emergency_page.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:bayti/features/homes/presentation/home_detail_page.dart';
import 'package:bayti/l10n/app_text.dart';
import 'package:bayti/l10n/emergency_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/emergency_fake.dart';
import '../../support/pump.dart';
import '../../support/scope.dart';

void main() {
  late FakeEmergencyRepository emergency;

  setUp(() => emergency = FakeEmergencyRepository());

  Future<void> pumpPage(
    WidgetTester tester, {
    HomeRole role = HomeRole.owner,
    double scale = 1,
  }) => pumpScreen(
    tester,
    EmergencyPage(
      scope: testScope(role: role, emergency: emergency),
    ),
    textScale: scale,
  );

  /// Built is not the same as on screen: scroll it into view before tapping.
  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder finder) =>
      tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).first,
      );

  testWidgets(
    'an empty record says so and points to local emergency services',
    (tester) async {
      await pumpPage(tester);
      expect(find.text(EmergencyText.immediateDanger), findsOneWidget);
      expect(find.text(EmergencyText.emptyTitle), findsOneWidget);
      await scrollTo(tester, find.text(EmergencyText.noContacts));
      expect(find.text(EmergencyText.noContacts), findsOneWidget);
    },
  );

  testWidgets('recorded facts are shown and missing ones say "not recorded"', (
    tester,
  ) async {
    emergency.snapshot = EmergencySnapshot(
      information: fakeInformation(extinguishers: const ['المطبخ', 'الممر']),
      contacts: const [],
      canManageContacts: true,
    );
    await pumpPage(tester);
    expect(find.text('خلف باب المطبخ'), findsOneWidget);
    expect(find.text('المطبخ\nالممر'), findsOneWidget);
    expect(find.text(EmergencyText.notRecorded), findsWidgets);
    expect(find.text(EmergencyText.emptyTitle), findsNothing);
  });

  testWidgets('a policy the member cannot open is restricted, not missing', (
    tester,
  ) async {
    emergency.snapshot = EmergencySnapshot(
      information: fakeInformation(restricted: true),
      contacts: const [],
      canManageContacts: false,
    );
    await pumpPage(tester, role: HomeRole.member);
    await scrollTo(tester, find.text(EmergencyText.insuranceRestricted));
    expect(find.text(EmergencyText.insuranceRestricted), findsOneWidget);
    expect(find.text(EmergencyText.insuranceNone), findsNothing);
  });

  testWidgets('a viewer is told it is not available and offered no controls', (
    tester,
  ) async {
    emergency.snapshot = null;
    await pumpPage(tester, role: HomeRole.viewer);
    expect(find.text(EmergencyText.notAvailableForRole), findsOneWidget);
    expect(find.text(EmergencyText.emptyTitle), findsNothing);
    expect(find.byKey(const Key('emergency-edit-information')), findsNothing);
    expect(find.byKey(const Key('emergency-add-contact')), findsNothing);
  });

  testWidgets('a member can edit but is shown no add or delete for contacts', (
    tester,
  ) async {
    emergency.snapshot = EmergencySnapshot(
      information: null,
      contacts: [fakeContact('c1')],
      canManageContacts: false,
    );
    await pumpPage(tester, role: HomeRole.member);
    final edit = find.byKey(const Key('emergency-edit-contact-c1'));
    await scrollTo(tester, edit);
    // The card is on screen, so an absent control is really absent.
    expect(edit, findsOneWidget);
    expect(find.byKey(const Key('emergency-delete-contact-c1')), findsNothing);
    expect(find.byKey(const Key('emergency-add-contact')), findsNothing);
    expect(find.byKey(const Key('emergency-edit-information')), findsOneWidget);
  });

  testWidgets('phone numbers read left to right inside Arabic text', (
    tester,
  ) async {
    emergency.snapshot = EmergencySnapshot(
      information: null,
      contacts: [fakeContact('c1', phone: '+966551234567')],
      canManageContacts: true,
    );
    await pumpPage(tester);
    final phone = find.byKey(const Key('emergency-phone-c1'));
    await scrollTo(tester, phone);
    final text = tester.widget<Text>(phone);
    expect(text.data, '+966551234567');
    expect(text.textDirection, TextDirection.ltr);
  });

  testWidgets('editing saves the typed locations and returns to the record', (
    tester,
  ) async {
    await pumpPage(tester);
    await tapVisible(
      tester,
      find.byKey(const Key('emergency-edit-information')),
    );
    await tester.enterText(
      find.byKey(const Key('emergency-main-breaker')),
      'خلف باب المطبخ',
    );
    await tester.enterText(
      find.byKey(const Key('emergency-extinguishers')),
      'المطبخ\n\nالممر',
    );
    await tapVisible(
      tester,
      find.byKey(const Key('emergency-save-information')),
    );

    final saved = emergency.savedInformation.single;
    expect(saved.revision, 0);
    expect(saved.draft.extinguisherLocations, ['المطبخ', 'الممر']);
    expect(find.byKey(const Key('emergency-save-information')), findsNothing);
    expect(find.text('خلف باب المطبخ'), findsOneWidget);
  });

  testWidgets('a repeated location is refused in the form', (tester) async {
    await pumpPage(tester);
    await tapVisible(
      tester,
      find.byKey(const Key('emergency-edit-information')),
    );
    await tester.enterText(
      find.byKey(const Key('emergency-smoke-alarms')),
      'الممر\nالممر',
    );
    await tapVisible(
      tester,
      find.byKey(const Key('emergency-save-information')),
    );
    expect(find.text(EmergencyText.locationsInvalid), findsOneWidget);
    expect(emergency.savedInformation, isEmpty);
  });

  testWidgets('a failed save keeps the editor open with what was typed', (
    tester,
  ) async {
    await pumpPage(tester);
    await tapVisible(
      tester,
      find.byKey(const Key('emergency-edit-information')),
    );
    await tester.enterText(
      find.byKey(const Key('emergency-water-shutoff')),
      'تحت الدرج',
    );
    emergency.failuresRemaining = 1;
    final save = find.byKey(const Key('emergency-save-information'));
    await tapVisible(tester, save);

    expect(save, findsOneWidget);
    expect(find.text('تحت الدرج'), findsOneWidget);
    expect(find.text(failureMessage(Exception('transient'))), findsOneWidget);

    await tapVisible(tester, save);
    expect(save, findsNothing, reason: 'the retry saved and closed the editor');
  });

  testWidgets('adding a contact refuses a number that cannot be dialled', (
    tester,
  ) async {
    await pumpPage(tester);
    final add = find.byKey(const Key('emergency-add-contact'));
    await scrollTo(tester, add);
    await tapVisible(tester, add);
    await tester.enterText(
      find.byKey(const Key('emergency-contact-name')),
      'الدفاع المدني',
    );
    await tester.enterText(
      find.byKey(const Key('emergency-contact-phone')),
      '12',
    );
    await tester.tap(find.byKey(const Key('emergency-contact-submit')));
    await tester.pumpAndSettle();
    expect(find.text(EmergencyText.contactPhoneInvalid), findsOneWidget);
    expect(emergency.sentPhones, isEmpty);

    await tester.enterText(
      find.byKey(const Key('emergency-contact-phone')),
      '٩٩٨',
    );
    await tester.tap(find.byKey(const Key('emergency-contact-submit')));
    await tester.pumpAndSettle();
    expect(emergency.sentPhones, ['998']);
    expect(find.byKey(const Key('emergency-contact-submit')), findsNothing);
  });

  testWidgets('deleting a contact asks first; cancelling keeps it', (
    tester,
  ) async {
    emergency.snapshot = EmergencySnapshot(
      information: null,
      contacts: [fakeContact('c1')],
      canManageContacts: true,
    );
    await pumpPage(tester);
    final delete = find.byKey(const Key('emergency-delete-contact-c1'));
    await scrollTo(tester, delete);
    await tapVisible(tester, delete);
    expect(find.text(EmergencyText.deleteWarning), findsOneWidget);

    await tester.tap(find.text(AppText.cancel));
    await tester.pumpAndSettle();
    expect(emergency.deleted, isEmpty);

    await tapVisible(tester, delete);
    await tester.tap(find.byKey(const Key('emergency-confirm-delete')));
    await tester.pumpAndSettle();
    expect(emergency.deleted, ['c1']);
  });

  testWidgets('the record survives the largest font setting', (tester) async {
    emergency.snapshot = EmergencySnapshot(
      information: fakeInformation(
        instructions: 'افصل الكهرباء أولًا ثم اتصل بالدفاع المدني',
        extinguishers: const ['المطبخ'],
      ),
      contacts: [
        fakeContact('c1'),
        fakeContact(
          'c2',
          name: 'أبو خالد',
          phone: '+966551234567',
          kind: EmergencyContactKind.buildingManagement,
        ),
      ],
      canManageContacts: true,
    );
    await pumpPage(tester, scale: 2);
    expect(tester.takeException(), isNull);
    await scrollTo(tester, find.byKey(const Key('emergency-phone-c2')));
    expect(tester.takeException(), isNull);
  });

  group('home screen', () {
    testWidgets('emergency information comes first and opens the record', (
      tester,
    ) async {
      await pumpScreen(
        tester,
        HomeDetailPage(scope: testScope(emergency: emergency)),
      );
      final tile = find.byKey(const Key('home-emergency'));
      final attention = find.byKey(const Key('home-attention'));
      expect(tile, findsOneWidget);
      expect(
        tester.getTopLeft(tile).dy,
        lessThan(tester.getTopLeft(attention).dy),
      );

      await tapVisible(tester, tile);
      expect(find.byType(EmergencyPage), findsOneWidget);
    });

    testWidgets('a viewer cannot open it', (tester) async {
      await pumpScreen(
        tester,
        HomeDetailPage(
          scope: testScope(role: HomeRole.viewer, emergency: emergency),
        ),
      );
      final tile = tester.widget<ListTile>(
        find.byKey(const Key('home-emergency')),
      );
      expect(tile.onTap, isNull);
    });
  });
}
