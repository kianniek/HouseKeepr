package com.kianhamidi.housekeepr

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.ExifInterface
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayInputStream
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.max

object FoodOcrBridge {
    const val METHOD_CHANNEL = "housekeepr/food_ocr"
    private const val MAX_IMAGE_DIMENSION = 2048

    private val recognizer by lazy {
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    }

    private val labelKeywordRegex = Regex(
        "\\b(nutrition|voedingswaarde|voedingswaarden|kcal|energie|energy|calories|protein|eiwit|eiwitten|carb|koolhydraten|fat|vet|vetten|vezels|fiber|suikers|sugars|zout|salt)\\b",
        RegexOption.IGNORE_CASE,
    )

    fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "recognizeText" -> handleRecognizeText(call, result)
            "detectLabelBounds" -> handleDetectLabelBounds(call, result)
            else -> result.notImplemented()
        }
    }

    private fun handleRecognizeText(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("imageBytes")
        if (bytes == null || bytes.isEmpty()) {
            result.success(null)
            return
        }
        val rotationDegrees = readExifRotationDegrees(bytes)
        val bitmap = decodeBoundedBitmap(bytes, MAX_IMAGE_DIMENSION)
        if (bitmap == null) {
            result.success(null)
            return
        }

        val replied = AtomicBoolean(false)
        fun replyOnce(value: String?) {
            if (replied.compareAndSet(false, true)) {
                result.success(value)
            }
        }

        val image = runCatching { InputImage.fromBitmap(bitmap, rotationDegrees) }
            .getOrElse {
                if (!bitmap.isRecycled) {
                    bitmap.recycle()
                }
                replyOnce(null)
                return
            }
        runCatching {
            recognizer.process(image)
                .addOnSuccessListener { visionText ->
                    val text = visionText.text.trim()
                    replyOnce(text.ifEmpty { null })
                }
                .addOnFailureListener {
                    replyOnce(null)
                }
                .addOnCompleteListener {
                    if (!bitmap.isRecycled) {
                        bitmap.recycle()
                    }
                }
        }.onFailure {
            if (!bitmap.isRecycled) {
                bitmap.recycle()
            }
            replyOnce(null)
        }
    }

    private fun handleDetectLabelBounds(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.argument<ByteArray>("imageBytes")
        if (bytes == null || bytes.isEmpty()) {
            result.success(null)
            return
        }
        val rotationDegrees = readExifRotationDegrees(bytes)
        val bitmap = decodeBoundedBitmap(bytes, MAX_IMAGE_DIMENSION)
        if (bitmap == null) {
            result.success(null)
            return
        }

        val replied = AtomicBoolean(false)
        fun replyOnce(value: Map<String, Any?>?) {
            if (replied.compareAndSet(false, true)) {
                result.success(value)
            }
        }

        val imageW = bitmap.width.toDouble().coerceAtLeast(1.0)
        val imageH = bitmap.height.toDouble().coerceAtLeast(1.0)
        val image = runCatching { InputImage.fromBitmap(bitmap, rotationDegrees) }
            .getOrElse {
                if (!bitmap.isRecycled) bitmap.recycle()
                replyOnce(null)
                return
            }

        runCatching {
            recognizer.process(image)
                .addOnSuccessListener { visionText ->
                    val matchingBlocks = visionText.textBlocks.filter { block ->
                        labelKeywordRegex.containsMatchIn(block.text)
                    }
                    if (matchingBlocks.isEmpty()) {
                        replyOnce(
                            mapOf(
                                "found" to false,
                                "guidance" to "Hold steady and align the nutrition label inside the frame.",
                            ),
                        )
                        return@addOnSuccessListener
                    }
                    var minL = Int.MAX_VALUE
                    var minT = Int.MAX_VALUE
                    var maxR = 0
                    var maxB = 0
                    for (block in matchingBlocks) {
                        val box = block.boundingBox ?: continue
                        if (box.left < minL) minL = box.left
                        if (box.top < minT) minT = box.top
                        if (box.right > maxR) maxR = box.right
                        if (box.bottom > maxB) maxB = box.bottom
                    }
                    if (minL == Int.MAX_VALUE || maxR <= minL || maxB <= minT) {
                        replyOnce(
                            mapOf(
                                "found" to false,
                                "guidance" to "Move slightly closer so all nutrition values are sharp.",
                            ),
                        )
                        return@addOnSuccessListener
                    }
                    replyOnce(
                        mapOf(
                            "found" to true,
                            "left" to (minL / imageW).coerceIn(0.0, 1.0),
                            "top" to (minT / imageH).coerceIn(0.0, 1.0),
                            "width" to ((maxR - minL) / imageW).coerceIn(0.01, 1.0),
                            "height" to ((maxB - minT) / imageH).coerceIn(0.01, 1.0),
                            "guidance" to "Nutrition label detected and cropped.",
                        ),
                    )
                }
                .addOnFailureListener { replyOnce(null) }
                .addOnCompleteListener {
                    if (!bitmap.isRecycled) bitmap.recycle()
                }
        }.onFailure {
            if (!bitmap.isRecycled) bitmap.recycle()
            replyOnce(null)
        }
    }

    internal fun readExifRotationDegrees(bytes: ByteArray): Int {
        return runCatching {
            ByteArrayInputStream(bytes).use { stream ->
                val exif = ExifInterface(stream)
                when (
                    exif.getAttributeInt(
                        ExifInterface.TAG_ORIENTATION,
                        ExifInterface.ORIENTATION_NORMAL,
                    )
                ) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> 90
                    ExifInterface.ORIENTATION_ROTATE_180 -> 180
                    ExifInterface.ORIENTATION_ROTATE_270 -> 270
                    else -> 0
                }
            }
        }.getOrDefault(0)
    }

    internal fun decodeBoundedBitmap(bytes: ByteArray, maxDim: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val largestSide = max(bounds.outWidth, bounds.outHeight)
        if (largestSide <= 0) {
            return null
        }
        var sampleSize = 1
        while (largestSide / sampleSize > maxDim) {
            sampleSize *= 2
        }
        val decodeOpts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize
            inPreferredConfig = Bitmap.Config.ARGB_8888
        }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, decodeOpts)
    }
}
