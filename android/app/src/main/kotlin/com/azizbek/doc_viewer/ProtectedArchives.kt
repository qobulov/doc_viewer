package com.azizbek.doc_viewer

import com.github.junrar.Archive
import com.github.junrar.exception.UnsupportedRarMethodException
import com.github.junrar.exception.UnsupportedRarVersionException
import com.github.junrar.rarfile.FileHeader
import java.io.File
import java.io.IOException
import org.apache.commons.compress.PasswordRequiredException
import org.apache.commons.compress.archivers.sevenz.SevenZArchiveEntry
import org.apache.commons.compress.archivers.sevenz.SevenZFile

/** The password is missing or wrong. */
internal class ArchivePasswordException : IOException()

/** RAR and 7Z files with a password, which libarchive cannot open. */
internal object ProtectedArchives {
    private val RAR = byteArrayOf(0x52, 0x61, 0x72, 0x21, 0x1A, 0x07)
    private val SEVEN_Z = byteArrayOf(0x37, 0x7A, 0xBC.toByte(), 0xAF.toByte(), 0x27, 0x1C)

    fun canRead(path: String): Boolean = isRar(path) || startsWith(path, SEVEN_Z)

    fun list(path: String, password: String?): List<Map<String, Any>> =
        if (isRar(path)) listRar(path, password) else listSevenZ(path, password)

    fun unpack(path: String, index: Int, target: File, password: String?) =
        if (isRar(path)) {
            unpackRar(path, index, target, password)
        } else {
            unpackSevenZ(path, index, target, password)
        }

    fun unpackAll(path: String, folder: File, password: String?) =
        if (isRar(path)) unpackAllRar(path, folder, password) else unpackAllSevenZ(path, folder, password)

    private fun unpackAllRar(path: String, folder: File, password: String?) =
        openRar(path, password) { rar ->
            for (header in rar.fileHeaders) {
                val target = placeIn(folder, header.fileName) ?: continue
                if (header.isDirectory) {
                    target.mkdirs()
                    continue
                }
                target.parentFile!!.mkdirs()
                passwordErrors(header.isEncrypted) {
                    target.outputStream().buffered().use { rar.extractFile(header, it) }
                }
            }
        }

    /** In the order of the file: looking for each entry again would be slow. */
    private fun unpackAllSevenZ(path: String, folder: File, password: String?) =
        openSevenZ(path, password) { file ->
            passwordErrors(password != null) {
                generateSequence { file.nextEntry }.forEach { entry ->
                    val target = placeIn(folder, entry.name ?: "") ?: return@forEach
                    if (entry.isDirectory) {
                        target.mkdirs()
                    } else {
                        target.parentFile!!.mkdirs()
                        target.outputStream().use { file.getInputStream(entry).copyTo(it) }
                    }
                }
            }
        }

    private fun isRar(path: String) = startsWith(path, RAR)

    private fun startsWith(path: String, signature: ByteArray): Boolean {
        val start = ByteArray(signature.size)
        File(path).inputStream().use { it.read(start) }
        return start.contentEquals(signature)
    }

    private fun listRar(path: String, password: String?) = openRar(path, password) { rar ->
        rar.fileHeaders.mapIndexed { index, header ->
            mapOf(
                "index" to index,
                "path" to header.fileName,
                "isFolder" to header.isDirectory,
                "size" to header.fullUnpackSize,
                "modified" to (header.lastModifiedTime?.toMillis() ?: 0L),
                "isLocked" to header.isEncrypted,
                "isProtected" to true,
            )
        }
    }

    private fun unpackRar(path: String, index: Int, target: File, password: String?) =
        openRar(path, password) { rar ->
            val header: FileHeader = rar.fileHeaders[index]
            passwordErrors(header.isEncrypted) {
                target.outputStream().buffered().use { rar.extractFile(header, it) }
            }
        }

    private fun <T> openRar(path: String, password: String?, use: (Archive) -> T): T {
        // Only a protected list of files makes the opening fail because of a password.
        val rar = passwordErrors(password != null) { Archive(File(path), password) }
        return rar.use {
            if (it.isEncrypted && it.hasBrokenHeaders()) throw ArchivePasswordException()
            use(it)
        }
    }

    private fun listSevenZ(path: String, password: String?) = openSevenZ(path, password) { file ->
        file.entries.mapIndexed { index, entry ->
            mapOf(
                "index" to index,
                "path" to (entry.name ?: ""),
                "isFolder" to entry.isDirectory,
                "size" to entry.size,
                "modified" to
                    if (entry.hasLastModifiedDate) entry.lastModifiedTime.toMillis() else 0L,
                // The file does not say which of its parts are protected.
                "isLocked" to entry.hasStream(),
                "isProtected" to true,
            )
        }
    }

    private fun unpackSevenZ(path: String, index: Int, target: File, password: String?) =
        openSevenZ(path, password) { file ->
            val entry: SevenZArchiveEntry = file.entries.elementAt(index)
            passwordErrors(password != null) {
                target.outputStream().use { file.getInputStream(entry).copyTo(it) }
            }
        }

    private fun <T> openSevenZ(path: String, password: String?, use: (SevenZFile) -> T): T {
        val builder = SevenZFile.builder().setFile(File(path))
        if (password != null) builder.setPassword(password.toCharArray())
        return passwordErrors(password != null) { builder.get() }.use(use)
    }

    /** With a wrong password the data is only noise, so the libraries report damage. */
    private fun <T> passwordErrors(isProtected: Boolean, work: () -> T): T =
        try {
            work()
        } catch (error: Exception) {
            val isMissing = error is PasswordRequiredException ||
                error is com.github.junrar.exception.WrongPasswordException
            val isUnsupported = error is UnsupportedRarMethodException ||
                error is UnsupportedRarVersionException ||
                error.message?.startsWith("Unsupported") == true
            if (isMissing || (isProtected && !isUnsupported)) throw ArchivePasswordException()
            throw error
        }
}
