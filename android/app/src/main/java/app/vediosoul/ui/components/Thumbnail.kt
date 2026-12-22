package app.vediosoul.ui.components

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.util.LruCache
import android.util.Size
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.vediosoul.ui.theme.LocalPalette
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

object ThumbnailLoader {
    private val cache = object : LruCache<String, ImageBitmap>(28 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ImageBitmap): Int {
            return try {
                value.asAndroidBitmap().allocationByteCount
            } catch (_: Exception) {
                value.width * value.height * 4
            }
        }
    }

    fun peek(key: String): ImageBitmap? = cache.get(key)

    suspend fun load(context: Context, uri: Uri): ImageBitmap? = withContext(Dispatchers.IO) {
        val key = uri.toString()
        cache.get(key)?.let { return@withContext it }
        val bitmap = try {
            loadBitmap(context, uri)
        } catch (_: Throwable) {
            null
        }
        if (bitmap != null) cache.put(key, bitmap)
        bitmap
    }

    private fun loadBitmap(context: Context, uri: Uri): ImageBitmap? {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val bmp = context.contentResolver.loadThumbnail(uri, Size(640, 360), null)
                if (bmp != null) return bmp.asImageBitmap()
            } catch (_: Exception) {
            }
        }
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            val frame = retriever.getFrameAtTime(1_000_000L, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                ?: retriever.getFrameAtTime(0L)
                ?: return null
            val scaled = scaleDown(frame, 640)
            return scaled.asImageBitmap()
        } catch (_: Throwable) {
            return null
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    private fun scaleDown(bitmap: Bitmap, maxWidth: Int): Bitmap {
        if (bitmap.width <= maxWidth) return bitmap
        val ratio = maxWidth.toFloat() / bitmap.width.toFloat()
        val height = (bitmap.height * ratio).toInt().coerceAtLeast(1)
        val scaled = Bitmap.createScaledBitmap(bitmap, maxWidth, height, true)
        if (scaled !== bitmap) bitmap.recycle()
        return scaled
    }
}

@Composable
fun VideoThumbnail(
    uri: Uri,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    logoSize: Dp = 26.dp,
) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val key = uri.toString()
    val bitmap by produceState<ImageBitmap?>(initialValue = ThumbnailLoader.peek(key), key) {
        if (value == null) {
            value = ThumbnailLoader.load(context, uri)
        }
    }
    Box(modifier) {
        val bmp = bitmap
        if (bmp != null) {
            Image(
                bitmap = bmp,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = contentScale,
            )
        } else {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.linearGradient(listOf(p.surfaceHigh, p.surfaceLow))),
                contentAlignment = Alignment.Center,
            ) {
                VedioSoulLogoMark(logoSize)
            }
        }
    }
}
