import 'package:bayti/core/failure.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';
import 'package:bayti/features/emergency/presentation/emergency_controller.dart';
import 'package:bayti/features/homes/domain/home.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/emergency_fake.dart';

void main() {
  late FakeEmergencyRepository repository;

  setUp(() => repository = FakeEmergencyRepository());

  EmergencyController controllerFor(HomeRole role) => EmergencyController(
    repository: repository,
    home: Home(id: 'home-1', name: 'فيلا الرياض', role: role, revision: 1),
  );

  group('normalizePhone', () {
    test('Arabic and Persian digits and formatting become what was meant', () {
      expect(normalizePhone('٩٩٨'), '998');
      expect(normalizePhone('۰۵۵ ۱۲۳ ۴۵۶۷'), '0551234567');
      expect(normalizePhone('+966 (55) 123-4567'), '+966551234567');
    });

    test('anything that cannot be dialled is refused, never corrected', () {
      for (final value in [
        '',
        'abc',
        '12',
        '++966551234567',
        '0555+1234',
        '1234567890123456',
        '05x5',
      ]) {
        expect(normalizePhone(value), isNull, reason: value);
      }
    });
  });

  test('locations: one per line; repeats and overlong lines are refused', () {
    expect(parseLocations(' المطبخ \n\nالممر', max: 10), ['المطبخ', 'الممر']);
    expect(parseLocations('', max: 10), isEmpty);
    expect(parseLocations('المطبخ\nالمطبخ', max: 10), isNull);
    expect(parseLocations('أ' * 121, max: 10), isNull);
    expect(
      parseLocations(List.generate(11, (i) => 'موقع $i').join('\n'), max: 10),
      isNull,
    );
  });

  test('a failed load never reads as "nothing recorded"', () async {
    final controller = controllerFor(HomeRole.owner);
    repository.failuresRemaining = 1;

    expect(await controller.load(), isFalse);
    expect(controller.loaded, isFalse);
    expect(controller.snapshot, isNull);
    expect(controller.error, isNotNull);

    expect(await controller.load(), isTrue);
    expect(controller.loaded, isTrue);
    expect(controller.error, isNull);
  });

  test('no record for this user is a denial, not an empty home', () async {
    repository.snapshot = null;
    final controller = controllerFor(HomeRole.viewer);
    await controller.load();

    expect(controller.denied, isTrue);
    expect(controller.canEditInformation, isFalse);
    expect(controller.canManageContacts, isFalse);
    expect(
      await controller.saveInformation(
        const EmergencyDraft(mainBreakerLocation: 'x'),
      ),
      isFalse,
    );
    expect(repository.savedInformation, isEmpty);
  });

  test('nothing is saved before the record has been read', () async {
    final controller = controllerFor(HomeRole.owner);
    expect(
      await controller.saveInformation(
        const EmergencyDraft(mainBreakerLocation: 'x'),
      ),
      isFalse,
    );
    expect(repository.savedInformation, isEmpty);
  });

  test('the first save sends revision 0, the next the stored one', () async {
    final controller = controllerFor(HomeRole.member);
    await controller.load();

    expect(
      await controller.saveInformation(
        const EmergencyDraft(mainBreakerLocation: 'خلف باب المطبخ'),
      ),
      isTrue,
    );
    expect(
      await controller.saveInformation(
        const EmergencyDraft(mainBreakerLocation: 'بجانب الدرج'),
      ),
      isTrue,
    );

    expect(repository.savedInformation.map((s) => s.revision), [0, 1]);
    expect(
      controller.snapshot!.information!.mainBreakerLocation,
      'بجانب الدرج',
    );
  });

  test('a conflicting save says the record changed and keeps it', () async {
    repository.snapshot = EmergencySnapshot(
      information: fakeInformation(revision: 3),
      contacts: const [],
      canManageContacts: true,
    );
    final controller = controllerFor(HomeRole.owner);
    await controller.load();
    // Someone else saved in the meantime.
    repository.snapshot = EmergencySnapshot(
      information: fakeInformation(revision: 4, mainBreaker: 'تغيّر'),
      contacts: const [],
      canManageContacts: true,
    );

    expect(
      await controller.saveInformation(
        const EmergencyDraft(mainBreakerLocation: 'قديم'),
      ),
      isFalse,
    );
    expect(
      controller.error,
      failureMessage(const AppFailure(FailureCode.conflict)),
    );
    expect(repository.snapshot!.information!.mainBreakerLocation, 'تغيّر');
  });

  test('invalid drafts never reach the server', () async {
    final controller = controllerFor(HomeRole.owner);
    await controller.load();

    for (final draft in [
      EmergencyDraft(mainBreakerLocation: 'أ' * 301),
      const EmergencyDraft(extinguisherLocations: ['المطبخ', 'المطبخ']),
      EmergencyDraft(smokeAlarmLocations: List.generate(21, (i) => 'موقع $i')),
      EmergencyDraft(instructions: 'ب' * 2001),
    ]) {
      expect(await controller.saveInformation(draft), isFalse);
    }
    expect(repository.savedInformation, isEmpty);
  });

  test('a phone number is normalised before it is sent', () async {
    final controller = controllerFor(HomeRole.owner);
    await controller.load();

    expect(
      await controller.saveContact(
        name: ' الدفاع المدني ',
        phone: '٩٩٨',
        kind: EmergencyContactKind.emergencyService,
        sortOrder: 0,
      ),
      isTrue,
    );
    expect(repository.sentPhones, ['998']);
    expect(controller.snapshot!.contacts.single.name, 'الدفاع المدني');

    expect(
      await controller.saveContact(
        name: 'رقم',
        phone: '12',
        kind: EmergencyContactKind.other,
        sortOrder: 1,
      ),
      isFalse,
    );
    expect(repository.sentPhones, ['998'], reason: 'the bad number never left');
  });

  test('a member edits a contact but cannot add or delete one', () async {
    repository.snapshot = EmergencySnapshot(
      information: null,
      contacts: [fakeContact('c1')],
      canManageContacts: false,
    );
    final controller = controllerFor(HomeRole.member);
    await controller.load();

    expect(controller.canManageContacts, isFalse);
    expect(controller.canEditContacts, isTrue);
    expect(
      await controller.saveContact(
        name: 'جار',
        phone: '0551112222',
        kind: EmergencyContactKind.neighbor,
        sortOrder: 1,
      ),
      isFalse,
    );
    expect(
      controller.error,
      failureMessage(const AppFailure(FailureCode.denied)),
    );
    expect(
      await controller.deleteContact(controller.snapshot!.contacts.single),
      isFalse,
    );
    expect(repository.deleted, isEmpty);

    expect(
      await controller.saveContact(
        name: 'الدفاع المدني',
        phone: '998',
        kind: EmergencyContactKind.emergencyService,
        sortOrder: 0,
        existing: controller.snapshot!.contacts.single,
      ),
      isTrue,
    );
    expect(repository.contactKeys, [
      null,
    ], reason: 'an edit is guarded by its revision, not by a key');
  });

  test(
    'a server that withholds contact management wins over the role',
    () async {
      repository.snapshot = const EmergencySnapshot(
        information: null,
        contacts: [],
        canManageContacts: false,
      );
      final controller = controllerFor(HomeRole.owner);
      await controller.load();
      expect(controller.canManageContacts, isFalse);
    },
  );

  test('retrying the same new contact reuses one key', () async {
    final controller = controllerFor(HomeRole.admin);
    await controller.load();
    repository.failuresRemaining = 1;
    repository.failure = const AppFailure(FailureCode.unavailable);

    await controller.saveContact(
      name: 'المالك',
      phone: '0501234567',
      kind: EmergencyContactKind.landlord,
      sortOrder: 0,
    );
    await controller.saveContact(
      name: 'المالك',
      phone: '050 123 4567',
      kind: EmergencyContactKind.landlord,
      sortOrder: 0,
    );
    await controller.saveContact(
      name: 'السباك',
      phone: '0501234567',
      kind: EmergencyContactKind.technician,
      sortOrder: 1,
    );

    expect(repository.contactKeys, hasLength(3));
    expect(
      repository.contactKeys[0],
      repository.contactKeys[1],
      reason: 'different spacing is still the same request',
    );
    expect(repository.contactKeys[2], isNot(repository.contactKeys[1]));
    expect(controller.snapshot!.contacts, hasLength(2));
  });
}
