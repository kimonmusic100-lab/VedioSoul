package app.vediosoul.data

import android.content.ContentUris
import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Build
import android.provider.MediaStore
import android.provider.OpenableColumns
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.documentfile.provider.DocumentFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

class MediaLibrary(private val context: Context, private val settings: SettingsStore) {

    var videos by mutableStateOf<List<VideoItem>>(emptyList())
        private set

    var isLoading by mutableStateOf(false)
        private set

    private var mediaStoreVideos: List<VideoItem> = emptyList()
    private var folderVideos: List<VideoItem> = emptyList()

    suspend fun refresh() {
        isLoading = true
        try {
            val loadedMedia = withContext(Dispatchers.IO) { queryMediaStore() }
            val loadedFolders = withContext(Dispatchers.IO) { scanAllFolders() }
            mediaStoreVideos = loadedMedia
            folderVideos = loadedFolders
            val known = loadedMedia.map { it.title.lowercase() + "|" + it.sizeBytes }.toHashSet()
            val extraFolders = loadedFolders.filter { (it.title.lowercase() + "|" + it.sizeBytes) !in known }
            videos = (loadedMedia + extraFolders).sortedWith(
                compareByDescending<VideoItem> { it.dateAddedSec }.thenBy { it.title.lowercase() }
            )
        } catch (_: Exception) {
            // Keep any previously loaded items when a refresh fails.
        } finally {
            isLoading = false
        }
    }

    suspend fun playlistFor(video: VideoItem): List<VideoItem> = withContext(Dispatchers.IO) {
        if (video.folderPath.isNotEmpty()) {
            val fromMedia = mediaStoreVideos
                .filter { it.folderPath == video.folderPath }
                .ifEmpty { queryMediaStore().filter { it.folderPath == video.folderPath } }
            if (fromMedia.isNotEmpty()) return@withContext sortByName(fromMedia)
        }
        val fromFolders = folderVideos.filter { it.bucket == video.bucket && video.bucket.isNotEmpty() }
        if (fromFolders.isNotEmpty()) return@withContext sortByName(fromFolders)
        listOf(video)
    }

    suspend fun describeUri(uri: Uri): VideoItem = withContext(Dispatchers.IO) {
        queryUri(uri)
    }

    suspend fun importUris(uris: List<Uri>): List<VideoItem> = withContext(Dispatchers.IO) {
        uris.map { queryUri(it) }
    }

    private fun queryMediaStore(): List<VideoItem> {
        val result = ArrayList<VideoItem>()
        val collection = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        } else {
            MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        }
        val projection = arrayOf(
            MediaStore.Video.Media._ID,
            MediaStore.Video.Media.DISPLAY_NAME,
            MediaStore.Video.Media.DURATION,
            MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.DATE_ADDED,
            MediaStore.Video.Media.WIDTH,
            MediaStore.Video.Media.HEIGHT,
            MediaStore.Video.Media.DATA,
        )
        val sort = "${MediaStore.Video.Media.DATE_ADDED} DESC"
        try {
            context.contentResolver.query(collection, projection, null, null, sort)?.use { cursor ->
                val idIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media._ID)
                val nameIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DISPLAY_NAME)
                val durationIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DURATION)
                val sizeIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.SIZE)
                val dateIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.DATE_ADDED)
                val widthIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.WIDTH)
                val heightIdx = cursor.getColumnIndexOrThrow(MediaStore.Video.Media.HEIGHT)
                val dataIdx = cursor.getColumnIndex(MediaStore.Video.Media.DATA)
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idIdx)
                    val name = cursor.getString(nameIdx) ?: "视频"
                    val data = if (dataIdx >= 0) cursor.getString(dataIdx) else null
                    val folderPath = data?.substringBeforeLast('/', "") ?: ""
                    val bucket = folderPath.substringAfterLast('/').ifBlank { "本地视频" }
                    val duration = cursor.getLong(durationIdx)
                    val size = cursor.getLong(sizeIdx)
                    if (size <= 0 && duration <= 0) continue
                    result.add(
                        VideoItem(
                            uri = ContentUris.withAppendedId(collection, id),
                            title = name.substringBeforeLast('.').ifBlank { name },
                            bucket = bucket,
                            folderPath = folderPath,
                            durationMs = duration,
                            sizeBytes = size,
                            dateAddedSec = cursor.getLong(dateIdx),
                            width = if (widthIdx >= 0) cursor.getInt(widthIdx) else 0,
                            height = if (heightIdx >= 0) cursor.getInt(heightIdx) else 0,
                        )
                    )
                }
            }
        } catch (_: Exception) {
        }
        return result
    }

    private fun scanAllFolders(): List<VideoItem> {
        val result = ArrayList<VideoItem>()
        for (folder in settings.folders) {
            val uri = Uri.parse(folder)
            try {
                val root = DocumentFile.fromTreeUri(context, uri) ?: continue
                scanTree(root, root.name ?: "文件夹", result, 0)
            } catch (_: Exception) {
            }
        }
        return result
    }

    private fun scanTree(dir: DocumentFile, bucket: String, out: MutableList<VideoItem>, depth: Int) {
        if (depth > 6 || out.size > 800) return
        val children = try { dir.listFiles() } catch (_: Exception) { emptyArray() }
        for (doc in children) {
            if (doc.isDirectory) {
                scanTree(doc, bucket, out, depth + 1)
            } else if (doc.isFile) {
                val name = doc.name ?: continue
                val mime = doc.type ?: ""
                if (!isVideoFile(mime, name)) continue
                out.add(
                    VideoItem(
                        uri = doc.uri,
                        title = name.substringBeforeLast('.').ifBlank { name },
                        bucket = bucket,
                        durationMs = 0L,
                        sizeBytes = doc.length(),
                        dateAddedSec = doc.lastModified() / 1000,
                    )
                )
            }
        }
    }

    private fun queryUri(uri: Uri): VideoItem {
        var displayName = ""
        var size = 0L
        try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val nameIdx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIdx = c.getColumnIndex(OpenableColumns.SIZE)
                    if (nameIdx >= 0) displayName = c.getString(nameIdx) ?: ""
                    if (sizeIdx >= 0 && !c.isNull(sizeIdx)) size = c.getLong(sizeIdx)
                }
            }
        } catch (_: Exception) {
        }
        if (displayName.isBlank()) {
            displayName = uri.lastPathSegment?.substringAfterLast('/') ?: "视频"
        }
        val duration = readDuration(uri)
        val title = displayName.substringBeforeLast('.').ifBlank { displayName }
        return VideoItem(
            uri = uri,
            title = title,
            bucket = "已选择",
            durationMs = duration,
            sizeBytes = size,
            dateAddedSec = System.currentTimeMillis() / 1000,
        )
    }

    private fun readDuration(uri: Uri): Long {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(context, uri)
            retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
        } catch (_: Exception) {
            0L
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    private fun isVideoFile(mime: String, name: String): Boolean {
        if (mime.startsWith("video/")) return true
        val ext = name.substringAfterLast('.', "").lowercase()
        return ext in VIDEO_EXTENSIONS
    }

    private fun sortByName(list: List<VideoItem>): List<VideoItem> =
        list.sortedWith(compareBy({ it.title.lowercase() }, { it.dateAddedSec }))

    companion object {
        private val VIDEO_EXTENSIONS = setOf(
            "mp4", "mkv", "mov", "avi", "webm", "m4v", "ts", "m2ts", "flv", "wmv", "3gp", "mpg", "mpeg", "rmvb"
        )
    }
}
