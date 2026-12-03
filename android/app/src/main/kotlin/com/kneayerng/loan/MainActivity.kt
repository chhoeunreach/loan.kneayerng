package com.kneayerng.loan

import android.content.ContentValues
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)

    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "knea_yerng/gallery_saver",
    ).setMethodCallHandler { call, result ->
      if (call.method != "saveVideoToGallery") {
        result.notImplemented()
        return@setMethodCallHandler
      }

      val path = call.argument<String>("path")?.trim().orEmpty()
      val title = call.argument<String>("title")?.trim().orEmpty()
      if (path.isEmpty() || !File(path).exists()) {
        result.success(false)
        return@setMethodCallHandler
      }

      Thread {
        val ok = saveVideoFileToGallery(File(path), title)
        runOnUiThread { result.success(ok) }
      }.start()
    }

    MethodChannel(
      flutterEngine.dartExecutor.binaryMessenger,
      "knea_yerng/media_tools",
    ).setMethodCallHandler { call, result ->
      if (call.method != "generateVideoThumbnail") {
        result.notImplemented()
        return@setMethodCallHandler
      }

      val videoPath = call.argument<String>("videoPath")?.trim().orEmpty()
      val outputPath = call.argument<String>("outputPath")?.trim().orEmpty()
      val maxDim = (call.argument<Int>("maxDimension") ?: 640).coerceAtLeast(160)
      if (videoPath.isEmpty() || outputPath.isEmpty() || !File(videoPath).exists()) {
        result.success(null)
        return@setMethodCallHandler
      }

      Thread {
        val thumbPath = extractVideoThumbnail(videoPath, outputPath, maxDim)
        runOnUiThread { result.success(thumbPath) }
      }.start()
    }
  }

  private fun extractVideoThumbnail(
    videoPath: String,
    outputPath: String,
    maxDimension: Int,
  ): String? {
    val retriever = MediaMetadataRetriever()
    return try {
      retriever.setDataSource(videoPath)
      val rawBitmap = retriever.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
        ?: retriever.frameAtTime
        ?: return null
      val width = rawBitmap.width
      val height = rawBitmap.height
      val scaledBitmap = if (width > maxDimension || height > maxDimension) {
        val ratio = width.toFloat() / height.toFloat().coerceAtLeast(1f)
        val targetW = if (ratio >= 1f) maxDimension else (maxDimension * ratio).toInt().coerceAtLeast(1)
        val targetH = if (ratio >= 1f) (maxDimension / ratio).toInt().coerceAtLeast(1) else maxDimension
        Bitmap.createScaledBitmap(rawBitmap, targetW, targetH, true)
      } else {
        rawBitmap
      }
      val outFile = File(outputPath)
      outFile.parentFile?.mkdirs()
      FileOutputStream(outFile).use { stream ->
        scaledBitmap.compress(Bitmap.CompressFormat.JPEG, 80, stream)
      }
      if (scaledBitmap != rawBitmap) rawBitmap.recycle()
      scaledBitmap.recycle()
      if (outFile.exists() && outFile.length() > 0) outFile.absolutePath else null
    } catch (_: Exception) {
      null
    } finally {
      try {
        retriever.release()
      } catch (_: Exception) {}
    }
  }

  private fun saveVideoFileToGallery(source: File, rawTitle: String): Boolean {
    return try {
      val ext = source.extension.lowercase().ifEmpty { "mp4" }
      val mimeType = when (ext) {
        "mov" -> "video/quicktime"
        "webm" -> "video/webm"
        "m4v" -> "video/x-m4v"
        else -> "video/mp4"
      }
      val safeBase = rawTitle
        .replace(Regex("[^A-Za-z0-9_\\- ]"), "")
        .trim()
        .ifEmpty { source.nameWithoutExtension }
      val displayName = "${safeBase}_${System.currentTimeMillis()}.$ext"

      if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        val values = ContentValues().apply {
          put(MediaStore.Video.Media.DISPLAY_NAME, displayName)
          put(MediaStore.Video.Media.MIME_TYPE, mimeType)
          put(
            MediaStore.Video.Media.RELATIVE_PATH,
            "${Environment.DIRECTORY_MOVIES}/KNEAYERNG",
          )
          put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(
          MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY),
          values,
        ) ?: return false

        contentResolver.openOutputStream(uri)?.use { out ->
          source.inputStream().use { input -> input.copyTo(out) }
        } ?: return false

        values.clear()
        values.put(MediaStore.Video.Media.IS_PENDING, 0)
        contentResolver.update(uri, values, null, null)
        true
      } else {
        @Suppress("DEPRECATION")
        val moviesDir = File(
          Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES),
          "KNEAYERNG",
        )
        if (!moviesDir.exists()) moviesDir.mkdirs()
        val dest = File(moviesDir, displayName)
        source.copyTo(dest, overwrite = true)
        MediaScannerConnection.scanFile(
          applicationContext,
          arrayOf(dest.absolutePath),
          arrayOf(mimeType),
          null,
        )
        true
      }
    } catch (_: Exception) {
      false
    }
  }
}
