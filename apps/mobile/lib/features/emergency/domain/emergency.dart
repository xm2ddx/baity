/// What a household needs to find in a power cut, a leak or a fire.
///
/// Locations are descriptions ("behind the kitchen door"), never coordinates,
/// and contacts are what the user typed — nothing is imported from the phone.
enum EmergencyContactKind {
  emergencyService('emergency_service'),
  family('family'),
  neighbor('neighbor'),
  landlord('landlord'),
  buildingManagement('building_management'),
  utility('utility'),
  technician('technician'),
  other('other'),
  unknown(null);

  const EmergencyContactKind(this.code);

  /// The wire value; null only for a kind this build does not know.
  final String? code;

  static EmergencyContactKind fromCode(Object? code) => values.firstWhere(
    (kind) => kind.code != null && kind.code == code,
    orElse: () => EmergencyContactKind.unknown,
  );
}

class EmergencyContact {
  const EmergencyContact({
    required this.id,
    required this.name,
    required this.phone,
    required this.kind,
    required this.sortOrder,
    required this.revision,
  });

  final String id;
  final String name;

  /// Digits with an optional leading plus, as the server normalised them.
  final String phone;
  final EmergencyContactKind kind;
  final int sortOrder;
  final int revision;
}

class EmergencyInformation {
  const EmergencyInformation({
    required this.revision,
    required this.updatedAt,
    this.mainBreakerLocation,
    this.waterShutoffLocation,
    this.extinguisherLocations = const [],
    this.smokeAlarmLocations = const [],
    this.instructions,
    this.insuranceDocumentId,
    this.insuranceDocumentRestricted = false,
  });

  final String? mainBreakerLocation;
  final String? waterShutoffLocation;
  final List<String> extinguisherLocations;
  final List<String> smokeAlarmLocations;
  final String? instructions;

  /// Set only when this user may open the document.
  final String? insuranceDocumentId;

  /// A document is linked but this user may not open it. Kept apart from "no
  /// document" so the screen never claims there is no policy on file.
  final bool insuranceDocumentRestricted;
  final int revision;
  final DateTime updatedAt;
}

class EmergencySnapshot {
  const EmergencySnapshot({
    required this.information,
    required this.contacts,
    required this.canManageContacts,
  });

  /// Null when nothing has been recorded yet.
  final EmergencyInformation? information;
  final List<EmergencyContact> contacts;

  /// Adding and removing contacts is for the owner and admins; the server says
  /// which applies to this user.
  final bool canManageContacts;
}

class EmergencyDraft {
  const EmergencyDraft({
    this.mainBreakerLocation,
    this.waterShutoffLocation,
    this.extinguisherLocations = const [],
    this.smokeAlarmLocations = const [],
    this.instructions,
    this.insuranceDocumentId,
  });

  final String? mainBreakerLocation;
  final String? waterShutoffLocation;
  final List<String> extinguisherLocations;
  final List<String> smokeAlarmLocations;
  final String? instructions;
  final String? insuranceDocumentId;
}

/// Port for a home's emergency record.
abstract interface class EmergencyRepository {
  /// Null when this user may not see the home's emergency record.
  Future<EmergencySnapshot?> read(String homeId);

  /// Returns the stored revision. [revision] is 0 when nothing is stored yet.
  Future<int> saveInformation(
    String homeId,
    EmergencyDraft draft, {
    required int revision,
  });

  /// Adds a contact when [existing] is null (which needs [key]), otherwise
  /// edits it under its revision.
  Future<String> saveContact(
    String homeId, {
    required String name,
    required String phone,
    required EmergencyContactKind kind,
    required int sortOrder,
    EmergencyContact? existing,
    String? key,
  });

  Future<void> deleteContact(String homeId, EmergencyContact contact);
}

const maxExtinguisherLocations = 10;
const maxSmokeAlarmLocations = 20;

/// Mirrors the server: Arabic-Indic and Persian digits become ASCII, and spaces,
/// dashes, dots and brackets are formatting. Anything that still cannot be
/// dialled is refused (null) rather than "corrected" into a guess.
String? normalizePhone(String input) {
  const formatting = ' -().';
  final buffer = StringBuffer();
  for (final rune in input.trim().runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      buffer.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      buffer.writeCharCode(0x30 + rune - 0x06F0);
    } else if (!formatting.runes.contains(rune)) {
      buffer.writeCharCode(rune);
    }
  }
  final value = buffer.toString();
  return RegExp(r'^\+?[0-9]{3,15}$').hasMatch(value) ? value : null;
}

/// One location per line. Blank lines are formatting; a repeated line, a line
/// over 120 characters, or too many lines is refused (null) instead of being
/// silently dropped.
List<String>? parseLocations(String text, {required int max}) {
  final items = [
    for (final line in text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];
  if (items.length > max ||
      items.any((item) => item.runes.length > 120) ||
      items.toSet().length != items.length) {
    return null;
  }
  return items;
}
