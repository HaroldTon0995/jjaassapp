package com.example.jjaassapp2

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private val imageConverterChannel = "jjaass/image_converter"
    private val imageExecutor = Executors.newSingleThreadExecutor()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            imageConverterChannel,
        ).setMethodCallHandler { call, result ->
            if (call.method != "convertToWebp") {
                result.notImplemented()
                return@setMethodCallHandler
            }

            val bytes = call.argument<ByteArray>("bytes")
            val quality = (call.argument<Int>("quality") ?: 80).coerceIn(1, 100)
            val maxDimension = call.argument<Int>("maxDimension") ?: 0

            if (bytes == null || bytes.isEmpty()) {
                result.error("INVALID_ARGS", "Image bytes are empty.", null)
                return@setMethodCallHandler
            }

            imageExecutor.execute {
                var decoded: Bitmap? = null
                var scaled: Bitmap? = null
                try {
                    val sourceBitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    if (sourceBitmap == null) {
                        runOnUiThread {
                            result.error("DECODE_FAILED", "Could not decode image bytes.", null)
                        }
                        return@execute
                    }
                    decoded = sourceBitmap

                    val targetBitmap = if (
                        maxDimension > 0 &&
                        (sourceBitmap.width > maxDimension || sourceBitmap.height > maxDimension)
                    ) {
                        val scale = maxDimension.toFloat() / max(sourceBitmap.width, sourceBitmap.height).toFloat()
                        val targetW = (sourceBitmap.width * scale).roundToInt().coerceAtLeast(1)
                        val targetH = (sourceBitmap.height * scale).roundToInt().coerceAtLeast(1)
                        val resized = Bitmap.createScaledBitmap(sourceBitmap, targetW, targetH, true)
                        scaled = resized
                        resized
                    } else {
                        sourceBitmap
                    }

                    val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        Bitmap.CompressFormat.WEBP_LOSSY
                    } else {
                        @Suppress("DEPRECATION")
                        Bitmap.CompressFormat.WEBP
                    }

                    val output = ByteArrayOutputStream()
                    val ok = targetBitmap.compress(format, quality, output)
                    if (!ok) {
                        runOnUiThread {
                            result.error("ENCODE_FAILED", "Failed to compress bitmap to WebP.", null)
                        }
                        return@execute
                    }

                    val webpBytes = output.toByteArray()
                    runOnUiThread {
                        result.success(webpBytes)
                    }
                } catch (e: Exception) {
                    runOnUiThread {
                        result.error("CONVERT_ERROR", e.message ?: "WebP conversion failed.", null)
                    }
                } finally {
                    if (scaled != null && scaled !== decoded && !scaled.isRecycled) {
                        scaled.recycle()
                    }
                    if (decoded != null && !decoded.isRecycled) {
                        decoded.recycle()
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        imageExecutor.shutdown()
        super.onDestroy()
    }
}
