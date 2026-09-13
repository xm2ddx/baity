import 'dart:async';

import 'package:bayti/features/alerts/domain/push_registration.dart';

import 'notification_preferences_fake.dart';

class FakePushTokenSource implements PushTokenSource {
  PushPermission current = PushPermission.notDetermined;
  PushPermission afterPrompt = PushPermission.granted;
  String? value = 'fcm-token-${'a' * 40}';
  int prompts = 0, tokenReads = 0, allowCalls = 0;
  final refreshes = StreamController<String>.broadcast();

  @override
  String get platform => 'android';

  @override
  Future<PushPermission> permission() async => current;

  @override
  Future<PushPermission> requestPermission() async {
    prompts++;
    return current = afterPrompt;
  }

  @override
  Future<void> allowTokens() async => allowCalls++;

  @override
  Future<String?> token() async {
    tokenReads++;
    return value;
  }

  @override
  Stream<String> get tokenRefresh => refreshes.stream;
}

class FakePushDeviceStore implements PushDeviceStore {
  String installation = '11111111-2222-4333-8444-555555555555';
  final enabled = <String>{};

  @override
  Future<String> installationId() async => installation;

  @override
  Future<bool> enabledFor(String userId) async => enabled.contains(userId);

  @override
  Future<void> setEnabled(String userId, bool value) async =>
      value ? enabled.add(userId) : enabled.remove(userId);
}

/// Records what reached the device registration endpoint.
class RecordingNotificationRepository
    extends FakeNotificationPreferencesRepository {
  final registrations = <Map<String, String>>[];
  Object? registerFailure;

  @override
  Future<String> registerDevice({
    required String installation,
    required String platform,
    required String token,
  }) async {
    final pending = registerFailure;
    if (pending != null) throw pending;
    registrations.add({
      'installation': installation,
      'platform': platform,
      'token': token,
    });
    return 'device-${registrations.length}';
  }
}
