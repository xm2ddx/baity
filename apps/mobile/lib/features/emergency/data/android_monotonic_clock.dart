import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/emergency_offline.dart';

/// Reads Android's time since boot and boot count over `com.bayti/monotonic`
/// (MonotonicClockChannel.kt). Other platforms return null, and the offline
/// copy says it is unavailable rather than trusting a clock the user can move.
class AndroidMonotonicClock implements MonotonicClock {
  const AndroidMonotonicClock();

  static const _channel = MethodChannel('com.bayti/monotonic');

  @override
  Future<BootClock?> now() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final value = await _channel.invokeMapMethod<String, Object?>('now');
      final bootCount = value?['bootCount'];
      final elapsedMs = value?['elapsedMs'];
      if (bootCount is! int ||
          elapsedMs is! int ||
          bootCount < 0 ||
          elapsedMs < 0) {
        return null;
      }
      return BootClock(
        bootCount: bootCount,
        elapsed: Duration(milliseconds: elapsedMs),
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
