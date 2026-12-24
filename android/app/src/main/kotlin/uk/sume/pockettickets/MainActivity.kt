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
 * The app's native side: answers the `jira_mobile/theme` and
 * `jira_mobile/files` method channels. See docs/src/android.md.
 */
class MainActivity : FlutterActivity() {
    private lateinit var links: MethodChannel
    private var pendingLink: String? = null

    private fun acceptLink(source: Intent) {
        val value = when (source.action) {
            Intent.ACTION_VIEW -> source.dataString
            Intent.ACTION_SEND -> source.getStringExtra(Intent.EXTRA_TEXT)
            else -> null
        }
        if (value != null && value.length <= 8192) {
            pendingLink = value
            links.invokeMethod("ready", null)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        acceptLink(intent)
    }

    private var pendingPick: MethodChannel.Result? = null

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != 501) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null || uri.scheme != "content") {
            result.success(null)
            return
        }
        Thread {
            try {
                val column = android.provider.OpenableColumns.DISPLAY_NAME
                val name = contentResolver.query(uri, arrayOf(column), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                } ?: "attachment"
                val bytes = contentResolver.openInputStream(uri)!!.use { input ->
                    val output = java.io.ByteArrayOutputStream()
                    val chunk = ByteArray(65536)
                    while (true) {
                        val count = input.read(chunk)
                        if (count < 0) break
                        if (output.size() + count > 10 * 1024 * 1024) {
                            result.error("large", null, null)
                            return@Thread
                        }
                        output.write(chunk, 0, count)
                    }
                    output.toByteArray()
                }
                result.success(mapOf("name" to File(name).name, "bytes" to bytes))
            } catch (_: Exception) {
                result.error("read", null, null)
            }
        }.start()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        links = MethodChannel(messenger, "jira_mobile/links")
        links.setMethodCallHandler { call, result ->
            if (call.method == "take") {
                result.success(pendingLink)
                pendingLink = null
            } else {
                result.notImplemented()
            }
        }
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            acceptLink(intent)
        }
        // The system's Material You colours, or null before Android 12.
        MethodChannel(messenger, "jira_mobile/theme").setMethodCallHandler { call, result ->
            if (call.method != "systemColors") {
                result.notImplemented()
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                result.success(systemColors(this))
            } else {
                result.success(null)
            }
        }
        MethodChannel(messenger, "jira_mobile/files").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "pick" -> {
                        if (pendingPick != null) {
                            result.error("busy", null, null)
                        } else {
                            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                            }
                            startActivityForResult(intent, 501)
                            pendingPick = result
                        }
                    }
                    "open" -> result.success(open(call))
                    "share" -> {
                        share(call)
                        result.success(null)
                    }
                    "shareLink" -> {
                        val send = Intent(Intent.ACTION_SEND).setType("text/plain")
                            .putExtra(Intent.EXTRA_TEXT, call.argument<String>("url"))
                        startActivity(Intent.createChooser(send, null))
                        result.success(true)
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
            val view = Intent(Intent.ACTION_VIEW, uri.normalizeScheme())
                .addCategory(Intent.CATEGORY_BROWSABLE)
            if (uri.host?.lowercase()?.endsWith(".atlassian.net") == true && uri.path?.startsWith("/browse/") == true) {
                val chooser = Intent.createChooser(view, null)
                chooser.putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(componentName))
                startActivity(chooser)
            } else {
                startActivity(view)
            }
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
