package app.vediosoul.plugins

import org.json.JSONArray
import org.json.JSONObject

data class PluginBrand(
    val displayName: String,
    val wordmark: String,
    val primaryColor: Long,
    val secondaryColor: Long,
)

enum class PluginCapability(val key: String) {
    Channel("channel"),
    UrlOpener("urlOpener"),
}

enum class PluginFeedLayout(val key: String, val label: String) {
    Grid("grid", "网格"),
    List("list", "列表"),
}

data class PluginFilter(
    val id: String,
    val title: String,
    val mode: String? = null,
    val parent: String? = null,
)

data class PluginActionConfirmation(
    val title: String,
    val message: String? = null,
    val confirmTitle: String? = null,
    val checkboxTitle: String? = null,
    val checkboxDefault: Boolean? = null,
    val checkboxDisabled: Boolean? = null,
    val checkboxParamKey: String? = null,
)

data class PluginAction(
    val id: String,
    val title: String,
    val icon: String? = null,
    val destructive: Boolean = false,
    val confirmation: PluginActionConfirmation? = null,
)

data class PluginSettingField(
    val id: String,
    val title: String,
    val kind: String,
    val boolValue: Boolean? = null,
    val stringValue: String? = null,
    val actionID: String? = null,
    val secondaryActionID: String? = null,
    val buttonTitle: String? = null,
    val secondaryButtonTitle: String? = null,
)

data class PluginManifest(
    val id: String,
    val name: String,
    val version: String,
    val description: String?,
    val capabilities: List<PluginCapability>,
    val executable: String,
    val brand: PluginBrand?,
    val filters: List<PluginFilter>?,
    val urlPlaceholder: String?,
    val channelActions: List<PluginAction>?,
    val statusAction: PluginAction?,
    val itemActions: List<PluginAction>?,
    val folderAction: PluginAction?,
    val refreshAction: PluginAction?,
    val clearAction: PluginAction?,
    val embeddedPlayer: Boolean,
    val layout: PluginFeedLayout,
    val listSectionTitle: String?,
) {
    val effectiveBrand: PluginBrand
        get() = brand ?: PluginBrand(
            displayName = name,
            wordmark = name.take(14),
            primaryColor = 0xD9D0C3,
            secondaryColor = 0x1F363C,
        )

    val effectiveFilters: List<PluginFilter>
        get() = filters?.takeIf { it.isNotEmpty() } ?: listOf(PluginFilter("default", "全部"))

    val primaryFilters: List<PluginFilter>
        get() = effectiveFilters.filter { it.parent == null }

    val hasHierarchicalFilters: Boolean
        get() = effectiveFilters.any { it.parent != null }

    fun childFilters(parentId: String): List<PluginFilter> =
        effectiveFilters.filter { it.parent == parentId }

    fun activePrimaryFilter(filterId: String): PluginFilter? =
        primaryFilters.firstOrNull { it.id == filterId || childFilters(it.id).any { c -> c.id == filterId } }

    val effectiveLayout: PluginFeedLayout
        get() = layout

    val effectiveListSectionTitle: String
        get() = listSectionTitle?.trim()?.takeIf { it.isNotEmpty() } ?: "更多视频"
}

data class InstalledPlugin(
    val manifest: PluginManifest,
    val dir: java.io.File,
    val executable: java.io.File,
    val isEnabled: Boolean,
) {
    val id: String get() = manifest.id
}

data class PluginVideoItem(
    val id: String,
    val title: String,
    val presenter: String? = null,
    val duration: Double? = null,
    val thumbnailURL: String? = null,
    val heroImageURL: String? = null,
    val canonicalURL: String = "",
    val publishedAt: String? = null,
    val summary: String? = null,
    val context: String? = null,
    val topics: List<String>? = null,
    val badge: String? = null,
    val itemActions: List<PluginAction>? = null,
) {
    val resolvedPresenter: String get() = presenter?.trim()?.takeIf { it.isNotEmpty() } ?: "视频"
    val resolvedHeroImageURL: String? get() = heroImageURL?.takeIf { it.isNotBlank() } ?: thumbnailURL
}

data class PluginFeedPage(
    val videos: List<PluginVideoItem>,
    val nextCursor: String?,
    val hasNextPage: Boolean,
    val totalCount: Int?,
    val statusText: String?,
    val statusActive: Boolean?,
    val statusAction: PluginAction?,
    val channelActions: List<PluginAction>?,
    val folderAction: PluginAction?,
    val refreshAction: PluginAction?,
    val clearAction: PluginAction?,
    val settings: List<PluginSettingField>?,
    val settingsActions: List<PluginAction>?,
    val pollInterval: Double?,
    val error: String?,
)

