package app.vediosoul.data

import android.net.Uri

data class VideoItem(
    val uri: Uri,
    val title: String,
    val bucket: String = "",
    val folderPath: String = "",
    val durationMs: Long = 0L,
    val sizeBytes: Long = 0L,
    val dateAddedSec: Long = 0L,
    val width: Int = 0,
    val height: Int = 0,
) {
    val key: String get() = uri.toString()
}
