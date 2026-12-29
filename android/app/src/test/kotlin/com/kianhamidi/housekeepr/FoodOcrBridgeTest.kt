package com.kianhamidi.housekeepr

import android.graphics.Bitmap
import android.graphics.Color
import android.media.ExifInterface
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.ByteArrayOutputStream
import java.io.File

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [34])
class FoodOcrBridgeTest {

    private class FakeResult : MethodChannel.Result {
        var successCalled = false
        var successValue: Any? = null
        var notImplementedCalled = false

        override fun success(result: Any?) {
            successCalled = true
            successValue = result
        }

        override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
            throw AssertionError("Unexpected error: $errorCode $errorMessage")
        }

        override fun notImplemented() {
            notImplementedCalled = true
        }
    }

    private fun createJpegBytes(width: Int, height: Int): ByteArray {
        val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
        bitmap.eraseColor(Color.WHITE)
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 90, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun writeJpegWithOrientation(orientation: Int): ByteArray {
        val tempFile = File.createTempFile("exif_test_", ".jpg")
        try {
            tempFile.writeBytes(createJpegBytes(64, 64))
            val exif = ExifInterface(tempFile.absolutePath)
            exif.setAttribute(ExifInterface.TAG_ORIENTATION, orientation.toString())
            exif.saveAttributes()
            return tempFile.readBytes()
        } finally {
            tempFile.delete()
        }
    }

    @Test
    fun onMethodCall_unknownMethod_returnsNotImplemented() {
        val result = FakeResult()
        FoodOcrBridge.onMethodCall(MethodCall("unknownMethod", null), result)
        assertTrue(result.notImplementedCalled)
    }

    @Test
    fun onMethodCall_emptyBytes_returnsNull() {
        val result = FakeResult()
        FoodOcrBridge.onMethodCall(
            MethodCall("recognizeText", mapOf("imageBytes" to ByteArray(0))),
            result,
        )
        assertTrue(result.successCalled)
        assertNull(result.successValue)
    }

    @Test
    fun onMethodCall_corruptBytes_returnsNull() {
        val result = FakeResult()
        FoodOcrBridge.onMethodCall(
            MethodCall("recognizeText", mapOf("imageBytes" to byteArrayOf(1, 2, 3, 4))),
            result,
        )
        assertTrue(result.successCalled)
        assertNull(result.successValue)
    }

    @Test
    fun readExifRotationDegrees_mapsStandardOrientations() {
        assertEquals(
            0,
            FoodOcrBridge.readExifRotationDegrees(
                writeJpegWithOrientation(ExifInterface.ORIENTATION_NORMAL),
            ),
        )
        assertEquals(
            90,
            FoodOcrBridge.readExifRotationDegrees(
                writeJpegWithOrientation(ExifInterface.ORIENTATION_ROTATE_90),
            ),
        )
        assertEquals(
            180,
            FoodOcrBridge.readExifRotationDegrees(
                writeJpegWithOrientation(ExifInterface.ORIENTATION_ROTATE_180),
            ),
        )
        assertEquals(
            270,
            FoodOcrBridge.readExifRotationDegrees(
                writeJpegWithOrientation(ExifInterface.ORIENTATION_ROTATE_270),
            ),
        )
    }

    @Test
    fun decodeBoundedBitmap_downsamplesOversizedImage() {
        val bytes = createJpegBytes(4000, 2000)
        val decoded = FoodOcrBridge.decodeBoundedBitmap(bytes, maxDim = 2048)
        assertNotNull(decoded)
        assertTrue("width=${decoded!!.width}", decoded.width <= 2048)
        assertTrue("height=${decoded.height}", decoded.height <= 2048)
        decoded.recycle()
    }
}