data class PluginHistoryItem(
    val videoID: String,
    val canonicalURL: String,
    val title: String,
    val presenter: String? = null,
    val thumbnailURL: String? = null,
    var lastPosition: Double = 0.0,
    var duration: Double = 0.0,
    var lastPlayedAt: Long = 0L,
) {
    val progress: Float
        get() = if (duration > 0) (lastPosition / duration).toFloat().coerceIn(0f, 1f) else 0f

    val isFinished: Boolean
        get() {
            if (duration <= 0 || lastPosition <= 0) return false
            val tolerance = minOf(5.0, maxOf(1.0, duration / 10.0))
            return lastPosition >= duration - tolerance || progress >= 0.96f
        }
}

data class PluginResolvedPlayback(
    val streamURL: String?,
    val localPath: String?,
    val title: String?,
    val referrer: String?,
    val userAgent: String?,
    val proxy: String?,
    val error: String?,
)

data class PluginActionResult(
    val ok: Boolean?,
    val message: String?,
    val refreshFeed: Boolean?,
    val revealPath: String?,
    val playVideo: PluginVideoItem?,
    val clearLocalHistory: Boolean?,
    val error: String?,
)

class PluginException(message: String) : Exception(message)

// ---------- JSON helpers ----------

internal fun JSONObject.strOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    val value = optString(key, "")
    return value.takeIf { it.isNotEmpty() }
}

internal fun JSONObject.optStr(key: String, fallback: String = ""): String =
    strOrNull(key) ?: fallback

internal fun JSONObject.boolOrNull(key: String): Boolean? =
    if (!has(key) || isNull(key)) null else optBoolean(key)

internal fun JSONObject.intOrNull(key: String): Int? =
    if (!has(key) || isNull(key)) null else optInt(key)

internal fun JSONObject.doubleOrNull(key: String): Double? =
    if (!has(key) || isNull(key)) null else optDouble(key)

internal fun JSONObject.objOrNull(key: String): JSONObject? =
    if (!has(key) || isNull(key)) null else optJSONObject(key)

internal fun JSONObject.arrayOrNull(key: String): JSONArray? =
    if (!has(key) || isNull(key)) null else optJSONArray(key)

internal fun parseHexColor(raw: Any?): Long? {
    return when (raw) {
        is Number -> raw.toLong() and 0xFFFFFFL
        is String -> {
            var s = raw.trim()
            if (s.startsWith("#")) s = s.substring(1)
            else if (s.startsWith("0x", true)) s = s.substring(2)
            s.toLongOrNull(16)?.and(0xFFFFFFL)
        }
        else -> null
    }
}

internal fun parseBrand(obj: JSONObject?, fallbackName: String): PluginBrand? {
    if (obj == null) return null
    val displayName = obj.optStr("displayName", fallbackName).ifBlank { fallbackName }
    val wordmark = obj.optStr("wordmark", displayName).ifBlank { displayName }.take(18)
    return PluginBrand(
        displayName = displayName,
        wordmark = wordmark,
        primaryColor = parseHexColor(obj.opt("primaryHex")) ?: 0xD9D0C3,
        secondaryColor = parseHexColor(obj.opt("secondaryHex")) ?: 0x1F363C,
    )
}

internal fun parseConfirmation(obj: JSONObject?): PluginActionConfirmation? {
    if (obj == null) return null
    val title = obj.optStr("title")
    if (title.isBlank()) return null
    return PluginActionConfirmation(
        title = title,
        message = obj.strOrNull("message"),
        confirmTitle = obj.strOrNull("confirmTitle"),
        checkboxTitle = obj.strOrNull("checkboxTitle"),
        checkboxDefault = obj.boolOrNull("checkboxDefault"),
        checkboxDisabled = obj.boolOrNull("checkboxDisabled"),
        checkboxParamKey = obj.strOrNull("checkboxParamKey"),
    )
}

internal fun parseAction(obj: JSONObject?): PluginAction? {
    if (obj == null) return null
    val id = obj.optStr("id")
    val title = obj.optStr("title")
    if (id.isBlank() || title.isBlank()) return null
    return PluginAction(
        id = id,
        title = title,
        icon = obj.strOrNull("icon"),
        destructive = obj.boolOrNull("destructive") == true,
        confirmation = parseConfirmation(obj.objOrNull("confirmation")),
    )
}

