package app.vediosoul

import android.app.Application
import app.vediosoul.data.HistoryStore
import app.vediosoul.data.MediaLibrary
import app.vediosoul.data.SettingsStore
import app.vediosoul.plugins.PluginManager

class VedioSoulApp : Application() {
    lateinit var settings: SettingsStore
        private set
    lateinit var history: HistoryStore
        private set
    lateinit var library: MediaLibrary
        private set
    lateinit var plugins: PluginManager
        private set

    override fun onCreate() {
        super.onCreate()
        settings = SettingsStore(this)
        history = HistoryStore(this)
        library = MediaLibrary(this, settings)
        plugins = PluginManager(this)
    }
}
