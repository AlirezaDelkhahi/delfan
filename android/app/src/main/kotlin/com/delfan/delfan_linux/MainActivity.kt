package com.delfan.delfan_linux

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val EXTERNAL_PLAYER_CHANNEL = "com.delfan/external_player"
        private const val VLC_PACKAGE = "org.videolan.vlc"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EXTERNAL_PLAYER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "openInVlc") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val rawUrl = call.argument<String>("url")?.trim().orEmpty()
            val parsedUri = runCatching { Uri.parse(rawUrl) }.getOrNull()
            val scheme = parsedUri?.scheme?.lowercase()
            if (rawUrl.isEmpty() ||
                parsedUri == null ||
                (scheme != "http" && scheme != "https") ||
                parsedUri.host.isNullOrBlank()
            ) {
                result.error("INVALID_URL", "A valid HTTP or HTTPS stream URL is required.", null)
                return@setMethodCallHandler
            }

            val title = call.argument<String>("title")?.trim().orEmpty()
            val subtitlePath = call.argument<String>("subtitlePath")?.trim().orEmpty()
            val subtitleUrl = call.argument<String>("subtitleUrl")?.trim().orEmpty()

            val vlcIntent = Intent(Intent.ACTION_VIEW).apply {
                setPackage(VLC_PACKAGE)
                setDataAndTypeAndNormalize(parsedUri, "video/*")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                if (title.isNotEmpty()) {
                    putExtra("title", title)
                }
            }

            if (vlcIntent.resolveActivity(packageManager) == null) {
                result.error("VLC_NOT_INSTALLED", "VLC for Android is not installed.", null)
                return@setMethodCallHandler
            }

            var attachedLocalSubtitle = false
            if (subtitlePath.isNotEmpty()) {
                runCatching {
                    val allowedDir = File(cacheDir, "delfan-subs").canonicalFile
                    val subFile = File(subtitlePath).canonicalFile
                    val allowedPrefix = allowedDir.path + File.separator
                    if (subFile.exists() && subFile.isFile && subFile.path.startsWith(allowedPrefix)) {
                        val subUri = FileProvider.getUriForFile(
                            this,
                            "${applicationContext.packageName}.fileprovider",
                            subFile,
                        )
                        grantUriPermission(
                            VLC_PACKAGE,
                            subUri,
                            Intent.FLAG_GRANT_READ_URI_PERMISSION,
                        )
                        vlcIntent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        vlcIntent.putExtra("subtitles_location", subUri.toString())
                        attachedLocalSubtitle = true
                    }
                }
            }

            if (!attachedLocalSubtitle && subtitleUrl.isNotEmpty()) {
                val subUri = runCatching { Uri.parse(subtitleUrl) }.getOrNull()
                val subScheme = subUri?.scheme?.lowercase()
                if (subUri != null &&
                    (subScheme == "http" || subScheme == "https") &&
                    !subUri.host.isNullOrBlank()
                ) {
                    vlcIntent.putExtra("subtitles_location", subtitleUrl)
                }
            }

            try {
                startActivity(vlcIntent)
                result.success(true)
            } catch (_: ActivityNotFoundException) {
                result.error("VLC_NOT_INSTALLED", "VLC for Android is not installed.", null)
            } catch (exc: Exception) {
                result.error("LAUNCH_FAILED", exc.message ?: "Failed to launch VLC.", null)
            }
        }
    }
}
