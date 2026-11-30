package io.github.timblane.pqckybe

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "io.github.timblane.pqckybe/android_saf"
        private const val REQ_CREATE_DOCUMENT = 9101
    }

    private var pendingCreateResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAppVaultDir" -> {
                        val vaultDir = File(filesDir, "vault").apply { mkdirs() }
                        result.success(vaultDir.absolutePath)
                    }

                    "createDocument" -> {
                        if (pendingCreateResult != null) {
                            result.error("BUSY", "Another document creation dialog is already active", null)
                            return@setMethodCallHandler
                        }
                        val suggestedName = call.argument<String>("suggestedName") ?: "output.bin"
                        val mimeType = call.argument<String>("mimeType") ?: "*/*"
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, suggestedName)
                        }
                        pendingCreateResult = result
                        try {
                            @Suppress("DEPRECATION")
                            startActivityForResult(intent, REQ_CREATE_DOCUMENT)
                        } catch (e: Exception) {
                            pendingCreateResult = null
                            result.error("LAUNCH_FAILED", e.message, null)
                        }
                    }

                    "writeLocalFileToUri" -> {
                        val localPath = call.argument<String>("localPath")
                        val uriString = call.argument<String>("uriString")
                        if (localPath.isNullOrEmpty() || uriString.isNullOrEmpty()) {
                            result.error("INVALID_ARGS", "localPath and uriString are required", null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            try {
                                val srcFile = File(localPath)
                                val uri = Uri.parse(uriString)
                                contentResolver.openOutputStream(uri)?.use { out ->
                                    srcFile.inputStream().use { input ->
                                        val buf = ByteArray(64 * 1024)
                                        while (true) {
                                            val n = input.read(buf)
                                            if (n <= 0) break
                                            out.write(buf, 0, n)
                                        }
                                        out.flush()
                                    }
                                } ?: throw IllegalStateException("Cannot open SAF output stream")
                                runOnUiThread { result.success(true) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("SAF_WRITE_ERROR", e.message, null) }
                            }
                        }.start()
                    }

                    else -> result.notImplemented()
                }
            }
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CREATE_DOCUMENT) {
            val callback = pendingCreateResult
            pendingCreateResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                val displayName = queryDisplayName(uri) ?: uri.lastPathSegment ?: "saved_file"
                callback?.success(
                    mapOf(
                        "uri" to uri.toString(),
                        "displayName" to displayName,
                    )
                )
            } else {
                callback?.success(null)
            }
        }
    }

    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
            if (cursor.moveToFirst()) {
                val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) {
                    return cursor.getString(idx)
                }
            }
        }
        return null
    }
}
