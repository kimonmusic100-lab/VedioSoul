package app.vediosoul.ui.components

import android.content.Context
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.LruCache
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
import java.io.File
import java.net.HttpURLConnection
import java.net.URL

object RemoteImageLoader {
    private val cache = object : LruCache<String, ImageBitmap>(36 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ImageBitmap): Int {
            return try {
                value.asAndroidBitmap().allocationByteCount
            } catch (_: Exception) {
                value.width * value.height * 4
            }
        }
    }

    fun peek(url: String?): ImageBitmap? = if (url == null) null else cache.get(url)

    suspend fun load(context: Context, url: String?): ImageBitmap? = withContext(Dispatchers.IO) {
        if (url.isNullOrBlank()) return@withContext null
        cache.get(url)?.let { return@withContext it }
        val bitmap = try {
            when {
                url.startsWith("http://") || url.startsWith("https://") -> loadHttp(url)
                url.startsWith("content://") -> {
                    val bytes = context.contentResolver.openInputStream(Uri.parse(url))?.use { it.readBytes() }
                    bytes?.let { decodeSampled(it) }
                }
                url.startsWith("file://") -> decodeFile(File(Uri.parse(url).path ?: return@withContext null))
                else -> decodeFile(File(url))
            }
        } catch (_: Throwable) {
            null
        }
        if (bitmap != null) cache.put(url, bitmap)
        bitmap
    }

    private fun loadHttp(url: String): ImageBitmap? {
        val conn = URL(url).openConnection() as HttpURLConnection
        try {
            conn.connectTimeout = 12_000
            conn.readTimeout = 15_000
            conn.instanceFollowRedirects = true
            conn.setRequestProperty("User-Agent", "Mozilla/5.0 (Linux; Android 15) VedioSoul/0.2.0")
            conn.setRequestProperty("Accept", "image/avif,image/webp,image/png,image/jpeg,image/*;q=0.8")
            if (conn.responseCode !in 200..299) return null
            val bytes = conn.inputStream.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(32 * 1024)
                var total = 0
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    total += read
                    if (total > 15 * 1024 * 1024) break
                    out.write(buffer, 0, read)
                }
                out.toByteArray()
            }
            return decodeSampled(bytes)
        } finally {
            conn.disconnect()
        }
    }

    private fun decodeFile(file: File): ImageBitmap? {
        if (!file.isFile) return null
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, options)
        if (options.outWidth <= 0 || options.outHeight <= 0) return null
        options.inJustDecodeBounds = false
        options.inSampleSize = sampleSize(options.outWidth, options.outHeight)
        val bitmap = BitmapFactory.decodeFile(file.absolutePath, options) ?: return null
        return bitmap.asImageBitmap()
    }

    private fun decodeSampled(bytes: ByteArray): ImageBitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val opts = BitmapFactory.Options().apply {
            inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight)
        }
        val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, opts) ?: return null
        return bitmap.asImageBitmap()
    }

    private fun sampleSize(width: Int, height: Int): Int {
        var sample = 1
        while (width / sample > 960 || height / sample > 960) {
            sample *= 2
        }
        return sample
    }
}

@Composable
fun RemoteImage(
    url: String?,
    modifier: Modifier = Modifier,
    contentScale: ContentScale = ContentScale.Crop,
    fallback: (@Composable () -> Unit)? = null,
) {
    val context = LocalContext.current
    val key = url ?: ""
    val bitmap by produceState<ImageBitmap?>(initialValue = RemoteImageLoader.peek(url), key) {
        if (value == null && url != null) {
            value = RemoteImageLoader.load(context, url)
        }
    }
    val p = LocalPalette.current
    Box(modifier) {
        val bmp = bitmap
        if (bmp != null) {
            androidx.compose.foundation.Image(
                bitmap = bmp,
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
                contentScale = contentScale,
            )
        } else if (fallback != null) {
            fallback()
        } else {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(Brush.linearGradient(listOf(p.surfaceHigh, p.surfaceLow))),
                contentAlignment = Alignment.Center,
            ) {
                VedioSoulLogoMark(26.dp)
            }
        }
    }
}
