package com.azizbek.doc_viewer

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File

/** Opens the share sheet with files from the cache, without copying them. */
class FileSharing(private val activity: Activity) {
    fun share(files: List<Map<String, String>>) {
        val uris = files.map { uriOf(File(it.getValue("path")), it.getValue("name")) }
        val types = files.map { typeOf(it.getValue("name")) }.distinct()
        val send = Intent(if (uris.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE)
        send.type = types.singleOrNull() ?: "*/*"
        if (uris.size == 1) {
            send.putExtra(Intent.EXTRA_STREAM, uris.single())
        } else {
            send.putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
        }
        // The read access given below applies to the links in the clip data.
        send.clipData = ClipData.newRawUri(null, uris.first()).apply {
            uris.drop(1).forEach { addItem(ClipData.Item(it)) }
        }
        send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        activity.startActivity(Intent.createChooser(send, null))
    }

    fun shareText(text: String) {
        val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
        activity.startActivity(Intent.createChooser(send, null))
    }

    private fun uriOf(file: File, name: String): Uri =
        FileProvider.getUriForFile(activity, "${activity.packageName}.files", file, name)
}

fun typeOf(name: String): String {
    val extension = name.substringAfterLast('.', "").lowercase()
    return MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension)
        ?: "application/octet-stream"
}
