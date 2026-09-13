import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/emergency_offline.dart';

/// Offline copies in the platform's encrypted storage: AES-GCM with a
/// Keystore-wrapped key on Android, and on Apple platforms a Keychain item that
/// never syncs to iCloud or moves to another device.
class SecureEmergencyOfflineStore implements EmergencyOfflineStore {
  SecureEmergencyOfflineStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          );

  final FlutterSecureStorage _storage;

  /// Every key this store writes starts with this, so deleting all copies can
  /// never touch the session or any other stored value.
  static const keyPrefix = 'bayti.emergency.offline.v1.';

  static String _key(String userId, String homeId) =>
      '$keyPrefix$userId.$homeId';

  @override
  Future<EmergencyOfflineCopy?> read(String userId, String homeId) async {
    final raw = await _storage.read(key: _key(userId, homeId));
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('offline_copy_shape');
      }
      final copy = EmergencyOfflineCopy.fromJson(decoded);
      if (copy.userId != userId || copy.homeId != homeId) {
        throw const FormatException('offline_copy_owner');
      }
      return copy;
    } on FormatException {
      // Unreadable or written for someone else: removed, never shown.
      await _storage.delete(key: _key(userId, homeId));
      return null;
    }
  }

  @override
  Future<void> write(EmergencyOfflineCopy copy) => _storage.write(
    key: _key(copy.userId, copy.homeId),
    value: jsonEncode(copy.toJson()),
  );

  @override
  Future<void> delete(String userId, String homeId) =>
      _storage.delete(key: _key(userId, homeId));

  @override
  Future<void> deleteAll() async {
    // Collect the keys first: deleting while iterating the map readAll returned
    // fails on platforms that hand back their live storage map.
    final keys = [
      for (final key in (await _storage.readAll()).keys)
        if (key.startsWith(keyPrefix)) key,
    ];
    for (final key in keys) {
      await _storage.delete(key: key);
    }
  }
}
