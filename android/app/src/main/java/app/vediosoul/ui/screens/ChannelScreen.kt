package app.vediosoul.ui.screens

import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import app.vediosoul.VedioSoulApp
import app.vediosoul.plugins.InstalledPlugin
import app.vediosoul.plugins.PluginAction
import app.vediosoul.plugins.PluginActionResult
import app.vediosoul.plugins.PluginCapability
import app.vediosoul.plugins.PluginException
import app.vediosoul.plugins.PluginFeedLayout
import app.vediosoul.plugins.PluginFilter
import app.vediosoul.plugins.PluginHistoryItem
import app.vediosoul.plugins.PluginResolvedPlayback
import app.vediosoul.plugins.PluginSettingField
import app.vediosoul.plugins.PluginVideoItem
import app.vediosoul.ui.components.EnergyFieldBackdrop
import app.vediosoul.ui.components.GlassIconButton
import app.vediosoul.ui.components.GlassPillButton
import app.vediosoul.ui.components.Hairline
import app.vediosoul.ui.components.MonoTabularText
import app.vediosoul.ui.components.RemoteImage
import app.vediosoul.ui.components.SectionLabel
import app.vediosoul.ui.components.SettingsRow
import app.vediosoul.ui.components.VsIcon
import app.vediosoul.ui.components.VsRes
import app.vediosoul.ui.components.VsSwitch
import app.vediosoul.ui.components.tapClick
import app.vediosoul.ui.theme.GlassStyle
import app.vediosoul.ui.theme.LocalPalette
import app.vediosoul.ui.theme.vsGlass
import app.vediosoul.util.TimeFormat
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private enum class ChannelPanel { None, Settings, History }

private data class ChannelFeedState(
    val videos: List<PluginVideoItem> = emptyList(),
    val loading: Boolean = false,
    val loadingMore: Boolean = false,
    val loaded: Boolean = false,
    val error: String? = null,
    val nextCursor: String? = null,
    val hasNextPage: Boolean = false,
    val totalCount: Int? = null,
    val statusText: String? = null,
    val statusActive: Boolean? = null,
    val statusAction: PluginAction? = null,
    val channelActions: List<PluginAction>? = null,
    val folderAction: PluginAction? = null,
    val refreshAction: PluginAction? = null,
    val clearAction: PluginAction? = null,
    val settings: List<PluginSettingField> = emptyList(),
    val settingsActions: List<PluginAction> = emptyList(),
    val pollInterval: Double? = null,
)

private data class PendingConfirmation(
    val action: PluginAction,
    val video: PluginVideoItem?,
)

internal fun brandColor(rgb: Long): Color =
    Color((0xFF000000L or (rgb and 0xFFFFFFL)).toInt())

