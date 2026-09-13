import 'dart:async';

import '../../../core/failure.dart';
import '../../../core/logging/app_log.dart';
import 'notification_preferences.dart';

enum PushPermission { granted, denied, notDetermined }

/// The phone's push service: permission, and the token that addresses it.
abstract interface class PushTokenSource {
  /// `android` or `ios`, as the device registration endpoint expects.
  String get platform;

  /// The current permission, without asking the user.
  Future<PushPermission> permission();

  /// May show the system permission prompt.
  Future<PushPermission> requestPermission();

  /// Lets the push SDK create and keep a token. Off until the user opts in, so
  /// nothing is sent to the push provider for someone who never asked.
  Future<void> allowTokens();

  Future<String?> token();

  Stream<String> get tokenRefresh;
}

/// What this phone remembers: a random installation id, and which accounts
/// turned alerts on here.
abstract interface class PushDeviceStore {
  Future<String> installationId();
  Future<bool> enabledFor(String userId);
  Future<void> setEnabled(String userId, bool enabled);
}

enum PushEnableResult { enabled, permissionDenied }

/// Same rule as the notification-device endpoint: 32–4096 printable ASCII.
final _tokenPattern = RegExp(r'^[\x21-\x7e]{32,4096}$');

bool isValidPushToken(String token) => _tokenPattern.hasMatch(token);

/// Registers this phone for alerts and keeps its token current.
///
/// The server decides whether a registration stands: a device switched off
/// during a session is refused until a new sign-in, so re-sending a token here
/// can never undo that choice. When the server refuses, the local choice is
/// cleared too.
class PushRegistration {
  PushRegistration({
    required this.repository,
    required this.source,
    required this.store,
    required this.currentUserId,
  });

  final NotificationPreferencesRepository repository;
  final PushTokenSource source;
  final PushDeviceStore store;
  final String? Function() currentUserId;

  StreamSubscription<String>? _refresh;
  String? _listeningFor;

  /// The user's explicit choice on this phone, and the only path that may show
  /// the system permission prompt.
  Future<PushEnableResult> enable() async {
    final user = currentUserId();
    if (user == null) throw const AppFailure(FailureCode.denied);
    if (await source.requestPermission() != PushPermission.granted) {
      return PushEnableResult.permissionDenied;
    }
    await source.allowTokens();
    await _register(await source.token());
    await store.setEnabled(user, true);
    _listen(user);
    return PushEnableResult.enabled;
  }

  /// After sign-in, for an account that turned alerts on here. Never prompts
  /// and never throws: it runs in the background.
  Future<void> resume() async {
    final user = currentUserId();
    if (user == null) return;
    try {
      if (!await store.enabledFor(user)) return;
      if (await source.permission() != PushPermission.granted) return;
      await _register(await source.token());
      _listen(user);
    } catch (error) {
      await _refused(user, error);
    }
  }

  /// Stops following token changes, e.g. before signing out.
  Future<void> stop() async {
    final refresh = _refresh;
    _refresh = null;
    _listeningFor = null;
    await refresh?.cancel();
  }

  Future<void> _register(String? token) async {
    if (token == null || !isValidPushToken(token)) {
      throw const AppFailure(FailureCode.unavailable);
    }
    await repository.registerDevice(
      installation: await store.installationId(),
      platform: source.platform,
      token: token,
    );
  }

  void _listen(String user) {
    if (_listeningFor == user) return;
    unawaited(_refresh?.cancel());
    _listeningFor = user;
    _refresh = source.tokenRefresh.listen((token) async {
      if (currentUserId() != user) return;
      try {
        await _register(token);
      } catch (error) {
        await _refused(user, error);
      }
    });
  }

  Future<void> _refused(String user, Object error) async {
    AppLog.failure('push_registration', error);
    if (error is AppFailure && error.code == FailureCode.denied) {
      try {
        await store.setEnabled(user, false);
      } catch (_) {}
      await stop();
    }
  }
}
