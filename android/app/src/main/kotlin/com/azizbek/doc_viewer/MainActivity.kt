package com.azizbek.doc_viewer

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Hands files that another app asks to open ("Open with") to Dart. */
class MainActivity : FlutterActivity() {
    private lateinit var channel: MethodChannel
    private lateinit var incoming: IncomingFiles
    private lateinit var saving: FileSaving
    private var waiting: Uri? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Ours begins with the same picture; fading between them would make the logo blink.
            splashScreen.setOnExitAnimationListener { it.remove() }
        }
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        incoming = IncomingFiles(applicationContext)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/incoming")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "take" -> take(result)
                "returnToSender" -> result.success(moveTaskToBack(true))
                else -> result.notImplemented()
            }
        }
        waiting = fileIn(intent)
        setUpSharing(flutterEngine)
        saving = FileSaving(this)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/save")
            .setMethodCallHandler(saving)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/storage")
            .setMethodCallHandler(DeviceStorage(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/archive")
            .setMethodCallHandler(Archives(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/text")
            .setMethodCallHandler(TextRecognition(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/picture")
            .setMethodCallHandler(LargePictures(this))
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/look")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "hasFile" -> result.success(waiting != null)
                    "show" -> runCatching { AppIcon(this).show(call.arguments()!!) }
                        .fold({ result.success(null) }) { result.error("look", it.message, null) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/screen")
            .setMethodCallHandler { call, result ->
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                result.success(null)
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (saving.onActivityResult(requestCode, resultCode, data)) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun setUpSharing(flutterEngine: FlutterEngine) {
        val sharing = FileSharing(this)
        val shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "doc_viewer/share")
        shareChannel.setMethodCallHandler { call, result ->
            val outcome = runCatching {
                when (call.method) {
                    "shareText" -> sharing.shareText(call.arguments()!!)
                    else -> sharing.share(call.arguments()!!)
                }
            }
            outcome.fold({ result.success(null) }) { result.error("share", it.message, null) }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        waiting = fileIn(intent) ?: return
        channel.invokeMethod("arrived", null)
    }

    /** Only content links: a file path could point into this app's own storage. */
    private fun fileIn(intent: Intent): Uri? {
        val isOld = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (intent.action != Intent.ACTION_VIEW || isOld) return null
        return intent.data?.takeIf { it.scheme == "content" }
    }

    private fun take(result: MethodChannel.Result) {
        val uri = waiting ?: return result.success(null)
        waiting = null
        thread {
            val file = runCatching { incoming.copy(uri) }
            runOnUiThread {
                file.fold(result::success) { result.error("unreadable", it.message, null) }
            }
        }
    }
}