@Composable
fun ChannelScreen(
    pluginId: String,
    onBack: () -> Unit,
    onPlayPluginPlayback: (InstalledPlugin, PluginVideoItem, PluginResolvedPlayback, Uri, Long) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val pluginManager = app.plugins
    val p = LocalPalette.current
    val scope = rememberCoroutineScope()

    val plugin = pluginManager.enabledPlugin(pluginId)
    if (plugin == null) {
        LaunchedEffect(pluginId) { onBack() }
        return
    }
    val manifest = plugin.manifest
    val brand = manifest.effectiveBrand
    val brandPrimary = brandColor(brand.primaryColor)

    var selectedFilterId by remember(pluginId) {
        mutableStateOf(pluginManager.selectedFilterId(plugin))
    }
    var layout by remember(pluginId) {
        mutableStateOf(pluginManager.effectiveLayout(plugin))
    }
    var feed by remember(pluginId) { mutableStateOf(ChannelFeedState()) }
    var loadGeneration by remember(pluginId) { mutableIntStateOf(0) }
    var searchVisible by remember(pluginId) { mutableStateOf(false) }
    var searchQuery by remember(pluginId) { mutableStateOf("") }
    var panel by remember(pluginId) { mutableStateOf(ChannelPanel.None) }
    var runningActionKey by remember(pluginId) { mutableStateOf<String?>(null) }
    var pendingConfirmation by remember(pluginId) { mutableStateOf<PendingConfirmation?>(null) }
    var actionMenuVideo by remember(pluginId) { mutableStateOf<PluginVideoItem?>(null) }
    var resolvingVideoId by remember(pluginId) { mutableStateOf<String?>(null) }
    var message by remember(pluginId) { mutableStateOf<String?>(null) }
    var clearHistoryConfirm by remember(pluginId) { mutableStateOf(false) }
    var pendingPathActionId by remember(pluginId) { mutableStateOf<String?>(null) }

    fun showMessage(text: String?) {
        if (!text.isNullOrBlank()) message = text
    }

    LaunchedEffect(message) {
        val current = message ?: return@LaunchedEffect
        delay(2600)
        if (message == current) message = null
    }

    suspend fun loadCurrent(quiet: Boolean, append: Boolean = false) {
        val filter = selectedFilterId
        val gen = loadGeneration + 1
        loadGeneration = gen
        if (!quiet) {
            feed = feed.copy(
                loading = !append,
                loadingMore = append,
                error = null,
                videos = if (append) feed.videos else feed.videos,
            )
        }
        try {
            val page = pluginManager.listVideos(plugin, filter, if (append) feed.nextCursor else null)
            if (gen != loadGeneration) return
            val merged = if (append) {
                val seen = feed.videos.map { it.id }.toMutableSet()
                feed.videos + page.videos.filter { seen.add(it.id) }
            } else page.videos
            feed = feed.copy(
                videos = merged,
                loading = false,
                loadingMore = false,
                loaded = true,
                error = null,
                nextCursor = page.nextCursor,
                hasNextPage = page.hasNextPage,
                totalCount = page.totalCount,
                statusText = page.statusText,
                statusActive = page.statusActive,
                statusAction = page.statusAction,
                channelActions = page.channelActions,
                folderAction = page.folderAction,
                refreshAction = page.refreshAction,
                clearAction = page.clearAction,
                settings = page.settings ?: emptyList(),
                settingsActions = page.settingsActions ?: emptyList(),
                pollInterval = page.pollInterval,
            )
        } catch (e: Exception) {
            if (gen != loadGeneration) return
            if (!quiet) {
                feed = feed.copy(
                    loading = false,
                    loadingMore = false,
                    loaded = true,
                    error = e.message ?: "加载失败",
                )
            }
        }
    }

    LaunchedEffect(pluginId, selectedFilterId) {
        feed = ChannelFeedState(loading = true)
        loadCurrent(quiet = false)
    }

    val pollSeconds = feed.pollInterval
    LaunchedEffect(pluginId, selectedFilterId, pollSeconds) {
        val seconds = pollSeconds ?: return@LaunchedEffect
        if (seconds <= 0.0) return@LaunchedEffect
        while (true) {
            delay((seconds.coerceAtLeast(1.0) * 1000).toLong())
            if (runningActionKey == null) loadCurrent(quiet = true)
        }
    }

    fun resolveAndPlay(video: PluginVideoItem) {
        if (resolvingVideoId != null) return
        resolvingVideoId = video.id
        scope.launch {
            try {
                val resolved = pluginManager.resolvePlayback(plugin, video)
                val uri = pluginManager.resolvePlaybackUri(plugin, resolved)
                    ?: throw PluginException("插件未返回可播放地址")
                val history = pluginManager.pluginHistory(plugin.id).firstOrNull { it.videoID == video.id }
                val resumeMs = if (history != null && !history.isFinished && history.lastPosition > 3.0) {
                    (history.lastPosition * 1000.0).toLong()
                } else 0L
                panel = ChannelPanel.None
                onPlayPluginPlayback(plugin, video, resolved, uri, resumeMs)
            } catch (e: Exception) {
                showMessage(e.message ?: "解析播放地址失败")
            } finally {
                resolvingVideoId = null
            }
        }
    }

    fun executeAction(
        action: PluginAction,
        video: PluginVideoItem?,
        params: Map<String, Any?>?,
    ) {
        if (runningActionKey != null) return
        runningActionKey = "${plugin.id}::${action.id}::${video?.id ?: "channel"}"
        scope.launch {
            try {
                val result: PluginActionResult = pluginManager.runAction(
                    plugin = plugin,
                    actionId = action.id,
                    filterId = selectedFilterId,
                    video = video,
                    params = params,
                )
                showMessage(result.message)
                if (result.clearLocalHistory == true) {
                    pluginManager.clearPluginHistory(plugin.id)
                }
                if (result.refreshFeed == true) {
                    loadCurrent(quiet = false)
                } else if (action.id == feed.statusAction?.id || action.id == manifest.statusAction?.id ||
                    action.id == feed.refreshAction?.id || action.id == manifest.refreshAction?.id
                ) {
                    loadCurrent(quiet = true)
                } else if (result.refreshFeed == null) {
                    loadCurrent(quiet = true)
                }
                val playVideo = result.playVideo
                if (playVideo != null) {
                    resolveAndPlay(playVideo)
                }
                result.revealPath?.takeIf { it.isNotBlank() }?.let { path ->
                    showMessage("文件：$path")
                }
            } catch (e: Exception) {
                showMessage(e.message ?: "操作失败")
            } finally {
                runningActionKey = null
            }
        }
    }

    fun runActionById(actionId: String, params: Map<String, Any?>? = null, video: PluginVideoItem? = null) {
        val action = PluginAction(id = actionId, title = actionId)
        executeAction(action, video, params)
    }

    fun runAction(action: PluginAction, video: PluginVideoItem? = null, params: Map<String, Any?>? = null) {
        if (action.confirmation != null) {
            pendingConfirmation = PendingConfirmation(action, video)
        } else {
            executeAction(action, video, params)
        }
    }

    fun selectFilter(filter: PluginFilter) {
        var target = filter
        if (filter.parent == null) {
            val children = manifest.childFilters(filter.id)
            if (children.isNotEmpty()) target = children.first()
        }
        if (target.id != selectedFilterId) {
            selectedFilterId = target.id
            pluginManager.selectedFilterByPlugin[plugin.id] = target.id
        }
    }

    val directoryPicker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        val actionId = pendingPathActionId
        pendingPathActionId = null
        if (uri != null && actionId != null) {
            runActionById(
                actionId,
                params = mapOf("path" to uri.toString(), "value" to uri.toString()),
            )
        }
    }

    BackHandler {
        when {
            panel != ChannelPanel.None -> panel = ChannelPanel.None
            searchVisible -> {
                searchVisible = false
                searchQuery = ""
            }
            else -> onBack()
        }
    }

    val filteredVideos = remember(feed.videos, searchQuery) {
        val q = searchQuery.trim().lowercase()
        if (q.isEmpty()) feed.videos
        else feed.videos.filter { video ->
            video.title.lowercase().contains(q) ||
                (video.presenter?.lowercase()?.contains(q) == true) ||
                (video.context?.lowercase()?.contains(q) == true) ||
                (video.topics?.any { it.lowercase().contains(q) } == true)
        }
    }

    val statusAction = feed.statusAction ?: manifest.statusAction
    val refreshAction = feed.refreshAction ?: manifest.refreshAction
    val effectiveLayout = layout

    BoxWithConstraints(Modifier.fillMaxSize().background(p.canvas)) {
        val panelWidth = minOf(420.dp, maxWidth - 24.dp)
        EnergyFieldBackdrop(Modifier.fillMaxSize(), energized = panel != ChannelPanel.None)

        Column(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing)) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    Modifier
                        .vsGlass(CircleShape, GlassStyle.Floating, elevation = 8.dp)
                        .tapClick { onBack() }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    VsIcon(VsRes.ChevronLeft, "返回", size = 16.dp)
                    Text("首页", color = p.primaryText, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                }
                Spacer(Modifier.width(12.dp))

                val statusRunning = runningActionKey?.startsWith("${plugin.id}::${statusAction?.id}::") == true
                Row(
                    Modifier
                        .vsGlass(CircleShape, GlassStyle.Floating, elevation = 8.dp)
                        .then(
                            if (statusAction != null) Modifier.tapClick { runAction(statusAction) }
                            else Modifier
                        )
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    if (statusAction != null) {
                        Box(
                            Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(
                                    when (feed.statusActive) {
                                        true -> p.energyMint
                                        false -> p.destructiveTint
                                        null -> p.mutedIcon
                                    }
                                )
                        )
                    }
                    Text(
                        text = feed.statusText?.takeIf { it.isNotBlank() } ?: brand.displayName,
                        color = p.primaryText,
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (statusRunning) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(12.dp),
                            color = p.accent,
                            strokeWidth = 1.5.dp,
                        )
                    }
                }

                Spacer(Modifier.weight(1f))

                Row(
                    Modifier
                        .vsGlass(CircleShape, GlassStyle.Floating, elevation = 8.dp)
                        .padding(4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    GlassIconButton(
                        icon = if (effectiveLayout == PluginFeedLayout.Grid) VsRes.List else VsRes.Grid,
                        contentDescription = "切换布局",
                        onClick = {
                            val next = if (effectiveLayout == PluginFeedLayout.Grid) PluginFeedLayout.List
                            else PluginFeedLayout.Grid
                            layout = next
                            pluginManager.setLayoutOverride(plugin.id, next)
                        },
                        filled = false,
                        size = 36.dp,
                        iconSize = 18.dp,
                    )
                    GlassIconButton(
                        icon = VsRes.Search,
                        contentDescription = "搜索",
                        onClick = {
                            searchVisible = !searchVisible
                            if (!searchVisible) searchQuery = ""
                        },
                        active = searchVisible,
                        filled = false,
                        size = 36.dp,
                        iconSize = 18.dp,
                    )
                    GlassIconButton(
                        icon = VsRes.Refresh,
                        contentDescription = "刷新",
                        onClick = {
                            if (runningActionKey == null) {
                                if (refreshAction != null) runAction(refreshAction) else scope.launch { loadCurrent(false) }
                            }
                        },
                        filled = false,
                        size = 36.dp,
                        iconSize = 18.dp,
                    )
                    GlassIconButton(
                        icon = VsRes.History,
                        contentDescription = "播放历史",
                        onClick = {
                            panel = if (panel == ChannelPanel.History) ChannelPanel.None else ChannelPanel.History
                        },
                        active = panel == ChannelPanel.History,
                        filled = false,
                        size = 36.dp,
                        iconSize = 18.dp,
                    )
                    GlassIconButton(
                        icon = VsRes.Settings,
                        contentDescription = "插件设置",
                        onClick = {
                            panel = if (panel == ChannelPanel.Settings) ChannelPanel.None else ChannelPanel.Settings
                        },
                        active = panel == ChannelPanel.Settings,
                        filled = false,
                        size = 36.dp,
                        iconSize = 18.dp,
                    )
                }
            }

            Column(Modifier.fillMaxWidth().padding(horizontal = 24.dp)) {
                if (searchVisible) {
                    Spacer(Modifier.height(4.dp))
                    SearchField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        placeholder = "搜索当前频道",
                    )
                    Spacer(Modifier.height(8.dp))
                }
                FilterRow(
                    manifest = manifest,
                    selectedFilterId = selectedFilterId,
                    brandColor = brandPrimary,
                    onSelect = { selectFilter(it) },
                )
                Spacer(Modifier.height(6.dp))
            }

            Box(Modifier.weight(1f).fillMaxWidth()) {
                when {
                    feed.loading && feed.videos.isEmpty() -> {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(24.dp),
                                color = p.accent,
                                strokeWidth = 2.dp,
                            )
                        }
                    }
                    feed.error != null && feed.videos.isEmpty() -> {
                        Column(
                            Modifier.fillMaxSize().padding(32.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center,
                        ) {
                            Text(
                                text = feed.error.orEmpty(),
                                color = p.secondaryText,
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center,
                                maxLines = 4,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Spacer(Modifier.height(14.dp))
                            GlassPillButton(
                                text = "重试",
                                onClick = { scope.launch { loadCurrent(false) } },
                                icon = VsRes.Refresh,
                            )
                        }
                    }
                    filteredVideos.isEmpty() -> {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = if (searchQuery.isNotBlank()) "没有匹配的内容" else "暂无内容",
                                color = p.secondaryText,
                                fontSize = 13.sp,
                            )
                        }
                    }
                    effectiveLayout == PluginFeedLayout.Grid -> {
                        LazyVerticalGrid(
                            columns = GridCells.Adaptive(minSize = 210.dp),
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 24.dp),
                            horizontalArrangement = Arrangement.spacedBy(16.dp),
                            verticalArrangement = Arrangement.spacedBy(18.dp),
                        ) {
                            items(filteredVideos, key = { it.id }) { video ->
                                PluginVideoGridCard(
                                    video = video,
                                    plugin = plugin,
                                    history = pluginManager.pluginHistory(plugin.id).firstOrNull { it.videoID == video.id },
                                    isResolving = resolvingVideoId == video.id,
                                    onClick = { resolveAndPlay(video) },
                                    onMore = { actionMenuVideo = video },
                                )
                            }
                            if (feed.hasNextPage) {
                                item(span = { GridItemSpan(maxLineSpan) }) {
                                    Box(Modifier.fillMaxWidth().padding(top = 6.dp), contentAlignment = Alignment.Center) {
                                        GlassPillButton(
                                            text = if (feed.loadingMore) "加载中…" else "加载更多",
                                            onClick = {
                                                if (!feed.loadingMore) scope.launch { loadCurrent(false, append = true) }
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }
                    else -> {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(start = 24.dp, end = 24.dp, top = 8.dp, bottom = 24.dp),
                            verticalArrangement = Arrangement.spacedBy(10.dp),
                        ) {
                            items(filteredVideos, key = { it.id }) { video ->
                                PluginVideoListRow(
                                    video = video,
                                    plugin = plugin,
                                    history = pluginManager.pluginHistory(plugin.id).firstOrNull { it.videoID == video.id },
                                    isResolving = resolvingVideoId == video.id,
                                    onClick = { resolveAndPlay(video) },
                                    onMore = { actionMenuVideo = video },
                                )
                            }
                            if (feed.hasNextPage) {
                                item {
                                    Box(Modifier.fillMaxWidth().padding(top = 6.dp), contentAlignment = Alignment.Center) {
                                        GlassPillButton(
                                            text = if (feed.loadingMore) "加载中…" else "加载更多",
                                            onClick = {
                                                if (!feed.loadingMore) scope.launch { loadCurrent(false, append = true) }
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        if (panel != ChannelPanel.None) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(p.scrim)
                    .tapClick { panel = ChannelPanel.None }
            )
        }

        AnimatedVisibility(
            visible = panel != ChannelPanel.None,
            enter = slideInHorizontally(tween(260)) { it + 24 } + fadeIn(tween(180)),
            exit = slideOutHorizontally(tween(220)) { it + 24 } + fadeOut(tween(160)),
            modifier = Modifier.align(Alignment.TopEnd),
        ) {
            when (panel) {
                ChannelPanel.Settings -> PluginSettingsPanel(
                    plugin = plugin,
                    feed = feed,
                    width = panelWidth,
                    runningActionKey = runningActionKey,
                    onClose = { panel = ChannelPanel.None },
                    onAction = { action -> runAction(action) },
                    onActionById = { id, params -> runActionById(id, params) },
                    onPickDirectory = { actionId ->
                        pendingPathActionId = actionId
                        directoryPicker.launch(null)
                    },
                )
                ChannelPanel.History -> PluginHistoryPanel(
                    plugin = plugin,
                    width = panelWidth,
                    onClose = { panel = ChannelPanel.None },
                    onPlay = { item ->
                        panel = ChannelPanel.None
                        resolveAndPlay(
                            PluginVideoItem(
                                id = item.videoID,
                                title = item.title,
                                presenter = item.presenter,
                                thumbnailURL = item.thumbnailURL,
                                canonicalURL = item.canonicalURL,
                            )
                        )
                    },
                    onDelete = { item -> pluginManager.removePluginHistoryItem(plugin.id, item.videoID) },
                    onClear = { clearHistoryConfirm = true },
                )
                ChannelPanel.None -> Unit
            }
        }

        val osd = message
        if (osd != null) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .windowInsetsPadding(WindowInsets.safeDrawing)
                    .padding(top = 70.dp),
                contentAlignment = Alignment.TopCenter,
            ) {
                Text(
                    text = osd,
                    color = p.primaryText,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .vsGlass(CircleShape, GlassStyle.Floating, elevation = 10.dp)
                        .padding(horizontal = 16.dp, vertical = 8.dp),
                )
            }
        }
    }

    val confirmVideo = actionMenuVideo
    if (confirmVideo != null) {
        val actions = confirmVideo.itemActions?.takeIf { it.isNotEmpty() } ?: manifest.itemActions.orEmpty()
        PluginActionsDialog(
            title = confirmVideo.title,
            actions = actions,
            onDismiss = { actionMenuVideo = null },
            onAction = { action ->
                actionMenuVideo = null
                runAction(action, video = confirmVideo)
            },
        )
    }

    val pending = pendingConfirmation
    if (pending != null) {
        PluginConfirmationDialog(
            confirmation = pending.action.confirmation!!,
            destructive = pending.action.destructive,
            onDismiss = { pendingConfirmation = null },
            onConfirm = { params ->
                pendingConfirmation = null
                executeAction(pending.action, pending.video, params)
            },
        )
    }

    if (clearHistoryConfirm) {
        AlertDialog(
            onDismissRequest = { clearHistoryConfirm = false },
            containerColor = p.glassSolid,
            titleContentColor = p.primaryText,
            textContentColor = p.secondaryText,
            title = { Text("清空播放历史？", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text("该频道的观看记录与播放进度都会被移除。", fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = {
                    pluginManager.clearPluginHistory(plugin.id)
                    clearHistoryConfirm = false
                }) {
                    Text("清空", color = p.destructiveTint, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { clearHistoryConfirm = false }) {
                    Text("取消", color = p.secondaryText)
                }
            },
        )
    }
}

@Composable
private fun FilterRow(
    manifest: app.vediosoul.plugins.PluginManifest,
    selectedFilterId: String,
    brandColor: Color,
    onSelect: (PluginFilter) -> Unit,
) {
    val p = LocalPalette.current
    val primary = manifest.primaryFilters
    val activePrimary = manifest.activePrimaryFilter(selectedFilterId) ?: primary.firstOrNull()
    val children = if (manifest.hasHierarchicalFilters && activePrimary != null) {
        manifest.childFilters(activePrimary.id)
    } else emptyList()

    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier.horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            for (filter in primary) {
                val active = activePrimary?.id == filter.id
                ChannelFilterChip(
                    title = filter.title,
                    active = active,
                    brandColor = brandColor,
                    onClick = { onSelect(filter) },
                )
            }
        }
        if (children.isNotEmpty()) {
            Row(
                Modifier.horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                for (child in children) {
                    val active = child.id == selectedFilterId
                    ChannelFilterChip(
                        title = child.title,
                        active = active,
                        brandColor = brandColor,
                        onClick = { onSelect(child) },
                    )
                }
            }
        }
    }
}

@Composable
private fun ChannelFilterChip(
    title: String,
    active: Boolean,
    brandColor: Color,
    onClick: () -> Unit,
) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.95f else 1f, tween(80), label = "chip")
    Box(
        Modifier
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clip(CircleShape)
            .background(
                if (active) p.energyContainer else p.pillBg,
                CircleShape,
            )
            .border(
                1.dp,
                if (active) brandColor.copy(alpha = 0.55f) else p.surfaceBorder,
                CircleShape,
            )
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = title,
            color = if (active) p.accent else p.secondaryText,
            fontSize = 12.5.sp,
            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
        )
    }
}

@Composable
private fun PluginImageFallback(plugin: InstalledPlugin, modifier: Modifier = Modifier) {
    val brand = plugin.manifest.effectiveBrand
    val p = LocalPalette.current
    Box(
        modifier.background(
            Brush.linearGradient(
                listOf(
                    brandColor(brand.secondaryColor).copy(alpha = 0.85f),
                    p.surfaceLow,
                )
            )
        ),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = brand.wordmark,
            color = brandColor(brand.primaryColor).copy(alpha = 0.88f),
            fontSize = 20.sp,
            fontWeight = FontWeight.Black,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 12.dp),
        )
    }
}

