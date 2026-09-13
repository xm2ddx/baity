import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/failure.dart';
import '../domain/notification_preferences.dart';

class SupabaseNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  SupabaseNotificationPreferencesRepository(this.client);
  final SupabaseClient client;
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action().timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      throw AppFailure(switch (error.code) {
        '42501' => FailureCode.denied,
        '40001' => FailureCode.conflict,
        '22023' || '22007' || '22008' => FailureCode.invalidInput,
        _ => FailureCode.unavailable,
      });
    } on FunctionException catch (error) {
      throw AppFailure(
        error.status == 401 || error.status == 403
            ? FailureCode.denied
            : FailureCode.unavailable,
      );
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(FailureCode.unavailable);
    }
  }

  NotificationPreferences _decode(dynamic row) => NotificationPreferences(
    timezone: row['timezone'] as String,
    enabled: row['enabled'] as bool,
    quietStart: (row['quiet_start'] as String).substring(0, 5),
    quietEnd: (row['quiet_end'] as String).substring(0, 5),
    thresholds: (row['warranty_thresholds'] as List).cast<int>(),
    revision: row['revision'] as int,
  );
  @override
  Future<NotificationPreferences> read() => _guard(
    () async => _decode(await client.rpc('get_notification_preferences')),
  );
  @override
  Future<NotificationPreferences> save(NotificationPreferences preferences) =>
      _guard(
        () async => _decode(
          await client.rpc(
            'save_notification_preferences',
            params: {
              'p_timezone': preferences.timezone,
              'p_enabled': preferences.enabled,
              'p_quiet_start': preferences.quietStart,
              'p_quiet_end': preferences.quietEnd,
              'p_thresholds': preferences.thresholds,
              'p_revision': preferences.revision,
            },
          ),
        ),
      );
  @override
  Future<List<ReminderPreview>> preview(String homeId) => _guard(() async {
    final rows = await client.rpc(
      'preview_home_notifications',
      params: {'p_home': homeId},
    );
    return (rows as List)
        .map(
          (row) => ReminderPreview(
            kind: row['source_kind'] as String,
            threshold: row['threshold_days'] as int,
            localTime: row['scheduled_local'] as String,
            timezone: row['recipient_timezone'] as String,
          ),
        )
        .toList(growable: false);
  });
  @override
  Future<Map<String, int>> status(String homeId) => _guard(() async {
    final row = await client.rpc(
      'get_notification_status',
      params: {'p_home': homeId},
    );
    return (row as Map<String, dynamic>).map(
      (key, value) => MapEntry(key, value as int),
    );
  });
  @override
  Future<List<NotificationDevice>> devices() => _guard(() async {
    final rows = await client.rpc('list_my_notification_devices');
    return (rows as List)
        .map(
          (row) => NotificationDevice(
            id: row['id'] as String,
            platform: row['platform'] as String,
            lastSeen: DateTime.parse(row['last_seen_at'] as String).toLocal(),
            active: row['active'] as bool,
          ),
        )
        .toList(growable: false);
  });
  @override
  Future<bool> revokeDevice(String id) => _guard(
    () async =>
        await client.rpc('revoke_notification_device', params: {'p_device': id})
            as bool,
  );
  @override
  Future<String> registerDevice({
    required String installation,
    required String platform,
    required String token,
  }) => _guard(() async {
    final result = await client.functions.invoke(
      'notification-device',
      body: {
        'installation': installation,
        'platform': platform,
        'token': token,
      },
    );
    if (result.status != 200) throw const AppFailure(FailureCode.unavailable);
    return (result.data as Map<String, dynamic>)['id'] as String;
  });
}
