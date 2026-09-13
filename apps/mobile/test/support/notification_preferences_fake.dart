import 'package:bayti/features/alerts/domain/notification_preferences.dart';

class FakeNotificationPreferencesRepository
    implements NotificationPreferencesRepository {
  NotificationPreferences value = const NotificationPreferences();
  Object? failure;
  int saves = 0;
  List<NotificationDevice> registeredDevices = [];
  final revokedDevices = <String>[];
  @override
  Future<List<NotificationDevice>> devices() async {
    if (failure != null) throw failure!;
    return registeredDevices;
  }

  @override
  Future<bool> revokeDevice(String id) async {
    if (failure != null) throw failure!;
    revokedDevices.add(id);
    registeredDevices = registeredDevices
        .map(
          (d) => d.id == id
              ? NotificationDevice(
                  id: d.id,
                  platform: d.platform,
                  lastSeen: d.lastSeen,
                  active: false,
                )
              : d,
        )
        .toList();
    return true;
  }

  @override
  Future<String> registerDevice({
    required String installation,
    required String platform,
    required String token,
  }) async => 'device';
  Map<String, int> counts = {};
  @override
  Future<Map<String, int>> status(String homeId) async {
    if (failure != null) throw failure!;
    return counts;
  }

  List<ReminderPreview> upcoming = [];
  @override
  Future<NotificationPreferences> read() async {
    if (failure != null) throw failure!;
    return value;
  }

  @override
  Future<NotificationPreferences> save(
    NotificationPreferences preferences,
  ) async {
    saves++;
    if (failure != null) throw failure!;
    value = preferences;
    return value;
  }

  @override
  Future<List<ReminderPreview>> preview(String homeId) async {
    if (failure != null) throw failure!;
    return upcoming;
  }
}
