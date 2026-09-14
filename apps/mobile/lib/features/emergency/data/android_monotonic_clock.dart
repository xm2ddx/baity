import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/emergency_offline.dart';

/// Reads boot-bound time over `com.bayti/monotonic`: on Android the boot count
/// and elapsed realtime (MonotonicClockChannel.kt); on iOS the kernel boot time
/// and CLOCK_MONOTONIC (AppDelegate.swift). Other platforms return null, and the
/// offline copy says it is unavailable rather than trusting a clock the user
/// can move.
class AndroidMonotonicClock implements MonotonicClock {
  const AndroidMonotonicClock();

  static const _channel = MethodChannel('com.bayti/monotonic');

  @override
  Future<BootClock?> now() async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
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
