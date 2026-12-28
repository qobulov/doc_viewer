package com.azizbek.doc_viewer

import android.app.Activity
import com.googlecode.leptonica.android.Binarize
import com.googlecode.leptonica.android.Pix
import com.googlecode.leptonica.android.ReadFile
import com.googlecode.leptonica.android.Rotate
import com.googlecode.leptonica.android.Skew
import com.googlecode.tesseract.android.ResultIterator
import com.googlecode.tesseract.android.TessBaseAPI
import com.googlecode.tesseract.android.TessBaseAPI.PageIteratorLevel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import kotlin.math.abs

/** Reads the text of a picture with Tesseract, on the device itself. */
class TextRecognition(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private var last: Reading? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "read" -> read(call, result)
            "stop" -> {
                last?.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun read(call: MethodCall, result: MethodChannel.Result) {
        val pixels: ByteArray = call.argument("pixels")!!
        val width: Int = call.argument("width")!!
        val height: Int = call.argument("height")!!
        val reading = Reading()
        last = reading
        worker.execute {
            val outcome = runCatching { reading.run(languageFiles(), pixels, width, height) }
            activity.runOnUiThread {
                outcome.fold(result::success) { result.error("text", it.message, null) }
            }
        }
    }

    /** Tesseract reads its languages from a folder, not from the APK. */
    private fun languageFiles(): File {
        val home = File(activity.noBackupFilesDir, "ocr")
        val target = File(home, "tessdata").apply { mkdirs() }
        for (name in LANGUAGES.map { "$it.traineddata" }) {
            val file = File(target, name)
            if (file.exists()) continue
            // Under another name until it is whole.
            val part = File(target, "$name.part")
            activity.assets.open("tessdata/$name").use { source ->
                part.outputStream().use(source::copyTo)
            }
            check(part.renameTo(file)) { "Cannot write $name" }
        }
        return home
    }
}

/** The order matters: the first language decides where two are equally likely. */
private val LANGUAGES = listOf("uzb", "uzb_cyrl", "rus", "eng")

/** Less than this is often a page that lies on its head. */
private const val SURE = 70

/** Words that are less sure than this are lines and spots. */
private const val LEAST = 20

/** One picture; can be stopped from another thread. */
private class Reading {
    private var engine: TessBaseAPI? = null
    private var isStopped = false

    @Synchronized
    fun stop() {
        isStopped = true
        engine?.stop()
    }

    fun run(languages: File, pixels: ByteArray, width: Int, height: Int): Map<String, Any> {
        val page = straight(ReadFile.readBytes8(pixels, width, height))
        val api = TessBaseAPI()
        try {
            check(api.init(languages.path, LANGUAGES.joinToString("+"))) { "Tesseract did not start" }
            // Finds columns and sideways text; the default takes all as one block.
            api.setPageSegMode(TessBaseAPI.PageSegMode.PSM_AUTO)
            synchronized(this) { engine = api }
            val first = read(api, page)
            if (first.confidence >= SURE || first.texts.isEmpty()) return first.toMap()
            val turned = Page(Rotate.rotateOrth(page.picture, 2), page.angle + 180)
            val second = try {
                read(api, turned)
            } finally {
                turned.picture.recycle()
            }
            return maxOf(first, second, compareBy { it.confidence }).toMap()
        } finally {
            synchronized(this) { engine = null }
            api.recycle()
            page.picture.recycle()
        }
    }

    private fun read(api: TessBaseAPI, page: Page): Found {
        val found = Found(page)
        if (synchronized(this) { isStopped }) return found
        api.setImage(page.picture)
        // Only this call can be stopped; the words are then ready.
        api.getHOCRText(0)
        if (synchronized(this) { isStopped }) return found
        val words = api.resultIterator ?: return found
        try {
            words.begin()
            do found.add(words) while (words.next(PageIteratorLevel.RIL_SYMBOL))
        } finally {
            words.delete()
        }
        found.confidence = api.meanConfidence()
        return found
    }

    /** Lines that are not level get mixed up. */
    private fun straight(picture: Pix): Page {
        // The angle can be found in a picture of only black and white.
        val lines = Binarize.otsuAdaptiveThreshold(picture)
        val angle = Skew.findSkew(lines)
        lines.recycle()
        if (abs(angle) < 0.5f) return Page(picture, 0f)
        val turned = Rotate.rotate(picture, angle) ?: return Page(picture, 0f)
        picture.recycle()
        return Page(turned, angle)
    }
}

/** The picture as it is read, turned clockwise by [angle] degrees around its middle. */
private class Page(val picture: Pix, val angle: Float)

private class Found(page: Page) {
    private val angle = page.angle.toDouble()
    private val width = page.picture.width
    private val height = page.picture.height
    private val places = mutableListOf<Int>()
    private var word = -1
    private var line = -1
    private var paragraph = -1
    private var lineBox = IntArray(4)
    private var isSure = false
    val texts = mutableListOf<String>()
    var confidence = 0

    /** The letter where [letters] stands. */
    fun add(letters: ResultIterator) {
        if (letters.isAtBeginningOf(PageIteratorLevel.RIL_PARA)) paragraph++
        if (letters.isAtBeginningOf(PageIteratorLevel.RIL_TEXTLINE)) {
            line++
            lineBox = letters.getBoundingBox(PageIteratorLevel.RIL_TEXTLINE)
        }
        if (letters.isAtBeginningOf(PageIteratorLevel.RIL_WORD)) {
            word++
            isSure = letters.confidence(PageIteratorLevel.RIL_WORD) >= LEAST
        }
        val text = letters.getUTF8Text(PageIteratorLevel.RIL_SYMBOL)?.trim()
        if (text.isNullOrEmpty() || !isSure) return
        val (left, top, right, bottom) = letters.getBoundingBox(PageIteratorLevel.RIL_SYMBOL)
        val (lineLeft, lineTop, lineRight, lineBottom) = lineBox
        val isSideways = lineRight - lineLeft < lineBottom - lineTop
        texts += text
        // All letters of a line are equally high; in sideways text, equally wide.
        places += if (isSideways) {
            listOf(lineLeft, top, lineRight, bottom)
        } else {
            listOf(left, lineTop, right, lineBottom)
        }
        places += listOf(word, line, paragraph, if (isSideways) 1 else 0)
    }

    fun toMap() = mapOf(
        "texts" to texts,
        "places" to places.toIntArray(),
        "confidence" to confidence,
        "width" to width,
        "height" to height,
        "angle" to angle,
    )
}
