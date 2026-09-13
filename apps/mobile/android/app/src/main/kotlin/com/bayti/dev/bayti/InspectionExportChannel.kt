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
    /** The only file kinds this channel will create; Dart names one, never a MIME type. */
    private class Format(val mime: String, val title: String, val maxBytes: Int, val signature: ByteArray)

    private val formats = mapOf(
        "json" to Format("application/json", "baity-inspection.json", 4194304, byteArrayOf(0x7B)),
        "pdf" to Format("application/pdf", "baity-inspection.pdf", 20971520, "%PDF-".toByteArray(Charsets.US_ASCII)),
    )

    private class Destination(val token: String, val uri: Uri, val format: Format)

    private val channel = MethodChannel(messenger, "com.bayti/export")
    private val io = Executors.newSingleThreadExecutor()
    private var chooser: MethodChannel.Result? = null
    private var choosing: Format? = null
    private var destination: Destination? = null
    private var writing = false
    private val requestCode = 27108

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "choose" -> {
                    val format = formats[call.argument<String>("format")]
                    if (format == null) {
                        result.error("invalid", "Unknown export format", null)
                    } else if (chooser != null || destination != null || writing) {
                        result.error("busy", "An export is already active", null)
                    } else {
                        chooser = result
                        choosing = format
                        try {
                            activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = format.mime
                                putExtra(Intent.EXTRA_TITLE, format.title)
                            }, requestCode)
                        } catch (_: Exception) {
                            chooser = null
                            choosing = null
                            result.error("unavailable", "File picker unavailable", null)
                        }
                    }
                }
                "write" -> {
                    val target = destination
                    val bytes = call.argument<ByteArray>("bytes")
                    if (writing || target == null || call.argument<String>("target") != target.token ||
                        bytes == null || bytes.isEmpty() || bytes.size > target.format.maxBytes ||
                        !startsWith(bytes, target.format.signature)) {
                        result.error("invalid", "Invalid export write", null)
                    } else {
                        writing = true
                        io.execute {
                            var ok = false
                            try {
                                activity.contentResolver.openOutputStream(target.uri, "wt")?.use {
                                    it.write(bytes)
                                    it.flush()
                                } ?: throw IllegalStateException()
                                ok = true
                            } catch (_: Exception) {
                                remove(target.uri)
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
                    if (!writing && target != null && call.argument<String>("target") == target.token) {
                        destination = null
                        io.execute { remove(target.uri) }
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
        val format = choosing
        chooser = null
        choosing = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result?.success(null)
        } else if (result == null || format == null) {
            io.execute { remove(uri) }
        } else {
            val token = UUID.randomUUID().toString()
            destination = Destination(token, uri, format)
            result.success(token)
        }
        return true
    }

    private fun startsWith(bytes: ByteArray, signature: ByteArray): Boolean =
        bytes.size >= signature.size && signature.indices.all { bytes[it] == signature[it] }

    private fun remove(uri: Uri) {
        try { DocumentsContract.deleteDocument(activity.contentResolver, uri) } catch (_: Exception) { }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        chooser?.error("cancelled", "Activity closed", null)
        chooser = null
        choosing = null
        if (!writing) {
            destination?.uri?.let { uri -> io.execute { remove(uri) } }
            destination = null
        }
        io.shutdown()
    }
}