internal fun parseActions(arr: JSONArray?): List<PluginAction>? {
    if (arr == null) return null
    val list = ArrayList<PluginAction>()
    for (i in 0 until arr.length()) {
        parseAction(arr.optJSONObject(i))?.let { list.add(it) }
    }
    return list
}

internal fun parseFilter(obj: JSONObject?): PluginFilter? {
    if (obj == null) return null
    val id = obj.optStr("id")
    val title = obj.optStr("title")
    if (id.isBlank() || title.isBlank()) return null
    return PluginFilter(
        id = id,
        title = title,
        mode = obj.strOrNull("mode"),
        parent = obj.strOrNull("parent"),
    )
}

internal fun parseSettingField(obj: JSONObject?): PluginSettingField? {
    if (obj == null) return null
    val id = obj.optStr("id")
    val title = obj.optStr("title")
    val kind = obj.optStr("kind", "info")
    if (id.isBlank() || title.isBlank()) return null
    return PluginSettingField(
        id = id,
        title = title,
        kind = kind,
        boolValue = obj.boolOrNull("boolValue"),
        stringValue = obj.strOrNull("stringValue"),
        actionID = obj.strOrNull("actionID"),
        secondaryActionID = obj.strOrNull("secondaryActionID"),
        buttonTitle = obj.strOrNull("buttonTitle"),
        secondaryButtonTitle = obj.strOrNull("secondaryButtonTitle"),
    )
}

fun parseManifest(json: JSONObject): PluginManifest {
    val id = json.optStr("id").trim()
    val name = json.optStr("name").ifBlank { id }
    val version = json.optStr("version", "1.0.0")
    val executable = json.optStr("executable").trim()
    if (id.isBlank() || executable.isBlank()) {
        throw PluginException("插件缺少有效的 manifest.json")
    }
    val caps = ArrayList<PluginCapability>()
    json.arrayOrNull("capabilities")?.let { arr ->
        for (i in 0 until arr.length()) {
            when (arr.optString(i)) {
                "channel" -> caps.add(PluginCapability.Channel)
                "urlOpener" -> caps.add(PluginCapability.UrlOpener)
            }
        }
    }
    if (caps.isEmpty()) throw PluginException("插件未声明有效能力")
    val filters = json.arrayOrNull("filters")?.let { arr ->
        buildList {
            for (i in 0 until arr.length()) {
                parseFilter(arr.optJSONObject(i))?.let { add(it) }
            }
        }
    }?.takeIf { it.isNotEmpty() }
    val layout = when (json.optStr("layout", "grid")) {
        "list" -> PluginFeedLayout.List
        else -> PluginFeedLayout.Grid
    }
    return PluginManifest(
        id = id,
        name = name,
        version = version,
        description = json.strOrNull("description"),
        capabilities = caps,
        executable = executable,
        brand = parseBrand(json.objOrNull("brand"), name),
        filters = filters,
        urlPlaceholder = json.strOrNull("urlPlaceholder"),
        channelActions = parseActions(json.arrayOrNull("channelActions")),
        statusAction = parseAction(json.objOrNull("statusAction")),
        itemActions = parseActions(json.arrayOrNull("itemActions")),
        folderAction = parseAction(json.objOrNull("folderAction")),
        refreshAction = parseAction(json.objOrNull("refreshAction")),
        clearAction = parseAction(json.objOrNull("clearAction")),
        embeddedPlayer = json.boolOrNull("embeddedPlayer") == true,
        layout = layout,
        listSectionTitle = json.strOrNull("listSectionTitle"),
    )
}

fun parseVideoItem(obj: JSONObject?, fallbackId: String = ""): PluginVideoItem? {
    if (obj == null) return null
    val id = obj.optStr("id").ifBlank { fallbackId }
    val title = obj.optStr("title").ifBlank { "视频" }
    if (id.isBlank()) return null
    val topics = obj.arrayOrNull("topics")?.let { arr ->
        buildList {
            for (i in 0 until arr.length()) {
                val s = arr.optString(i)
                if (s.isNotBlank()) add(s)
            }
        }
    }
    return PluginVideoItem(
        id = id,
        title = title,
        presenter = obj.strOrNull("presenter"),
        duration = obj.doubleOrNull("duration"),
        thumbnailURL = obj.strOrNull("thumbnailURL"),
        heroImageURL = obj.strOrNull("heroImageURL"),
        canonicalURL = obj.optStr("canonicalURL"),
        publishedAt = obj.strOrNull("publishedAt"),
        summary = obj.strOrNull("summary"),
        context = obj.strOrNull("context"),
        topics = topics,
        badge = obj.strOrNull("badge"),
        itemActions = parseActions(obj.arrayOrNull("itemActions")),
    )
}

