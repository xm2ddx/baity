class NotificationPreferences {
  const NotificationPreferences({
    this.timezone = 'Asia/Riyadh',
    this.enabled = true,
    this.quietStart = '22:00',
    this.quietEnd = '08:00',
    this.thresholds = const [90, 30, 7],
    this.revision = 0,
  });
  final String timezone, quietStart, quietEnd;
  final bool enabled;
  final List<int> thresholds;
  final int revision;
}

class ReminderPreview {
  const ReminderPreview({
    required this.kind,
    required this.threshold,
    required this.localTime,
    required this.timezone,
  });
  final String kind, localTime, timezone;
  final int threshold;
}

abstract interface class NotificationPreferencesRepository {
  Future<List<NotificationDevice>> devices();
  Future<bool> revokeDevice(String id);
  Future<String> registerDevice({
    required String installation,
    required String platform,
    required String token,
  });
  Future<NotificationPreferences> read();
  Future<NotificationPreferences> save(NotificationPreferences preferences);
  Future<List<ReminderPreview>> preview(String homeId);
  Future<Map<String, int>> status(String homeId);
}

class NotificationDevice {
  const NotificationDevice({
    required this.id,
    required this.platform,
    required this.lastSeen,
    required this.active,
  });
  final String id, platform;
  final DateTime lastSeen;
  final bool active;
}

/// An empty list disables warranty thresholds. Arabic digits and commas work.
List<int>? parseReminderThresholds(String text) {
  var normalized = text.trim().replaceAll('،', ',');
  for (var i = 0; i < 10; i++) {
    normalized = normalized.replaceAll('٠١٢٣٤٥٦٧٨٩'[i], '$i');
  }
  if (normalized.isEmpty) return const [];
  final parts = normalized.split(',');
  if (parts.length > 8) return null;
  final result = <int>[];
  for (final part in parts) {
    if (!RegExp(r'^\d{1,3}$').hasMatch(part.trim())) return null;
    final value = int.parse(part.trim());
    if (value > 365 || result.contains(value)) return null;
    result.add(value);
  }
  return result..sort((a, b) => b.compareTo(a));
}
