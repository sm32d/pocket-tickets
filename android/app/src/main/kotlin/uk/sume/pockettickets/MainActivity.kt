package uk.sume.pockettickets

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * The app's only native code: answers the `jira_mobile/theme` and
 * `jira_mobile/files` method channels. See docs/src/android.md.
 */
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
                    "share" -> {
                        share(call)
                        result.success(null)
                    }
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
        // Links come from ticket text: web pages and email only.
        require(uri.scheme?.lowercase() in setOf("http", "https", "mailto"))
        return try {
            startActivity(
                Intent(Intent.ACTION_VIEW, uri.normalizeScheme())
                    .addCategory(Intent.CATEGORY_BROWSABLE),
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun attachments() = File(cacheDir, "attachments")

    /** Saves an attachment to the cache, where other apps can be lent it. */
    private fun save(call: MethodCall): Uri {
        // File names come from Jira: keep only the last part of the path.
        val folder = File(attachments(), File(call.argument<String>("id")!!).name)
        folder.mkdirs()
        val file = File(folder, File(call.argument<String>("name")!!).name)
        require(file.canonicalPath.startsWith(attachments().canonicalPath + File.separator))
        file.writeBytes(call.argument<ByteArray>("bytes")!!)

        return FileProvider.getUriForFile(this, "$packageName.files", file)
    }

    /** Offers the file to whatever can send or keep it. */
    private fun share(call: MethodCall) {
        val uri = save(call)
        val send = Intent(Intent.ACTION_SEND)
            .setType(call.argument<String>("mimeType") ?: "*/*")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        // The chooser needs the clip to pass the permission on.
        send.clipData = ClipData.newRawUri(null, uri)
        startActivity(Intent.createChooser(send, null))
    }

    private fun open(call: MethodCall): Boolean {
        val uri = save(call)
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