@Composable
private fun PluginVideoGridCard(
    video: PluginVideoItem,
    plugin: InstalledPlugin,
    history: PluginHistoryItem?,
    isResolving: Boolean,
    onClick: () -> Unit,
    onMore: () -> Unit,
) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) 0.97f else 1f, tween(90), label = "pluginCard")
    Column(
        Modifier
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
    ) {
        Box(
            Modifier
                .fillMaxWidth()
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(16.dp))
                .background(p.surfaceLow)
        ) {
            RemoteImage(
                url = video.thumbnailURL,
                modifier = Modifier.fillMaxSize(),
                fallback = { PluginImageFallback(plugin, Modifier.fillMaxSize()) },
            )
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .height(56.dp)
                    .background(
                        Brush.verticalGradient(
                            listOf(Color.Transparent, Color.Black.copy(alpha = 0.66f))
                        )
                    )
            )
            video.badge?.takeIf { it.isNotBlank() }?.let { badge ->
                Text(
                    text = badge,
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .align(Alignment.TopStart)
                        .padding(8.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(Color.Black.copy(alpha = 0.58f))
                        .padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
            if (video.itemActions?.isNotEmpty() == true) {
                Box(
                    Modifier
                        .align(Alignment.TopEnd)
                        .padding(6.dp)
                        .size(30.dp)
                        .clip(CircleShape)
                        .background(Color.Black.copy(alpha = 0.5f))
                        .tapClick(onMore),
                    contentAlignment = Alignment.Center,
                ) {
                    VsIcon(VsRes.MoreVert, "更多操作", size = 16.dp, tint = Color.White)
                }
            }
            if (video.duration != null && video.duration > 0) {
                Text(
                    text = TimeFormat.ms((video.duration * 1000).toLong()),
                    color = Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(8.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(Color.Black.copy(alpha = 0.55f))
                        .padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
            val progress = history?.progress ?: 0f
            if (progress > 0.005f) {
                Box(
                    Modifier
                        .align(Alignment.BottomStart)
                        .fillMaxWidth()
                        .height(3.dp)
                        .background(Color.White.copy(alpha = 0.18f))
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(progress.coerceIn(0f, 1f))
                            .height(3.dp)
                            .background(Brush.horizontalGradient(listOf(p.energyBlue, p.energySky, p.energyCyan)))
                    )
                }
            }
            if (isResolving) {
                Box(
                    Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(26.dp),
                        color = Color.White,
                        strokeWidth = 2.5.dp,
                    )
                }
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            text = video.title,
            color = p.primaryText,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 2,
            lineHeight = 18.sp,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(2.dp))
        Text(
            text = buildString {
                append(video.resolvedPresenter)
                video.context?.takeIf { it.isNotBlank() }?.let { append(" · $it") }
            },
            color = p.secondaryText,
            fontSize = 11.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun PluginVideoListRow(
    video: PluginVideoItem,
    plugin: InstalledPlugin,
    history: PluginHistoryItem?,
    isResolving: Boolean,
    onClick: () -> Unit,
    onMore: () -> Unit,
) {
    val p = LocalPalette.current
    Row(
        Modifier
            .fillMaxWidth()
            .vsGlass(RoundedCornerShape(16.dp), GlassStyle.Floating, elevation = 4.dp)
            .tapClick(onClick)
            .padding(10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier
                .width(168.dp)
                .aspectRatio(16f / 9f)
                .clip(RoundedCornerShape(11.dp))
                .background(p.surfaceLow)
        ) {
            RemoteImage(
                url = video.thumbnailURL,
                modifier = Modifier.fillMaxSize(),
                fallback = { PluginImageFallback(plugin, Modifier.fillMaxSize()) },
            )
            if (video.duration != null && video.duration > 0) {
                Text(
                    text = TimeFormat.ms((video.duration * 1000).toLong()),
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(6.dp)
                        .clip(RoundedCornerShape(5.dp))
                        .background(Color.Black.copy(alpha = 0.55f))
                        .padding(horizontal = 5.dp, vertical = 1.5.dp),
                )
            }
            val progress = history?.progress ?: 0f
            if (progress > 0.005f) {
                Box(
                    Modifier
                        .align(Alignment.BottomStart)
                        .fillMaxWidth()
                        .height(2.5.dp)
                        .background(Color.White.copy(alpha = 0.18f))
                ) {
                    Box(
                        Modifier
                            .fillMaxWidth(progress.coerceIn(0f, 1f))
                            .height(2.5.dp)
                            .background(Brush.horizontalGradient(listOf(p.energyBlue, p.energySky, p.energyCyan)))
                    )
                }
            }
            if (isResolving) {
                Box(
                    Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)),
                    contentAlignment = Alignment.Center,
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(22.dp),
                        color = Color.White,
                        strokeWidth = 2.2.dp,
                    )
                }
            }
        }
        Column(Modifier.weight(1f)) {
            Text(
                text = video.title,
                color = p.primaryText,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 2,
                lineHeight = 18.sp,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(3.dp))
            Text(
                text = buildString {
                    append(video.resolvedPresenter)
                    video.context?.takeIf { it.isNotBlank() }?.let { append(" · $it") }
                },
                color = p.secondaryText,
                fontSize = 11.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            video.summary?.takeIf { it.isNotBlank() }?.let { summary ->
                Spacer(Modifier.height(3.dp))
                Text(
                    text = summary,
                    color = p.secondaryText,
                    fontSize = 11.5.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (video.itemActions?.isNotEmpty() == true) {
            GlassIconButton(
                icon = VsRes.MoreVert,
                contentDescription = "更多操作",
                onClick = onMore,
                filled = false,
                size = 34.dp,
                iconSize = 17.dp,
            )
        }
    }
}

@Composable
private fun PluginActionsDialog(
    title: String,
    actions: List<PluginAction>,
    onDismiss: () -> Unit,
    onAction: (PluginAction) -> Unit,
) {
    val p = LocalPalette.current
    Dialog(onDismissRequest = onDismiss) {
        Column(
            Modifier
                .width(340.dp)
                .vsGlass(RoundedCornerShape(20.dp), GlassStyle.Panel, elevation = 22.dp)
                .padding(16.dp)
        ) {
            Text(
                text = title,
                color = p.primaryText,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(10.dp))
            Hairline()
            Spacer(Modifier.height(6.dp))
            for (action in actions) {
                Row(
                    Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .tapClick { onAction(action) }
                        .padding(horizontal = 10.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = action.title,
                        color = if (action.destructive) p.destructiveTint else p.primaryText,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }
        }
    }
}

@Composable
private fun PluginConfirmationDialog(
    confirmation: app.vediosoul.plugins.PluginActionConfirmation,
    destructive: Boolean,
    onDismiss: () -> Unit,
    onConfirm: (Map<String, Any?>?) -> Unit,
) {
    val p = LocalPalette.current
    var checked by remember(confirmation) { mutableStateOf(confirmation.checkboxDefault == true) }
    Dialog(onDismissRequest = onDismiss) {
        Column(
            Modifier
                .width(380.dp)
                .vsGlass(RoundedCornerShape(20.dp), GlassStyle.Panel, elevation = 22.dp)
                .padding(20.dp)
        ) {
            Text(
                text = confirmation.title,
                color = p.primaryText,
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
            )
            confirmation.message?.takeIf { it.isNotBlank() }?.let { msg ->
                Spacer(Modifier.height(8.dp))
                Text(msg, color = p.secondaryText, fontSize = 13.sp, lineHeight = 19.sp)
            }
            confirmation.checkboxTitle?.takeIf { it.isNotBlank() }?.let { checkboxTitle ->
                Spacer(Modifier.height(14.dp))
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = checkboxTitle,
                        color = p.primaryText,
                        fontSize = 13.sp,
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(10.dp))
                    if (confirmation.checkboxDisabled == true) {
                        VsSwitch(checked = checked, onCheckedChange = {})
                    } else {
                        VsSwitch(checked = checked, onCheckedChange = { checked = it })
                    }
                }
            }
            Spacer(Modifier.height(18.dp))
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = "取消",
                    color = p.secondaryText,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .tapClick(onDismiss)
                        .padding(horizontal = 14.dp, vertical = 9.dp),
                )
                Spacer(Modifier.width(6.dp))
                val confirmText = confirmation.confirmTitle?.takeIf { it.isNotBlank() } ?: "确定"
                Text(
                    text = confirmText,
                    color = if (destructive) p.destructiveTint else p.accent,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(p.energyContainer)
                        .border(1.dp, p.energyContainerBorder, CircleShape)
                        .tapClick {
                            val key = confirmation.checkboxParamKey?.takeIf { it.isNotBlank() }
                            val params = if (confirmation.checkboxTitle != null && key != null) {
                                mapOf(key to (if (confirmation.checkboxDisabled == true) {
                                    confirmation.checkboxDefault == true
                                } else checked))
                            } else null
                            onConfirm(params)
                        }
                        .padding(horizontal = 16.dp, vertical = 9.dp),
                )
            }
        }
    }
}

@Composable
private fun PluginSettingsPanel(
    plugin: InstalledPlugin,
    feed: ChannelFeedState,
    width: Dp,
    runningActionKey: String?,
    onClose: () -> Unit,
    onAction: (PluginAction) -> Unit,
    onActionById: (String, Map<String, Any?>?) -> Unit,
    onPickDirectory: (String) -> Unit,
) {
    val p = LocalPalette.current
    val brand = plugin.manifest.effectiveBrand
    val actions = feed.settingsActions + (feed.channelActions ?: plugin.manifest.channelActions.orEmpty())
    Column(
        Modifier
            .width(width)
            .fillMaxHeight()
            .padding(12.dp)
            .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Panel, elevation = 16.dp)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "${brand.displayName}设置",
                color = p.primaryText,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            GlassIconButton(
                icon = VsRes.Close,
                contentDescription = "关闭",
                onClick = onClose,
                filled = false,
                size = 32.dp,
                iconSize = 17.dp,
            )
        }
        Spacer(Modifier.height(10.dp))
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
            if (feed.settings.isEmpty() && actions.isEmpty()) {
                Box(Modifier.fillMaxWidth().padding(vertical = 40.dp), contentAlignment = Alignment.Center) {
                    Text("当前插件暂无可配置项", color = p.secondaryText, fontSize = 13.sp)
                }
            } else {
                for (field in feed.settings) {
                    PluginSettingFieldRow(
                        field = field,
                        runningActionKey = runningActionKey,
                        pluginId = plugin.id,
                        onActionById = onActionById,
                        onPickDirectory = onPickDirectory,
                    )
                }
                if (actions.isNotEmpty()) {
                    if (feed.settings.isNotEmpty()) {
                        Spacer(Modifier.height(8.dp))
                        Hairline()
                        Spacer(Modifier.height(12.dp))
                    }
                    SectionLabel("频道操作")
                    Spacer(Modifier.height(8.dp))
                    for (action in actions) {
                        val key = "${plugin.id}::${action.id}::channel"
                        val running = runningActionKey == key
                        val disabled = runningActionKey != null && !running
                        Row(
                            Modifier
                                .fillMaxWidth()
                                .padding(vertical = 3.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(p.surface)
                                .border(1.dp, p.surfaceBorder, RoundedCornerShape(10.dp))
                                .then(if (!disabled && !running) Modifier.tapClick { onAction(action) } else Modifier)
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            if (running) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(14.dp),
                                    color = p.accent,
                                    strokeWidth = 1.6.dp,
                                )
                                Spacer(Modifier.width(8.dp))
                            }
                            Text(
                                text = action.title,
                                color = if (action.destructive) p.destructiveTint else p.primaryText,
                                fontSize = 12.5.sp,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                }
            }
        }
    }
}

@Composable
private fun PluginSettingFieldRow(
    field: PluginSettingField,
    runningActionKey: String?,
    pluginId: String,
    onActionById: (String, Map<String, Any?>?) -> Unit,
    onPickDirectory: (String) -> Unit,
) {
    val p = LocalPalette.current
    when (field.kind) {
        "toggle" -> {
            val current = field.boolValue == true
            val actionID = field.actionID
            SettingsRow(
                title = field.title,
                modifier = Modifier.padding(vertical = 4.dp),
                trailing = {
                    if (actionID != null) {
                        VsSwitch(
                            checked = current,
                            onCheckedChange = { next ->
                                if (next != current && runningActionKey == null) {
                                    onActionById(actionID, mapOf("value" to next))
                                }
                            },
                        )
                    } else {
                        Text(if (current) "开" else "关", color = p.secondaryText, fontSize = 12.sp)
                    }
                },
            )
        }
        "path" -> {
            Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                Text(field.title, color = p.primaryText, fontSize = 13.5.sp, fontWeight = FontWeight.Medium)
                field.stringValue?.takeIf { it.isNotBlank() }?.let { value ->
                    Spacer(Modifier.height(5.dp))
                    Text(
                        text = value,
                        color = p.secondaryText,
                        fontSize = 11.sp,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(9.dp))
                            .background(p.surfaceHigh)
                            .padding(horizontal = 10.dp, vertical = 7.dp),
                    )
                }
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    field.actionID?.let { actionID ->
                        GlassPillButton(
                            text = field.buttonTitle?.takeIf { it.isNotBlank() } ?: "打开",
                            onClick = { onActionById(actionID, null) },
                        )
                    }
                    field.secondaryActionID?.let { secondaryID ->
                        GlassPillButton(
                            text = field.secondaryButtonTitle?.takeIf { it.isNotBlank() } ?: "更改",
                            onClick = { onPickDirectory(secondaryID) },
                        )
                    }
                }
            }
        }
        else -> {
            SettingsRow(
                title = field.title,
                modifier = Modifier.padding(vertical = 4.dp),
                trailing = {
                    Text(
                        text = field.stringValue ?: "",
                        color = p.primaryText,
                        fontSize = 12.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                },
            )
        }
    }
}

@Composable
private fun PluginHistoryPanel(
    plugin: InstalledPlugin,
    width: Dp,
    onClose: () -> Unit,
    onPlay: (PluginHistoryItem) -> Unit,
    onDelete: (PluginHistoryItem) -> Unit,
    onClear: () -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val pluginManager = app.plugins
    val p = LocalPalette.current
    val history = pluginManager.pluginHistory(plugin.id)
    Column(
        Modifier
            .width(width)
            .fillMaxHeight()
            .padding(12.dp)
            .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Panel, elevation = 16.dp)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "播放历史",
                color = p.primaryText,
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            if (history.isNotEmpty()) {
                Text(
                    text = "清空",
                    color = p.destructiveTint,
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .tapClick(onClear)
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                )
            }
            GlassIconButton(
                icon = VsRes.Close,
                contentDescription = "关闭",
                onClick = onClose,
                filled = false,
                size = 34.dp,
                iconSize = 18.dp,
            )
        }
        Spacer(Modifier.height(10.dp))
        if (history.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text("暂无播放记录", color = p.secondaryText, fontSize = 13.sp)
            }
        } else {
            LazyColumn(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
                contentPadding = PaddingValues(bottom = 8.dp),
            ) {
                items(history, key = { it.videoID }) { item ->
                    Row(
                        Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .tapClick { onPlay(item) }
                            .padding(vertical = 6.dp, horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            Modifier
                                .width(108.dp)
                                .aspectRatio(16f / 9f)
                                .clip(RoundedCornerShape(9.dp))
                                .background(p.surfaceLow)
                        ) {
                            RemoteImage(
                                url = item.thumbnailURL,
                                modifier = Modifier.fillMaxSize(),
                                fallback = { PluginImageFallback(plugin, Modifier.fillMaxSize()) },
                            )
                            Box(
                                Modifier
                                    .align(Alignment.BottomStart)
                                    .fillMaxWidth(item.progress.coerceIn(0f, 1f))
                                    .height(2.5.dp)
                                    .background(Brush.horizontalGradient(listOf(p.energyBlue, p.energySky, p.energyCyan)))
                            )
                        }
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = item.title.ifBlank { "视频" },
                                color = p.primaryText,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 2,
                                lineHeight = 17.sp,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Spacer(Modifier.height(3.dp))
                            val status = when {
                                item.isFinished -> "已看完"
                                item.duration > 0 -> "${TimeFormat.ms((item.lastPosition * 1000).toLong())} / ${TimeFormat.ms((item.duration * 1000).toLong())}"
                                else -> item.presenter ?: ""
                            }
                            Text(
                                text = status,
                                color = p.secondaryText,
                                fontSize = 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        GlassIconButton(
                            icon = VsRes.Delete,
                            contentDescription = "删除记录",
                            onClick = { onDelete(item) },
                            filled = false,
                            size = 34.dp,
                            iconSize = 16.dp,
                            tint = p.mutedIcon,
                        )
                    }
                }
            }
        }
    }
}
