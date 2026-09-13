import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/operation_id.dart';
import '../domain/push_registration.dart';

/// Kept in platform encrypted storage, which is excluded from Android backup,
/// so a restored or transferred phone starts as a new installation.
class SecurePushDeviceStore implements PushDeviceStore {
  SecurePushDeviceStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
              synchronizable: false,
            ),
          );

  static const installationKey = 'bayti.push.installation.v1';
  static const enabledPrefix = 'bayti.push.enabled.v1.';
  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

  final FlutterSecureStorage _storage;
  Future<String>? _installation;

  /// One id for the life of the installation. Concurrent callers share the
  /// same lookup, so two registrations can never mint two ids.
  @override
  Future<String> installationId() => _installation ??= _loadOrCreate();

  Future<String> _loadOrCreate() async {
    try {
      final stored = await _storage.read(key: installationKey);
      if (stored != null && _uuid.hasMatch(stored)) return stored;
      final created = newOperationId();
      await _storage.write(key: installationKey, value: created);
      return created;
    } catch (_) {
      _installation = null;
      rethrow;
    }
  }

  @override
  Future<bool> enabledFor(String userId) async =>
      await _storage.read(key: '$enabledPrefix$userId') == 'true';

  @override
  Future<void> setEnabled(String userId, bool enabled) => enabled
      ? _storage.write(key: '$enabledPrefix$userId', value: 'true')
      : _storage.delete(key: '$enabledPrefix$userId');
}
