package com.beyinfotech.leemonboss

import android.graphics.BitmapFactory
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private val ocrExecutor = Executors.newSingleThreadExecutor()

    override fun onDestroy() {
        ocrExecutor.shutdown()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "leemon_boss/invoice_ocr")
            .setMethodCallHandler { call, result ->
                if (call.method != "recognize") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val path = call.argument<String>("path")
                if (path == null) {
                    result.error("IMAGE", "Не указано фото", null)
                    return@setMethodCallHandler
                }
                val segmentation = call.argument<Int>("psm") ?: TessBaseAPI.PageSegMode.PSM_SPARSE_TEXT
                ocrExecutor.execute {
                    try {
                        val directory = File(filesDir, "invoice_ocr_best_v2")
                        val tessdata = File(directory, "tessdata").apply { mkdirs() }
                        for (language in listOf("rus", "eng")) {
                            val target = File(tessdata, "$language.traineddata")
                            if (!target.exists()) {
                                val temporary = File(tessdata, "$language.tmp")
                                assets.open("tessdata/$language.traineddata").use { input ->
                                    temporary.outputStream().use { output -> input.copyTo(output) }
                                }
                                check(temporary.renameTo(target)) { "Не удалось подготовить OCR" }
                            }
                        }
                        val bitmap = BitmapFactory.decodeFile(path)
                            ?: error("Не удалось открыть фото")
                        val api = TessBaseAPI()
                        try {
                            check(api.init(directory.absolutePath + "/", "rus+eng", TessBaseAPI.OEM_LSTM_ONLY))
                            val words = mutableListOf<Map<String, Any>>()
                            val regions = call.argument<List<Map<String, Any>>>("regions")
                                ?: listOf(mapOf("left" to 0.0, "top" to 0.0, "right" to 1.0, "bottom" to 1.0))
                            for (region in regions) {
                                val left = ((region["left"] as Number).toDouble() * bitmap.width).toInt().coerceIn(0, bitmap.width - 1)
                                val top = ((region["top"] as Number).toDouble() * bitmap.height).toInt().coerceIn(0, bitmap.height - 1)
                                val right = ((region["right"] as Number).toDouble() * bitmap.width).toInt().coerceIn(left + 1, bitmap.width)
                                val bottom = ((region["bottom"] as Number).toDouble() * bitmap.height).toInt().coerceIn(top + 1, bitmap.height)
                                val padding = 24
                                val crop = Bitmap.createBitmap(right-left+padding*2, bottom-top+padding*2, Bitmap.Config.ARGB_8888)
                                Canvas(crop).apply {
                                    drawColor(Color.WHITE)
                                    drawBitmap(bitmap, android.graphics.Rect(left, top, right, bottom),
                                        android.graphics.Rect(padding, padding, right-left+padding, bottom-top+padding), null)
                                }
                                try {
                                    api.pageSegMode = segmentation
                                    api.setVariable("tessedit_char_whitelist", if (region["numeric"] == true) "0123456789.," else "")
                                    api.setImage(crop)
                                    api.getUTF8Text()
                                    val iterator = api.resultIterator
                                    if (iterator != null) {
                                        try {
                                            iterator.begin()
                                            do {
                                                val level = TessBaseAPI.PageIteratorLevel.RIL_WORD
                                                val text = iterator.getUTF8Text(level)?.trim().orEmpty()
                                                val box = iterator.getBoundingBox(level)
                                                if (text.isNotEmpty() && box != null) {
                                                    words.add(mapOf("text" to text,
                                                        "left" to (box[0]-padding+left).toDouble()/bitmap.width,
                                                        "top" to (box[1]-padding+top).toDouble()/bitmap.height,
                                                        "right" to (box[2]-padding+left).toDouble()/bitmap.width,
                                                        "bottom" to (box[3]-padding+top).toDouble()/bitmap.height,
                                                        "confidence" to iterator.confidence(level).toDouble()/100))
                                                }
                                            } while (iterator.next(TessBaseAPI.PageIteratorLevel.RIL_WORD))
                                        } finally { iterator.delete() }
                                    }
                                    api.clear()
                                } finally { crop.recycle() }
                            }
                            runOnUiThread { result.success(words) }
                        } finally {
                            api.recycle()
                            bitmap.recycle()
                        }
                    } catch (error: Throwable) {
                        runOnUiThread { result.error("OCR", "Не удалось распознать фото. Попробуйте переснять.", null) }
                    }
                }
            }
    }
}
