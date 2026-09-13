package com.bayti.dev.bayti

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.util.UUID
import java.util.concurrent.Executors

/** A single user-selected destination, never a URI supplied by Dart. */
class InspectionExportChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "com.bayti/export")
    private val io = Executors.newSingleThreadExecutor()
    private var chooser: MethodChannel.Result? = null
    private var destination: Pair<String, Uri>? = null
    private var writing = false
    private val requestCode = 27108

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "chooseJson" -> {
                    if (chooser != null || destination != null || writing) {
                        result.error("busy", "An export is already active", null)
                    } else {
                        chooser = result
                        try {
                            activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "application/json"
                                putExtra(Intent.EXTRA_TITLE, "baity-inspection.json")
                            }, requestCode)
                        } catch (_: Exception) {
                            chooser = null
                            result.error("unavailable", "File picker unavailable", null)
                        }
                    }
                }
                "writeJson" -> {
                    val target = destination
                    val bytes = call.argument<ByteArray>("bytes")
                    if (writing || target == null || call.argument<String>("target") != target.first ||
                        bytes == null || bytes.isEmpty() || bytes.size > 4194304) {
                        result.error("invalid", "Invalid export write", null)
                    } else {
                        writing = true
                        io.execute {
                            var ok = false
                            try {
                                activity.contentResolver.openOutputStream(target.second, "wt")?.use {
                                    it.write(bytes)
                                    it.flush()
                                } ?: throw IllegalStateException()
                                ok = true
                            } catch (_: Exception) {
                                remove(target.second)
                            }
                            activity.runOnUiThread {
                                writing = false
                                destination = null
                                if (ok) result.success(true)
                                else result.error("save_failed", "Could not confirm export write", null)
                            }
                        }
                    }
                }
                "discard" -> {
                    val target = destination
                    if (!writing && target != null && call.argument<String>("target") == target.first) {
                        destination = null
                        io.execute { remove(target.second) }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    fun onResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        if (code != requestCode) return false
        val result = chooser
        chooser = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result?.success(null)
        } else if (result == null) {
            io.execute { remove(uri) }
        } else {
            val token = UUID.randomUUID().toString()
            destination = Pair(token, uri)
            result.success(token)
        }
        return true
    }

    private fun remove(uri: Uri) {
        try { DocumentsContract.deleteDocument(activity.contentResolver, uri) } catch (_: Exception) { }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        chooser?.error("cancelled", "Activity closed", null)
        chooser = null
        if (!writing) {
            destination?.second?.let { uri -> io.execute { remove(uri) } }
            destination = null
        }
        io.shutdown()
    }
}
