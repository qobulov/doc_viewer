package com.azizbek.doc_viewer

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import java.io.File
import java.io.IOException
import java.util.concurrent.atomic.AtomicInteger

/**
 * Copies files from other apps into the cache, because access to the original
 * ends with the request. The cache is emptied when the app starts.
 */
class IncomingFiles(private val context: Context) {
    private val directory = File(context.cacheDir, "incoming")
    private val nextNumber = AtomicInteger()

    init {
        directory.deleteRecursively()
        // Left behind when the app was closed over a protected document.
        File(context.cacheDir, "unlocked").deleteRecursively()
    }

    fun copy(uri: Uri): Map<String, Any> {
        directory.mkdirs()
        // The name comes from another app, so it is not used in the path.
        val target = File(directory, nextNumber.getAndIncrement().toString())
        val input = context.contentResolver.openInputStream(uri) ?: throw IOException("No content")
        input.use { source -> target.outputStream().use(source::copyTo) }
        return mapOf("name" to nameOf(uri), "path" to target.path, "size" to target.length())
    }

    /** The viewer is chosen by extension, so a name without one gets it from the type. */
    private fun nameOf(uri: Uri): String {
        val name = displayName(uri) ?: "File"
        if (name.lastIndexOf('.') > 0) return name
        val type = context.contentResolver.getType(uri)
        // A "Dockerfile" is not a "Dockerfile.bin".
        if (type == null || type == "application/octet-stream" || type.startsWith("text/")) return name
        val extension = MimeTypeMap.getSingleton().getExtensionFromMimeType(type) ?: return name
        return "$name.$extension"
    }

    private fun displayName(uri: Uri): String? {
        val columns = arrayOf(OpenableColumns.DISPLAY_NAME)
        return context.contentResolver.query(uri, columns, null, null, null)?.use {
            if (it.moveToFirst()) it.getString(0) else null
        }
    }
}
