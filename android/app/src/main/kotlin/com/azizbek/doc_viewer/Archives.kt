package com.azizbek.doc_viewer

import android.app.Activity
import android.os.ParcelFileDescriptor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.charset.CharacterCodingException
import java.nio.charset.Charset
import kotlin.concurrent.thread
import me.zhanghai.android.libarchive.Archive
import me.zhanghai.android.libarchive.ArchiveEntry
import me.zhanghai.android.libarchive.ArchiveException

/** Lists the files of an archive and unpacks one of them. */
class Archives(private val activity: Activity) : MethodChannel.MethodCallHandler {
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val archive: String = call.argument("archive")!!
        when (call.method) {
            "list" -> run(result) { list(archive, call.argument("password")) }
            "unpack" -> run(result) {
                val index: Int = call.argument("index")!!
                val target = File(call.argument<String>("target")!!)
                val password: String? = call.argument("password")
                if (call.argument("isProtected")!!) {
                    ProtectedArchives.unpack(archive, index, target, password)
                } else {
                    unpack(archive, index, target, password)
                }
                null
            }
            "unpackAll" -> run(result) {
                val folder = File(call.argument<String>("folder")!!)
                unpackAll(archive, folder, call.argument("name")!!, call.argument("password"))
                null
            }
            else -> result.notImplemented()
        }
    }

    private fun run(result: MethodChannel.Result, work: () -> Any?) {
        thread {
            val outcome = runCatching(work)
            activity.runOnUiThread {
                outcome.fold(result::success) {
                    val code = if (it is ArchivePasswordException) "password" else "archive"
                    result.error(code, it.message, null)
                }
            }
        }
    }

    private fun list(archive: String, password: String?): List<Map<String, Any>> {
        if (!ProtectedArchives.canRead(archive)) return list(archive)
        if (password != null) return ProtectedArchives.list(archive, password)
        val entries = runCatching { list(archive) }.getOrNull()
        val isProtected = entries == null || entries.any { it["isLocked"] == true }
        return if (isProtected) ProtectedArchives.list(archive, null) else entries!!
    }

    private fun list(archive: String): List<Map<String, Any>> {
        val entries = mutableListOf<Map<String, Any>>()
        read(archive, null) { handle, entry, index ->
            val type = ArchiveEntry.filetype(entry)
            // Links and devices have nothing to show.
            if (type == 0 || type == ArchiveEntry.AE_IFREG || type == ArchiveEntry.AE_IFDIR) {
                entries += mapOf(
                    "index" to index,
                    // One compressed file has no name in it.
                    "path" to if (isRaw(handle)) "" else nameOf(entry),
                    "isFolder" to (type == ArchiveEntry.AE_IFDIR),
                    "size" to if (ArchiveEntry.sizeIsSet(entry)) ArchiveEntry.size(entry) else -1L,
                    "modified" to ArchiveEntry.mtime(entry) * 1000,
                    "isLocked" to ArchiveEntry.isEncrypted(entry),
                    "isProtected" to false,
                )
            }
            true
        }
        return entries
    }

    private fun unpack(archive: String, wanted: Int, target: File, password: String?) {
        var isFound = false
        read(archive, password) { handle, entry, index ->
            if (index != wanted) return@read true
            isFound = true
            writeEntry(handle, entry, target)
            false
        }
        if (!isFound) throw IOException("The file is not in the archive")
    }

    /** Into the new [folder], which goes away again when something fails. */
    private fun unpackAll(archive: String, folder: File, onlyName: String, password: String?) {
        if (!folder.mkdirs()) throw IOException("The folder cannot be made")
        try {
            // The other reader is slower, so it is only for what needs it.
            val isProtected = ProtectedArchives.canRead(archive) &&
                list(archive, password).any { it["isProtected"] == true }
            if (isProtected) {
                ProtectedArchives.unpackAll(archive, folder, password)
            } else {
                unpackAllFiles(archive, folder, onlyName, password)
            }
        } catch (error: Exception) {
            folder.deleteRecursively()
            throw error
        }
    }

    private fun unpackAllFiles(archive: String, folder: File, onlyName: String, password: String?) {
        read(archive, password) { handle, entry, _ ->
            val type = ArchiveEntry.filetype(entry)
            val path = if (isRaw(handle)) onlyName else nameOf(entry)
            val target = placeIn(folder, path)
            if (target != null && type == ArchiveEntry.AE_IFDIR) {
                target.mkdirs()
            } else if (target != null && (type == 0 || type == ArchiveEntry.AE_IFREG)) {
                target.parentFile!!.mkdirs()
                writeEntry(handle, entry, target)
            }
            true
        }
    }

    private fun writeEntry(handle: Long, entry: Long, target: File) {
        val isLocked = ArchiveEntry.isEncrypted(entry)
        val mode = ParcelFileDescriptor.MODE_CREATE or
            ParcelFileDescriptor.MODE_WRITE_ONLY or ParcelFileDescriptor.MODE_TRUNCATE
        try {
            ParcelFileDescriptor.open(target, mode).use { Archive.readDataIntoFd(handle, it.fd) }
        } catch (error: ArchiveException) {
            val isPassword = error.message?.contains("passphrase", ignoreCase = true) == true
            throw if (isLocked && isPassword) ArchivePasswordException() else error
        }
    }

    /** Goes over the files until [visit] returns false. */
    private fun read(path: String, password: String?, visit: (Long, Long, Int) -> Boolean) {
        val archive = Archive.readNew()
        try {
            Archive.setCharset(archive, Charsets.UTF_8.name().toByteArray())
            Archive.readSupportFilterAll(archive)
            Archive.readSupportFormatAll(archive)
            // Takes anything, so only for what is surely compressed.
            if (isCompressed(path)) Archive.readSupportFormatRaw(archive)
            if (password != null) Archive.readAddPassphrase(archive, password.toByteArray())
            Archive.readOpenFileName(archive, path.toByteArray(), BLOCK_SIZE)
            var index = 0
            while (true) {
                val entry = Archive.readNextHeader(archive)
                if (entry == 0L || !visit(archive, entry, index++)) return
            }
        } finally {
            Archive.free(archive)
        }
    }

    private fun isRaw(archive: Long): Boolean =
        Archive.format(archive) and Archive.FORMAT_BASE_MASK == Archive.FORMAT_RAW

    private fun isCompressed(path: String): Boolean {
        val start = File(path).inputStream().use { input ->
            ByteArray(6).also { input.read(it) }
        }
        return COMPRESSED.any { magic -> magic.indices.all { start[it] == magic[it].toByte() } }
    }

    private fun nameOf(entry: Long): String {
        val bytes = ArchiveEntry.pathname(entry) ?: return ArchiveEntry.pathnameUtf8(entry) ?: ""
        return try {
            Charsets.UTF_8.newDecoder().decode(ByteBuffer.wrap(bytes)).toString()
        } catch (_: CharacterCodingException) {
            // Russian Windows writes ZIP files with the letters of DOS.
            String(bytes, Charset.forName("IBM866"))
        }
    }

    private companion object {
        const val BLOCK_SIZE = 64L * 1024

        /** How GZ, BZ2, XZ, ZST and LZ4 files begin. */
        val COMPRESSED = listOf(
            intArrayOf(0x1F, 0x8B),
            intArrayOf(0x42, 0x5A, 0x68),
            intArrayOf(0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00),
            intArrayOf(0x28, 0xB5, 0x2F, 0xFD),
            intArrayOf(0x04, 0x22, 0x4D, 0x18),
        )
    }
}

/** Null for a path that leads out of [folder]. Names keep only signs that memory cards allow. */
internal fun placeIn(folder: File, path: String): File? {
    val parts = path.replace('\\', '/').split('/').filter { it.isNotEmpty() && it != "." }
    if (parts.isEmpty() || ".." in parts) return null
    return parts.fold(folder) { parent, name ->
        File(parent, name.replace(Regex("[:*?\"<>|\u0000-\u001f]"), "_"))
    }
}
