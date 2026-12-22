package app.vediosoul.plugins

import android.content.Context
import android.net.Uri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.documentfile.provider.DocumentFile
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.util.UUID
import java.util.zip.ZipInputStream

class PluginManager(private val context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("vs_plugins", Context.MODE_PRIVATE)
    private val runtime = PluginRuntime(context)

    var plugins by mutableStateOf<List<InstalledPlugin>>(emptyList())
        private set

    val selectedFilterByPlugin = mutableStateMapOf<String, String>()
    val layoutOverrides = mutableStateMapOf<String, PluginFeedLayout>()
    private val historyCache = mutableStateMapOf<String, List<PluginHistoryItem>>()
    private var disabledIds: MutableSet<String> =
        prefs.getStringSet("disabled", emptySet())?.toMutableSet() ?: mutableSetOf()
    private val layoutPrefs: MutableMap<String, String> =
        prefs.getStringSet("layouts", emptySet())
            ?.mapNotNull { raw ->
                val idx = raw.indexOf('=')
                if (idx > 0) raw.substring(0, idx) to raw.substring(idx + 1) else null
            }?.toMap()?.toMutableMap() ?: mutableMapOf()

    init {
        layoutPrefs.forEach { (id, value) ->
            if (value == "list") layoutOverrides[id] = PluginFeedLayout.List
            else if (value == "grid") layoutOverrides[id] = PluginFeedLayout.Grid
        }
        reload()
    }

    val enabledPlugins: List<InstalledPlugin>
        get() = plugins.filter { it.isEnabled }

    val enabledChannelPlugins: List<InstalledPlugin>
        get() = enabledPlugins.filter { it.manifest.capabilities.contains(PluginCapability.Channel) }

    val enabledUrlOpeners: List<InstalledPlugin>
        get() = enabledPlugins.filter { it.manifest.capabilities.contains(PluginCapability.UrlOpener) }

    fun plugin(id: String?): InstalledPlugin? =
        if (id == null) null else plugins.firstOrNull { it.id == id }

    fun enabledPlugin(id: String): InstalledPlugin? =
        plugins.firstOrNull { it.id == id && it.isEnabled }

    fun reload() {
        val dir = PluginPaths.pluginsDir(context)
        val list = ArrayList<InstalledPlugin>()
        dir.listFiles()?.forEach { folder ->
            if (!folder.isDirectory) return@forEach
            try {
                val manifestFile = File(folder, "manifest.json")
                if (!manifestFile.isFile) return@forEach
                val manifest = parseManifest(JSONObject(manifestFile.readText(Charsets.UTF_8)))
                val executable = File(folder, manifest.executable).canonicalFile
                if (!executable.isFile) return@forEach
                if (!isJsEntry(manifest.executable)) return@forEach
                if (!executable.path.startsWith(folder.canonicalPath + File.separator)) return@forEach
                list.add(
                    InstalledPlugin(
                        manifest = manifest,
                        dir = folder,
                        executable = executable,
                        isEnabled = manifest.id !in disabledIds,
                    )
                )
            } catch (_: Exception) {
            }
        }
        plugins = list.sortedBy { it.manifest.name.lowercase() }
    }

    private fun isJsEntry(name: String): Boolean {
        val lower = name.lowercase()
        return lower.endsWith(".js") || lower.endsWith(".cjs") || lower.endsWith(".mjs")
    }

    private fun saveDisabled() {
        prefs.edit().putStringSet("disabled", disabledIds.toSet()).apply()
    }

    private fun saveLayouts() {
        val set = layoutOverrides.entries.map { "${it.key}=${it.value.key}" }.toSet()
        prefs.edit().putStringSet("layouts", set).apply()
    }

    fun setEnabled(id: String, enabled: Boolean) {
        if (enabled) disabledIds.remove(id) else disabledIds.add(id)
        saveDisabled()
        reload()
    }

    fun removePlugin(id: String) {
        val plugin = plugin(id) ?: return
        try {
            plugin.dir.deleteRecursively()
        } catch (_: Exception) {
        }
        disabledIds.remove(id)
        layoutOverrides.remove(id)
        selectedFilterByPlugin.remove(id)
        historyCache.remove(id)
        saveDisabled()
        saveLayouts()
        reload()
    }

    fun setLayoutOverride(pluginId: String, layout: PluginFeedLayout) {
        layoutOverrides[pluginId] = layout
        saveLayouts()
    }

    fun effectiveLayout(plugin: InstalledPlugin): PluginFeedLayout =
        layoutOverrides[plugin.id] ?: plugin.manifest.effectiveLayout

    fun selectedFilterId(plugin: InstalledPlugin): String {
        val current = selectedFilterByPlugin[plugin.id]
        if (current != null && plugin.manifest.effectiveFilters.any { it.id == current }) return current
        return plugin.manifest.effectiveFilters.first().id
    }

    suspend fun importZip(uri: Uri): InstalledPlugin {
        val installed = withContext(Dispatchers.IO) {
            val tempDir = File(context.cacheDir, "plugin_import_${UUID.randomUUID()}").apply { mkdirs() }
            try {
                val input = context.contentResolver.openInputStream(uri)
                    ?: throw PluginException("无法读取该插件压缩包")
                input.use { extractZip(it, tempDir) }
                val root = findPluginRoot(tempDir)
                installFromDirectory(root)
            } finally {
                try { tempDir.deleteRecursively() } catch (_: Exception) {
                }
            }
        }
        reload()
        return plugin(installed.manifest.id) ?: installed
    }

    suspend fun importFolder(treeUri: Uri): InstalledPlugin {
        val installed = withContext(Dispatchers.IO) {
            val rootDoc = DocumentFile.fromTreeUri(context, treeUri)
                ?: throw PluginException("无法读取所选文件夹")
            val tempDir = File(context.cacheDir, "plugin_import_${UUID.randomUUID()}").apply { mkdirs() }
            try {
                copyDocumentTree(rootDoc, tempDir, 0)
                val root = findPluginRoot(tempDir)
                installFromDirectory(root)
            } finally {
                try { tempDir.deleteRecursively() } catch (_: Exception) {
                }
            }
        }
        reload()
        return plugin(installed.manifest.id) ?: installed
    }

    private fun extractZip(input: InputStream, dest: File) {
        val destPath = dest.canonicalPath
        var totalBytes = 0L
        ZipInputStream(input).use { zip ->
            while (true) {
                val entry = zip.nextEntry ?: break
                val rawName = entry.name.replace('\\', '/')
                if (rawName.isBlank()) continue
                if (rawName.startsWith("__MACOSX/") || rawName.contains("/__MACOSX/")) continue
                if (rawName.endsWith("/.DS_Store") || rawName == ".DS_Store") continue
                val target = File(dest, rawName).canonicalFile
                if (!target.path.startsWith(destPath + File.separator)) {
                    throw PluginException("插件压缩包包含非法路径")
                }
                if (entry.isDirectory) {
                    target.mkdirs()
                    continue
                }
                target.parentFile?.mkdirs()
                target.outputStream().use { out ->
                    val buffer = ByteArray(32 * 1024)
                    while (true) {
                        val read = zip.read(buffer)
                        if (read < 0) break
                        totalBytes += read
                        if (totalBytes > 200L * 1024 * 1024) {
                            throw PluginException("插件压缩包过大")
                        }
                        out.write(buffer, 0, read)
                    }
                }
            }
        }
    }

    private fun copyDocumentTree(doc: DocumentFile, dest: File, depth: Int) {
        if (depth > 8) return
        for (child in doc.listFiles()) {
            val name = child.name ?: continue
            if (name == "__MACOSX" || name == ".DS_Store") continue
            val safeName = name.replace('/', '_')
            val target = File(dest, safeName)
            if (child.isDirectory) {
                target.mkdirs()
                copyDocumentTree(child, target, depth + 1)
            } else if (child.isFile) {
                target.outputStream().use { out ->
                    context.contentResolver.openInputStream(child.uri)?.use { input ->
                        input.copyTo(out)
                    }
                }
            }
        }
    }

    private fun findPluginRoot(tempDir: File): File {
        if (File(tempDir, "manifest.json").isFile) return tempDir
        val candidate = tempDir.listFiles()?.firstOrNull { entry ->
            entry.isDirectory && entry.name != "__MACOSX" && File(entry, "manifest.json").isFile
        }
        return candidate ?: throw PluginException("插件缺少有效的 manifest.json")
    }

    private fun installFromDirectory(source: File): InstalledPlugin {
        val manifestFile = File(source, "manifest.json")
        if (!manifestFile.isFile) throw PluginException("插件缺少有效的 manifest.json")
        val manifest = parseManifest(JSONObject(manifestFile.readText(Charsets.UTF_8)))
        val sourceRoot = source.canonicalPath
        val execFile = File(source, manifest.executable).canonicalFile
        if (!execFile.path.startsWith(sourceRoot + File.separator) || !execFile.isFile) {
            throw PluginException("插件缺少入口文件")
        }
        if (!isJsEntry(manifest.executable)) {
            throw PluginException("该插件不是 Android JS 插件，需要移植后再导入")
        }
        val dest = PluginPaths.pluginDir(context, manifest.id)
        if (dest.exists()) dest.deleteRecursively()
        source.copyRecursively(dest, overwrite = true)
        PluginPaths.dataDir(context, manifest.id)
        disabledIds.remove(manifest.id)
        saveDisabled()
        return InstalledPlugin(
            manifest = manifest,
            dir = dest,
            executable = File(dest, manifest.executable),
            isEnabled = true,
        )
    }

    // ---------- Protocol requests ----------

    suspend fun listVideos(
        plugin: InstalledPlugin,
        filterId: String,
        cursor: String? = null,
    ): PluginFeedPage = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("action", "listVideos")
            put("filterID", filterId)
            if (cursor == null) put("cursor", JSONObject.NULL) else put("cursor", cursor)
        }
        val json = runtime.invoke(plugin, payload, 25_000L)
        val page = parseFeedPage(json)
        if (!page.error.isNullOrBlank() && page.videos.isEmpty()) {
            throw PluginException(page.error)
        }
        page
    }

    suspend fun resolvePlayback(plugin: InstalledPlugin, video: PluginVideoItem): PluginResolvedPlayback =
        withContext(Dispatchers.IO) {
            val payload = JSONObject().apply {
                put("action", "resolvePlayback")
                put("video", video.toJson())
            }
            val json = runtime.invoke(plugin, payload, 20_000L)
            val resolved = parseResolvedPlayback(json)
            if (!resolved.error.isNullOrBlank()) throw PluginException(resolved.error)
            resolved
        }

    suspend fun resolveUrl(plugin: InstalledPlugin, url: String): PluginResolvedPlayback =
        withContext(Dispatchers.IO) {
            val payload = JSONObject().apply {
                put("action", "resolveURL")
                put("url", url)
            }
            val json = runtime.invoke(plugin, payload, 25_000L)
            val resolved = parseResolvedPlayback(json)
            if (!resolved.error.isNullOrBlank()) throw PluginException(resolved.error)
            resolved
        }

    suspend fun runAction(
        plugin: InstalledPlugin,
        actionId: String,
        filterId: String? = null,
        video: PluginVideoItem? = null,
        params: Map<String, Any?>? = null,
    ): PluginActionResult = withContext(Dispatchers.IO) {
        val payload = JSONObject().apply {
            put("action", "runAction")
            put("actionID", actionId)
            put("filterID", filterId ?: selectedFilterId(plugin))
            if (video != null) put("video", video.toJson())
            if (!params.isNullOrEmpty()) {
                put("params", JSONObject().apply {
                    params.forEach { (key, value) ->
                        when (value) {
                            null -> put(key, JSONObject.NULL)
                            is Boolean -> put(key, value)
                            is Number -> put(key, value)
                            is JSONObject -> put(key, value)
                            is JSONArray -> put(key, value)
                            else -> put(key, value.toString())
                        }
                    }
                })
            }
        }
        val json = runtime.invoke(plugin, payload, 30_000L)
        val result = parseActionResult(json)
        if (!result.error.isNullOrBlank()) throw PluginException(result.error)
        if (result.ok == false) throw PluginException(result.message ?: "操作未能完成")
        result
    }

    fun resolvePlaybackUri(plugin: InstalledPlugin, playback: PluginResolvedPlayback): Uri? {
        val local = playback.localPath?.trim()
        if (!local.isNullOrEmpty()) {
            return when {
                local.startsWith("content://") || local.startsWith("file://") -> Uri.parse(local)
                local.startsWith("/") -> Uri.fromFile(File(local))
                else -> {
                    val file = File(PluginPaths.dataDir(context, plugin.id), local).canonicalFile
                    Uri.fromFile(file)
                }
            }
        }
        val stream = playback.streamURL?.trim()
        if (!stream.isNullOrEmpty()) {
            return Uri.parse(stream)
        }
        return null
    }

    // ---------- Per-plugin history ----------

    fun pluginHistory(pluginId: String): List<PluginHistoryItem> {
        historyCache[pluginId]?.let { return it }
        val loaded = loadHistory(pluginId)
        historyCache[pluginId] = loaded
        return loaded
    }

    private fun loadHistory(pluginId: String): List<PluginHistoryItem> {
        val file = PluginPaths.historyFile(context, pluginId)
        if (!file.isFile) return emptyList()
        return try {
            val arr = JSONArray(file.readText(Charsets.UTF_8))
            buildList {
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val videoID = obj.optStr("videoID")
                    if (videoID.isBlank()) continue
                    add(
                        PluginHistoryItem(
                            videoID = videoID,
                            canonicalURL = obj.optStr("canonicalURL"),
                            title = obj.optStr("title").ifBlank { "视频" },
                            presenter = obj.strOrNull("presenter"),
                            thumbnailURL = obj.strOrNull("thumbnailURL"),
                            lastPosition = obj.doubleOrNull("lastPosition") ?: 0.0,
                            duration = obj.doubleOrNull("duration") ?: 0.0,
                            lastPlayedAt = obj.optLong("lastPlayedAt", 0L),
                        )
                    )
                }
            }.sortedByDescending { it.lastPlayedAt }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun saveHistory(pluginId: String, items: List<PluginHistoryItem>) {
        historyCache[pluginId] = items
        val dir = PluginPaths.dataDir(context, pluginId)
        val file = File(dir, "playback_history.json")
        val arr = JSONArray()
        for (item in items) {
            arr.put(JSONObject().apply {
                put("videoID", item.videoID)
                put("canonicalURL", item.canonicalURL)
                put("title", item.title)
                item.presenter?.let { put("presenter", it) }
                item.thumbnailURL?.let { put("thumbnailURL", it) }
                put("lastPosition", item.lastPosition)
                put("duration", item.duration)
                put("lastPlayedAt", item.lastPlayedAt)
            })
        }
        try {
            val tmp = File(dir, "playback_history.json.tmp")
            tmp.writeText(arr.toString(), Charsets.UTF_8)
            if (file.exists()) file.delete()
            if (!tmp.renameTo(file)) {
                tmp.copyTo(file, overwrite = true)
                tmp.delete()
            }
        } catch (_: Exception) {
        }
    }

    fun recordPluginPlayback(
        pluginId: String,
        video: PluginVideoItem?,
        fallbackTitle: String,
        canonicalURL: String,
        positionSec: Double,
        durationSec: Double,
    ) {
        val videoID = video?.id?.takeIf { it.isNotBlank() }
            ?: canonicalURL.takeIf { it.isNotBlank() }
            ?: return
        val url = video?.canonicalURL?.takeIf { it.isNotBlank() } ?: canonicalURL
        val existing = pluginHistory(pluginId).firstOrNull { it.videoID == videoID }
        val updated = PluginHistoryItem(
            videoID = videoID,
            canonicalURL = url,
            title = video?.title?.takeIf { it.isNotBlank() } ?: existing?.title ?: fallbackTitle.ifBlank { "视频" },
            presenter = video?.presenter ?: existing?.presenter,
            thumbnailURL = video?.thumbnailURL ?: existing?.thumbnailURL,
            lastPosition = positionSec.coerceAtLeast(0.0),
            duration = if (durationSec > 0) durationSec else (existing?.duration ?: 0.0),
            lastPlayedAt = System.currentTimeMillis(),
        )
        val list = pluginHistory(pluginId).filterNot { it.videoID == videoID }.toMutableList()
        list.add(0, updated)
        saveHistory(pluginId, list.take(200).sortedByDescending { it.lastPlayedAt })
    }

    fun removePluginHistoryItem(pluginId: String, videoID: String) {
        saveHistory(pluginId, pluginHistory(pluginId).filterNot { it.videoID == videoID })
    }

    fun clearPluginHistory(pluginId: String) {
        saveHistory(pluginId, emptyList())
    }
}
