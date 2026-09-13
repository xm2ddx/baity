import 'emergency.dart';

/// The offline copy of a home's emergency record (docs/OFFLINE.md, T22).
///
/// It is opt-in per home, encrypted on the device, and readable without a
/// connection for at most 24 hours after the server last confirmed it. The
/// lease is measured on a clock that the phone's settings cannot move, and a
/// restart locks the copy until the phone reconnects. It is not presented as
/// instant revocation: a device that stays offline keeps its copy until it
/// connects.
const offlineLeaseDuration = Duration(hours: 24);

/// Time measured from the device's boot.
class BootClock {
  const BootClock({required this.bootCount, required this.elapsed});

  /// Increases on every restart, so a lease cannot survive one.
  final int bootCount;

  /// Time since boot. Changing the phone's date or time does not move it.
  final Duration elapsed;
}

abstract interface class MonotonicClock {
  /// Null when this platform offers no boot-bound clock the app can trust.
  Future<BootClock?> now();
}

enum OfflineLeaseState { valid, expired, restarted, unavailable }

OfflineLeaseState evaluateOfflineLease(
  EmergencyOfflineCopy copy,
  BootClock? now,
) {
  if (now == null) return OfflineLeaseState.unavailable;
  // A different boot, or time since boot running backwards, means the lease
  // cannot be proven; the wall clock is never consulted.
  if (now.bootCount != copy.bootCount || now.elapsed < copy.verifiedElapsed) {
    return OfflineLeaseState.restarted;
  }
  if (now.elapsed - copy.verifiedElapsed > offlineLeaseDuration) {
    return OfflineLeaseState.expired;
  }
  return OfflineLeaseState.valid;
}

class EmergencyOfflineCopy {
  const EmergencyOfflineCopy({
    required this.userId,
    required this.homeId,
    required this.snapshot,
    required this.savedAt,
    required this.bootCount,
    required this.verifiedElapsed,
  });

  static const schemaVersion = 1;

  /// The copy belongs to one signed-in user and one home.
  final String userId;
  final String homeId;
  final EmergencySnapshot snapshot;

  /// When it was saved, for display only. The lease does not use it.
  final DateTime savedAt;
  final int bootCount;
  final Duration verifiedElapsed;

  Map<String, Object?> toJson() => {
    'v': schemaVersion,
    'user_id': userId,
    'home_id': homeId,
    'saved_at': savedAt.toUtc().toIso8601String(),
    'boot_count': bootCount,
    'verified_elapsed_ms': verifiedElapsed.inMilliseconds,
    'snapshot': emergencySnapshotToJson(snapshot),
  };

  /// Throws FormatException for anything that is not a copy this build wrote.
  static EmergencyOfflineCopy fromJson(Map<String, Object?> json) {
    if (json['v'] != schemaVersion) {
      throw const FormatException('offline_copy_version');
    }
    try {
      return EmergencyOfflineCopy(
        userId: json['user_id'] as String,
        homeId: json['home_id'] as String,
        savedAt: DateTime.parse(json['saved_at'] as String),
        bootCount: json['boot_count'] as int,
        verifiedElapsed: Duration(
          milliseconds: json['verified_elapsed_ms'] as int,
        ),
        snapshot: emergencySnapshotFromJson(
          json['snapshot'] as Map<String, Object?>,
        ),
      );
    } on TypeError {
      throw const FormatException('offline_copy_shape');
    }
  }
}

Map<String, Object?> emergencySnapshotToJson(EmergencySnapshot snapshot) {
  final info = snapshot.information;
  return {
    'information': info == null
        ? null
        : {
            'main_breaker_location': info.mainBreakerLocation,
            'water_shutoff_location': info.waterShutoffLocation,
            'extinguisher_locations': info.extinguisherLocations,
            'smoke_alarm_locations': info.smokeAlarmLocations,
            'instructions': info.instructions,
            'insurance_document_id': info.insuranceDocumentId,
            'insurance_document_restricted': info.insuranceDocumentRestricted,
            'revision': info.revision,
            'updated_at': info.updatedAt.toUtc().toIso8601String(),
          },
    'contacts': [
      for (final contact in snapshot.contacts)
        {
          'id': contact.id,
          'name': contact.name,
          'phone': contact.phone,
          'kind': contact.kind.code,
          'sort_order': contact.sortOrder,
          'revision': contact.revision,
        },
    ],
    'can_manage_contacts': snapshot.canManageContacts,
  };
}

EmergencySnapshot emergencySnapshotFromJson(Map<String, Object?> json) {
  final info = json['information'] as Map<String, Object?>?;
  return EmergencySnapshot(
    information: info == null
        ? null
        : EmergencyInformation(
            mainBreakerLocation: info['main_breaker_location'] as String?,
            waterShutoffLocation: info['water_shutoff_location'] as String?,
            extinguisherLocations: [
              for (final item in info['extinguisher_locations'] as List)
                item as String,
            ],
            smokeAlarmLocations: [
              for (final item in info['smoke_alarm_locations'] as List)
                item as String,
            ],
            instructions: info['instructions'] as String?,
            insuranceDocumentId: info['insurance_document_id'] as String?,
            insuranceDocumentRestricted:
                info['insurance_document_restricted'] as bool,
            revision: info['revision'] as int,
            updatedAt: DateTime.parse(info['updated_at'] as String),
          ),
    contacts: [
      for (final row in json['contacts'] as List)
        EmergencyContact(
          id: (row as Map<String, Object?>)['id'] as String,
          name: row['name'] as String,
          phone: row['phone'] as String,
          kind: EmergencyContactKind.fromCode(row['kind']),
          sortOrder: row['sort_order'] as int,
          revision: row['revision'] as int,
        ),
    ],
    canManageContacts: json['can_manage_contacts'] as bool,
  );
}

/// Port for the encrypted copies on this device.
abstract interface class EmergencyOfflineStore {
  /// Null when there is no copy, or the stored one is unreadable (it is then
  /// removed rather than shown).
  Future<EmergencyOfflineCopy?> read(String userId, String homeId);

  Future<void> write(EmergencyOfflineCopy copy);

  Future<void> delete(String userId, String homeId);

  /// Removes every emergency copy on this device and nothing else.
  Future<void> deleteAll();
}

/// What the emergency screen needs to keep an offline copy.
class EmergencyOfflineServices {
  const EmergencyOfflineServices({
    required this.store,
    required this.clock,
    required this.currentUserId,
  });

  final EmergencyOfflineStore store;
  final MonotonicClock clock;

  /// The signed-in user, so one account can never read another's copy.
  final String? Function() currentUserId;
}
