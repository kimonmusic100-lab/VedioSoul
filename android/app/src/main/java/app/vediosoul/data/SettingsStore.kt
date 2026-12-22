package app.vediosoul.data

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.vediosoul.ui.theme.ThemeMode

class SettingsStore(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("vs_settings", Context.MODE_PRIVATE)

    private var _themeMode by mutableStateOf(ThemeMode.from(prefs.getString("theme_mode", "system")))
    var themeMode: ThemeMode
        get() = _themeMode
        set(value) {
            _themeMode = value
            prefs.edit().putString("theme_mode", value.key).apply()
        }

    private var _autoResume by mutableStateOf(prefs.getBoolean("auto_resume", true))
    var autoResume: Boolean
        get() = _autoResume
        set(value) {
            _autoResume = value
            prefs.edit().putBoolean("auto_resume", value).apply()
        }

    private var _autoPlayNext by mutableStateOf(prefs.getBoolean("auto_next", true))
    var autoPlayNext: Boolean
        get() = _autoPlayNext
        set(value) {
            _autoPlayNext = value
            prefs.edit().putBoolean("auto_next", value).apply()
        }

    private var _doubleTapSeconds by mutableStateOf(prefs.getInt("double_tap_sec", 10))
    var doubleTapSeconds: Int
        get() = _doubleTapSeconds
        set(value) {
            _doubleTapSeconds = value
            prefs.edit().putInt("double_tap_sec", value).apply()
        }

    private var _subtitleSize by mutableStateOf(prefs.getInt("subtitle_size", 1))
    var subtitleSize: Int
        get() = _subtitleSize
        set(value) {
            _subtitleSize = value
            prefs.edit().putInt("subtitle_size", value).apply()
        }

    private var _gesturesEnabled by mutableStateOf(prefs.getBoolean("gestures", true))
    var gesturesEnabled: Boolean
        get() = _gesturesEnabled
        set(value) {
            _gesturesEnabled = value
            prefs.edit().putBoolean("gestures", value).apply()
        }

    private var _keepScreenOn by mutableStateOf(prefs.getBoolean("keep_screen_on", true))
    var keepScreenOn: Boolean
        get() = _keepScreenOn
        set(value) {
            _keepScreenOn = value
            prefs.edit().putBoolean("keep_screen_on", value).apply()
        }

    private var _folders by mutableStateOf(prefs.getStringSet("folders", emptySet())?.toList() ?: emptyList())
    val folders: List<String> get() = _folders

    fun addFolder(uri: Uri) {
        val existing = _folders.toMutableList()
        if (existing.none { it == uri.toString() }) {
            existing.add(uri.toString())
            _folders = existing
            prefs.edit().putStringSet("folders", existing.toSet()).apply()
        }
    }

    fun removeFolder(uri: Uri) {
        val existing = _folders.filter { it != uri.toString() }
        _folders = existing
        prefs.edit().putStringSet("folders", existing.toSet()).apply()
    }
}