fun parseFeedPage(json: JSONObject): PluginFeedPage {
    val videos = ArrayList<PluginVideoItem>()
    json.arrayOrNull("videos")?.let { arr ->
        for (i in 0 until arr.length()) {
            parseVideoItem(arr.optJSONObject(i), fallbackId = "v$i")?.let { videos.add(it) }
        }
    }
    return PluginFeedPage(
        videos = videos,
        nextCursor = json.strOrNull("nextCursor"),
        hasNextPage = json.boolOrNull("hasNextPage") == true,
        totalCount = json.intOrNull("totalCount"),
        statusText = json.strOrNull("statusText"),
        statusActive = json.boolOrNull("statusActive"),
        statusAction = parseAction(json.objOrNull("statusAction")),
        channelActions = parseActions(json.arrayOrNull("channelActions")),
        folderAction = parseAction(json.objOrNull("folderAction")),
        refreshAction = parseAction(json.objOrNull("refreshAction")),
        clearAction = parseAction(json.objOrNull("clearAction")),
        settings = json.arrayOrNull("settings")?.let { arr ->
            buildList {
                for (i in 0 until arr.length()) {
                    parseSettingField(arr.optJSONObject(i))?.let { add(it) }
                }
            }
        },
        settingsActions = parseActions(json.arrayOrNull("settingsActions")),
        pollInterval = json.doubleOrNull("pollInterval"),
        error = json.strOrNull("error"),
    )
}

fun parseResolvedPlayback(json: JSONObject): PluginResolvedPlayback = PluginResolvedPlayback(
    streamURL = json.strOrNull("streamURL"),
    localPath = json.strOrNull("localPath"),
    title = json.strOrNull("title"),
    referrer = json.strOrNull("referrer"),
    userAgent = json.strOrNull("userAgent"),
    proxy = json.strOrNull("proxy"),
    error = json.strOrNull("error"),
)

fun parseActionResult(json: JSONObject): PluginActionResult = PluginActionResult(
    ok = json.boolOrNull("ok"),
    message = json.strOrNull("message"),
    refreshFeed = json.boolOrNull("refreshFeed"),
    revealPath = json.strOrNull("revealPath"),
    playVideo = parseVideoItem(json.objOrNull("playVideo")),
    clearLocalHistory = json.boolOrNull("clearLocalHistory"),
    error = json.strOrNull("error"),
)

// ---------- serialization ----------

fun PluginAction.toJson(): JSONObject = JSONObject().apply {
    put("id", id)
    put("title", title)
    icon?.let { put("icon", it) }
    if (destructive) put("destructive", true)
    confirmation?.let { c ->
        put("confirmation", JSONObject().apply {
            put("title", c.title)
            c.message?.let { put("message", it) }
            c.confirmTitle?.let { put("confirmTitle", it) }
            c.checkboxTitle?.let { put("checkboxTitle", it) }
            c.checkboxDefault?.let { put("checkboxDefault", it) }
            c.checkboxDisabled?.let { put("checkboxDisabled", it) }
            c.checkboxParamKey?.let { put("checkboxParamKey", it) }
        })
    }
}

fun PluginVideoItem.toJson(): JSONObject = JSONObject().apply {
    put("id", id)
    put("title", title)
    presenter?.let { put("presenter", it) }
    duration?.let { put("duration", it) }
    thumbnailURL?.let { put("thumbnailURL", it) }
    heroImageURL?.let { put("heroImageURL", it) }
    if (canonicalURL.isNotEmpty()) put("canonicalURL", canonicalURL)
    publishedAt?.let { put("publishedAt", it) }
    summary?.let { put("summary", it) }
    context?.let { put("context", it) }
    topics?.let { list ->
        put("topics", JSONArray().apply { list.forEach { put(it) } })
    }
    badge?.let { put("badge", it) }
    itemActions?.let { actions ->
        put("itemActions", JSONArray().apply { actions.forEach { put(it.toJson()) } })
    }
}
