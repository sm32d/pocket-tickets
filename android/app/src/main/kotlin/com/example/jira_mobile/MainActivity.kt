package com.example.jira_mobile

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        // The wallpaper's accent colour (Material You), or null before Android 12.
        MethodChannel(messenger, "jira_mobile/theme").setMethodCallHandler { call, result ->
            if (call.method != "accentColor") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                result.success(getColor(android.R.color.system_accent1_500))
            } else {
                result.success(null)
            }
        }
        MethodChannel(messenger, "jira_mobile/files").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "open" -> result.success(open(call))
                    "openUrl" -> result.success(openUrl(call.argument<String>("url")!!))
                    "clear" -> {
                        attachments().deleteRecursively()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("files", e.message, null)
            }
        }
    }

    private fun openUrl(url: String): Boolean {
        val uri = Uri.parse(url)
        require(uri.scheme == "https")
        return try {
            startActivity(Intent(Intent.ACTION_VIEW, uri))
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun attachments() = File(cacheDir, "attachments")

    /** Saves an attachment to the cache and asks another app to show it. */
    private fun open(call: MethodCall): Boolean {
        // File names come from Jira: keep only the last part of the path.
        val folder = File(attachments(), File(call.argument<String>("id")!!).name)
        folder.mkdirs()
        val file = File(folder, File(call.argument<String>("name")!!).name)
        require(file.canonicalPath.startsWith(attachments().canonicalPath + File.separator))
        file.writeBytes(call.argument<ByteArray>("bytes")!!)

        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
        val view = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, call.argument<String>("mimeType") ?: "*/*")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        return try {
            startActivity(view)
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }
}
