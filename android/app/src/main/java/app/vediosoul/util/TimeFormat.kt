package app.vediosoul.util

object TimeFormat {
    fun ms(milliseconds: Long): String {
        val totalSeconds = (milliseconds.coerceAtLeast(0L)) / 1000
        val hours = totalSeconds / 3600
        val minutes = (totalSeconds % 3600) / 60
        val seconds = totalSeconds % 60
        return if (hours > 0) {
            "%d:%02d:%02d".format(hours, minutes, seconds)
        } else {
            "%02d:%02d".format(minutes, seconds)
        }
    }

    fun size(bytes: Long): String {
        if (bytes <= 0) return ""
        val kb = bytes / 1024.0
        if (kb < 1024) return "%.0f KB".format(kb)
        val mb = kb / 1024.0
        if (mb < 1024) return if (mb >= 100) "%.0f MB".format(mb) else "%.1f MB".format(mb)
        return "%.2f GB".format(mb / 1024.0)
    }

    fun speed(value: Float): String {
        return if (kotlin.math.abs(value - value.toInt()) < 0.001f) {
            "${value.toInt()}x"
        } else {
            val s = "%.2f".format(value).trimEnd('0').trimEnd('.')
            "${s}x"
        }
    }
}
