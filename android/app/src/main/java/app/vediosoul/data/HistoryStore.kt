package app.vediosoul.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject

data class HistoryItem(
    val uri: String,
    val title: String,
    val durationMs: Long,
    val positionMs: Long,
    val lastPlayedAt: Long,
    val bucket: String = "",
) {
    val progress: Float
        get() = if (durationMs > 0) (positionMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f) else 0f

    val isFinished: Boolean
        get() {
            if (durationMs <= 0L || positionMs <= 0L) return false
            val tolerance = minOf(5_000L, maxOf(1_000L, durationMs / 10))
            return positionMs >= durationMs - tolerance || progress >= 0.96f
        }
}

class HistoryStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("vs_history", Context.MODE_PRIVATE)

    var items by mutableStateOf<List<HistoryItem>>(emptyList())
        private set

    init {
        items = load()
    }

    fun resumePosition(uri: String): Long {
        val item = items.firstOrNull { it.uri == uri } ?: return 0L
        if (item.isFinished) return 0L
        return if (item.positionMs > 3_000L) item.positionMs else 0L
    }

    fun itemFor(uri: String): HistoryItem? = items.firstOrNull { it.uri == uri }

    fun upsert(uri: String, title: String, durationMs: Long, positionMs: Long, bucket: String = "") {
        if (uri.isEmpty()) return
        val now = System.currentTimeMillis()
        val existing = items.firstOrNull { it.uri == uri }
        val updated = HistoryItem(
            uri = uri,
            title = title.ifBlank { existing?.title ?: "" },
            durationMs = if (durationMs > 0) durationMs else (existing?.durationMs ?: 0L),
            positionMs = positionMs.coerceAtLeast(0L),
            lastPlayedAt = now,
            bucket = bucket.ifBlank { existing?.bucket ?: "" },
        )
        val list = items.filterNot { it.uri == uri }.toMutableList()
        list.add(0, updated)
        val trimmed = list.take(200).sortedByDescending { it.lastPlayedAt }
        items = trimmed
        save(trimmed)
    }

    fun remove(uri: String) {
        val list = items.filterNot { it.uri == uri }
        items = list
        save(list)
    }

    fun clear() {
        items = emptyList()
        save(emptyList())
    }

    private fun load(): List<HistoryItem> {
        val raw = prefs.getString("items", null) ?: return emptyList()
        return try {
            val array = JSONArray(raw)
            buildList {
                for (i in 0 until array.length()) {
                    val obj = array.getJSONObject(i)
                    add(
                        HistoryItem(
                            uri = obj.optString("uri"),
                            title = obj.optString("title"),
                            durationMs = obj.optLong("durationMs"),
                            positionMs = obj.optLong("positionMs"),
                            lastPlayedAt = obj.optLong("lastPlayedAt"),
                            bucket = obj.optString("bucket"),
                        )
                    )
                }
            }.sortedByDescending { it.lastPlayedAt }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun save(list: List<HistoryItem>) {
        val array = JSONArray()
        for (item in list) {
            array.put(
                JSONObject().apply {
                    put("uri", item.uri)
                    put("title", item.title)
                    put("durationMs", item.durationMs)
                    put("positionMs", item.positionMs)
                    put("lastPlayedAt", item.lastPlayedAt)
                    put("bucket", item.bucket)
                }
            )
        }
        prefs.edit().putString("items", array.toString()).apply()
    }
}
