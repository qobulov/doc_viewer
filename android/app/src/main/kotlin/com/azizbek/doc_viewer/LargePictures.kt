package com.azizbek.doc_viewer

import android.app.Activity
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.util.concurrent.Executors

/** Makes small copies of pictures that have too many pixels for the memory. */
class LargePictures(private val activity: Activity) : MethodChannel.MethodCallHandler {
    // One at a time: a folder may have many of them.
    private val worker = Executors.newSingleThreadExecutor()

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "shrink") return result.notImplemented()
        val path: String = call.arguments()!!
        worker.execute {
            val outcome = runCatching { shrink(File(path)) }
            activity.runOnUiThread {
                outcome.fold(result::success) { result.error("picture", it.message, null) }
            }
        }
    }

    /** Null when the picture can be used as it is. */
    private fun shrink(picture: File): String? {
        val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(picture.path, size)
        val pixels = size.outWidth.toLong() * size.outHeight
        // Flutter reads a JPEG in a smaller size by itself.
        if (pixels <= MAX_PIXELS || size.outMimeType == "image/jpeg") return null
        val name = "${picture.path.hashCode()}_${picture.length()}_${picture.lastModified()}.png"
        val copy = File(activity.cacheDir, "small_pictures/$name")
        if (copy.exists()) return copy.path
        // Only every second, fourth … pixel is ever in the memory.
        var step = 1
        while (maxOf(size.outWidth, size.outHeight) / step > MAX_SIDE) step *= 2
        val options = BitmapFactory.Options().apply { inSampleSize = step }
        val bitmap = BitmapFactory.decodeFile(picture.path, options)
            ?: throw IOException("Not a picture")
        copy.parentFile!!.mkdirs()
        val draft = File("${copy.path}.new")
        draft.outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
        bitmap.recycle()
        if (!draft.renameTo(copy)) throw IOException("Cannot write the small picture")
        return copy.path
    }

    private companion object {
        /** They take 160 MB. */
        const val MAX_PIXELS = 40_000_000L
        const val MAX_SIDE = 4096
    }
}
