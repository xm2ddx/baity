import 'package:bayti/core/failure.dart';
import 'package:bayti/features/emergency/domain/emergency.dart';

/// In-memory emergency port with the server's revision rule, so a test can
/// provoke a conflict without arranging real concurrency.
class FakeEmergencyRepository implements EmergencyRepository {
  /// Null models a user the server gives no record to (a viewer).
  EmergencySnapshot? snapshot = const EmergencySnapshot(
    information: null,
    contacts: [],
    canManageContacts: true,
  );

  int failuresRemaining = 0;
  Object? failure;

  // Requests are recorded before the call can fail, so a test can prove what
  // was sent even when the "server" refused it.
  final savedInformation = <({EmergencyDraft draft, int revision})>[];
  final contactKeys = <String?>[];
  final sentPhones = <String>[];
  final deleted = <String>[];

  Future<T> _maybeFail<T>(T Function() value) async {
    if (failuresRemaining > 0) {
      failuresRemaining--;
      throw failure ?? Exception('transient');
    }
    return value();
  }

  @override
  Future<EmergencySnapshot?> read(String homeId) => _maybeFail(() => snapshot);

  @override
  Future<int> saveInformation(
    String homeId,
    EmergencyDraft draft, {
    required int revision,
  }) {
    savedInformation.add((draft: draft, revision: revision));
    return _maybeFail(() {
      final current = snapshot!;
      final stored = current.information?.revision ?? 0;
      if (revision != stored) throw const AppFailure(FailureCode.conflict);
      snapshot = EmergencySnapshot(
        information: EmergencyInformation(
          mainBreakerLocation: draft.mainBreakerLocation,
          waterShutoffLocation: draft.waterShutoffLocation,
          extinguisherLocations: draft.extinguisherLocations,
          smokeAlarmLocations: draft.smokeAlarmLocations,
          instructions: draft.instructions,
          insuranceDocumentId:
              draft.insuranceDocumentId ??
              current.information?.insuranceDocumentId,
          insuranceDocumentRestricted:
              current.information?.insuranceDocumentRestricted ?? false,
          revision: stored + 1,
          updatedAt: DateTime(2026, 9, 13),
        ),
        contacts: current.contacts,
        canManageContacts: current.canManageContacts,
      );
      return stored + 1;
    });
  }

  @override
  Future<String> saveContact(
    String homeId, {
    required String name,
    required String phone,
    required EmergencyContactKind kind,
    required int sortOrder,
    EmergencyContact? existing,
    String? key,
  }) {
    contactKeys.add(key);
    sentPhones.add(phone);
    return _maybeFail(() {
      final current = snapshot!;
      final id = existing?.id ?? 'contact-${current.contacts.length + 1}';
      final saved = EmergencyContact(
        id: id,
        name: name,
        phone: phone,
        kind: kind,
        sortOrder: sortOrder,
        revision: (existing?.revision ?? 0) + 1,
      );
      snapshot = EmergencySnapshot(
        information: current.information,
        contacts: [
          for (final contact in current.contacts)
            if (contact.id != id) contact,
          saved,
        ],
        canManageContacts: current.canManageContacts,
      );
      return id;
    });
  }

  @override
  Future<void> deleteContact(String homeId, EmergencyContact contact) =>
      _maybeFail(() {
        deleted.add(contact.id);
        final current = snapshot!;
        snapshot = EmergencySnapshot(
          information: current.information,
          contacts: [
            for (final other in current.contacts)
              if (other.id != contact.id) other,
          ],
          canManageContacts: current.canManageContacts,
        );
      });
}

EmergencyContact fakeContact(
  String id, {
  String name = 'الدفاع المدني',
  String phone = '998',
  EmergencyContactKind kind = EmergencyContactKind.emergencyService,
  int sortOrder = 0,
  int revision = 1,
}) => EmergencyContact(
  id: id,
  name: name,
  phone: phone,
  kind: kind,
  sortOrder: sortOrder,
  revision: revision,
);

EmergencyInformation fakeInformation({
  String? mainBreaker = 'خلف باب المطبخ',
  String? water,
  List<String> extinguishers = const [],
  List<String> smoke = const [],
  String? instructions,
  String? documentId,
  bool restricted = false,
  int revision = 1,
}) => EmergencyInformation(
  mainBreakerLocation: mainBreaker,
  waterShutoffLocation: water,
  extinguisherLocations: extinguishers,
  smokeAlarmLocations: smoke,
  instructions: instructions,
  insuranceDocumentId: documentId,
  insuranceDocumentRestricted: restricted,
  revision: revision,
  updatedAt: DateTime(2026, 9, 13),
);
