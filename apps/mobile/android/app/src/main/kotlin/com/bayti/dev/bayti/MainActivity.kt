package com.bayti.dev.bayti

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import android.content.Intent

class MainActivity : FlutterActivity() {
    private var exports: InspectionExportChannel? = null
    private var clock: MonotonicClockChannel? = null
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        exports = InspectionExportChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        clock = MonotonicClockChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (exports?.onResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }
    override fun onDestroy() {
        exports?.close()
        clock?.close()
        super.onDestroy()
    }
}
