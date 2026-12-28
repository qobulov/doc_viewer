package com.azizbek.doc_viewer

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import kotlin.concurrent.thread

/** Writes a file from the cache to the place the user picks, or over a file they opened. */
class FileSaving(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private class Waiting(val path: String, val result: MethodChannel.Result)

    private var waiting: Waiting? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val path: String = call.argument("path") ?: ""
        when (call.method) {
            "saveAs" -> askPlace(path, call.argument("name")!!, result)
            "replace" -> {
                val target = Uri.parse(call.argument("uri")!!)
                write(result) { overwrite(path, target, isNew = false) }
            }
            "modified" -> result.success(modified(Uri.parse(call.argument("uri")!!)))
            else -> result.notImplemented()
        }
    }

    private fun askPlace(path: String, name: String, result: MethodChannel.Result) {
        if (waiting != null) return result.error("busy", "Already saving", null)
        val request = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(typeOf(name))
            .putExtra(Intent.EXTRA_TITLE, name)
        try {
            activity.startActivityForResult(request, REQUEST_CODE)
            waiting = Waiting(path, result)
        } catch (error: Exception) {
            result.error("save", error.message, null)
        }
    }

    /** Whether the answer was for this class. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) return false
        val (path, result) = waiting?.let { it.path to it.result } ?: return true
        waiting = null
        val target = data?.data?.takeIf { resultCode == Activity.RESULT_OK }
        if (target == null) {
            result.success(false)
            return true
        }
        write(result) { overwrite(path, target, isNew = true) }
        return true
    }

    /** In milliseconds; null when the target is not there and 0 when nobody tells the time. */
    private fun modified(target: Uri): Long? {
        if (target.scheme == "file") return File(target.path!!).takeIf(File::exists)?.lastModified()
        val columns = arrayOf(DocumentsContract.Document.COLUMN_LAST_MODIFIED)
        val time = runCatching {
            activity.contentResolver.query(target, columns, null, null, null)?.use {
                if (it.moveToFirst()) it.getLong(0) else null
            }
        }.getOrNull()
        return time ?: runCatching {
            activity.contentResolver.openFileDescriptor(target, "r")?.use { 0L }
        }.getOrNull()
    }

    /** Writes all of the file at [path] or leaves the target as it was. */
    private fun overwrite(path: String, target: Uri, isNew: Boolean) {
        if (target.scheme == "file") return replaceFile(path, File(target.path!!))
        val before = File.createTempFile("before", null, activity.cacheDir)
        try {
            // Writing begins with emptying the target, so its content is kept first.
            activity.contentResolver.openInputStream(target)?.use { input ->
                before.outputStream().use(input::copyTo)
            }
            runCatching { copy(path, target) }.onFailure {
                if (isNew && before.length() == 0L) {
                    runCatching { DocumentsContract.deleteDocument(activity.contentResolver, target) }
                } else {
                    copy(before.path, target)
                }
            }.getOrThrow()
        } finally {
            before.delete()
        }
    }

    /** The old file is there until the new one is complete, also when the app is closed. */
    private fun replaceFile(path: String, target: File) {
        val draft = File(target.parentFile, ".${target.name}.new")
        try {
            FileOutputStream(draft).use { output ->
                File(path).inputStream().use { it.copyTo(output) }
                output.fd.sync()
            }
            if (!draft.renameTo(target)) throw IOException("The file cannot be replaced")
        } finally {
            draft.delete()
        }
    }

    private fun write(result: MethodChannel.Result, work: () -> Unit) {
        thread {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                outcome.fold({ result.success(true) }) { result.error("save", it.message, null) }
            }
        }
    }

    private fun copy(path: String, target: Uri) {
        // "wt" cuts what is left of a longer old file.
        val output = activity.contentResolver.openOutputStream(target, "wt")
            ?: throw IOException("No access to the file")
        output.use { File(path).inputStream().use { input -> input.copyTo(it) } }
    }

    private companion object {
        const val REQUEST_CODE = 7301
    }
}
