package com.bayti.dev.bayti

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Boot-bound time for the offline emergency copy's 24-hour lease.
 *
 * Neither value moves when the user changes the phone's date or time, and the
 * boot count changes on every restart, so a lease cannot be stretched by
 * setting the clock back or survive a reboot.
 */
class MonotonicClockChannel(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.bayti/monotonic")

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "now") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val bootCount = Settings.Global.getInt(
                context.contentResolver,
                Settings.Global.BOOT_COUNT,
                -1,
            )
            if (bootCount < 0) {
                result.error("unavailable", "Boot count unavailable", null)
                return@setMethodCallHandler
            }
            result.success(
                mapOf("bootCount" to bootCount, "elapsedMs" to SystemClock.elapsedRealtime()),
            )
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
    }
}
