package app.vediosoul.ui.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.vediosoul.VedioSoulApp
import app.vediosoul.data.HistoryItem
import app.vediosoul.data.VideoItem
import app.vediosoul.plugins.InstalledPlugin
import app.vediosoul.plugins.PluginResolvedPlayback
import app.vediosoul.plugins.PluginVideoItem
import android.net.Uri
import app.vediosoul.ui.components.EnergyFieldBackdrop
import app.vediosoul.ui.components.GlassIconButton
import app.vediosoul.ui.components.GlassPillButton
import app.vediosoul.ui.components.Hairline
import app.vediosoul.ui.components.SectionLabel
import app.vediosoul.ui.components.SegmentedPills
import app.vediosoul.ui.components.SettingsRow
import app.vediosoul.ui.components.VedioSoulLogoMark
import app.vediosoul.ui.components.VideoThumbnail
import app.vediosoul.ui.components.VsIcon
import app.vediosoul.ui.components.VsRes
import app.vediosoul.ui.components.VsSwitch
import app.vediosoul.ui.components.tapClick
import app.vediosoul.ui.theme.GlassStyle
import app.vediosoul.ui.theme.LocalPalette
import app.vediosoul.ui.theme.ThemeMode
import app.vediosoul.ui.theme.vsGlass
import app.vediosoul.util.TimeFormat
import kotlinx.coroutines.launch

private enum class HomeSheet { History, Settings }

private enum class LibraryFilter(val label: String, val icon: Int) {
    All("全部", VsRes.Grid),
    Recent("最近", VsRes.History),
    Name("名称", VsRes.Sort),
}

@Composable
fun HomeScreen(
    onOpenVideos: () -> Unit,
    onOpenFolder: () -> Unit,
    onPlayVideo: (VideoItem) -> Unit,
    onPlayHistory: (HistoryItem) -> Unit,
    onOpenChannel: (String) -> Unit,
    onPlayPluginPlayback: (InstalledPlugin, PluginVideoItem, PluginResolvedPlayback, Uri, Long) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val settings = app.settings
    val history = app.history
    val library = app.library
    val pluginManager = app.plugins
    val palette = LocalPalette.current
    val scope = rememberCoroutineScope()

    var sheet by remember { mutableStateOf<HomeSheet?>(null) }
    var showAllPlugins by remember { mutableStateOf(false) }
    var showUrlDialog by remember { mutableStateOf(false) }
    var lastSheet by remember { mutableStateOf<HomeSheet?>(null) }
    if (sheet != null) lastSheet = sheet
    var filter by remember { mutableStateOf(LibraryFilter.All) }

    val isEmpty = library.videos.isEmpty() && history.items.isEmpty()

    BackHandler(enabled = sheet != null) { sheet = null }

    Box(Modifier.fillMaxSize().background(palette.canvas)) {
        EnergyFieldBackdrop(
            modifier = Modifier.fillMaxSize(),
            energized = sheet != null,
        )
        Column(
            Modifier
                .fillMaxSize()
                .windowInsetsPadding(WindowInsets.safeDrawing)
        ) {
            HomeTopBar(
                onOpenVideos = onOpenVideos,
                onToggleTheme = {
                    settings.themeMode = if (palette.dark) ThemeMode.Light else ThemeMode.Dark
                },
                onOpenHistory = { sheet = HomeSheet.History },
                onOpenSettings = { sheet = HomeSheet.Settings },
                showUrlOpener = pluginManager.enabledUrlOpeners.isNotEmpty(),
                onOpenUrl = { showUrlDialog = true },
            )

            Box(Modifier.weight(1f).fillMaxWidth()) {
                if (isEmpty) {
                    EmptyHero(
                        isLoading = library.isLoading,
                        onOpenVideos = onOpenVideos,
                        onOpenFolder = onOpenFolder,
                    )
                } else {
                    LibraryContent(
                        filter = filter,
                        onPlayVideo = onPlayVideo,
                        onPlayHistory = onPlayHistory,
                    )
                }
            }

            HomePluginDock(
                plugins = pluginManager.plugins,
                onOpenChannel = onOpenChannel,
                onOpenAll = { showAllPlugins = true },
            )

            HomeBottomDock(
                filter = filter,
                onFilterChange = { filter = it },
                onRefresh = { scope.launch { library.refresh() } },
                onOpenFolder = onOpenFolder,
            )
        }

        AnimatedVisibility(
            visible = showAllPlugins,
            enter = fadeIn(tween(160)),
            exit = fadeOut(tween(160)),
        ) {
            AllPluginsOverlay(
                pluginManager = pluginManager,
                onDismiss = { showAllPlugins = false },
                onOpenChannel = onOpenChannel,
                onOpenUrl = { showUrlDialog = true },
                onManage = {
                    showAllPlugins = false
                    sheet = HomeSheet.Settings
                },
            )
        }

        if (showUrlDialog && pluginManager.enabledUrlOpeners.isNotEmpty()) {
            PluginUrlDialog(
                plugins = pluginManager.enabledUrlOpeners,
                onDismiss = { showUrlDialog = false },
                onPlay = onPlayPluginPlayback,
            )
        }

        AnimatedVisibility(
            visible = sheet != null,
            enter = fadeIn(tween(180)),
            exit = fadeOut(tween(180)),
        ) {
            Box(
                Modifier
                    .fillMaxSize()
                    .background(palette.scrim)
                    .tapClick { sheet = null }
            )
        }

        BoxWithConstraints(Modifier.fillMaxSize()) {
            val panelWidth = minOf(420.dp, maxWidth - 24.dp)
            AnimatedVisibility(
                visible = sheet != null,
                enter = slideInHorizontally(tween(260)) { it + 24 } + fadeIn(tween(200)),
                exit = slideOutHorizontally(tween(220)) { it + 24 } + fadeOut(tween(160)),
                modifier = Modifier.align(Alignment.TopEnd),
            ) {
                val visibleSheet = lastSheet
                if (visibleSheet != null) {
                    when (visibleSheet) {
                        HomeSheet.History -> HistoryPanel(
                            width = panelWidth,
                            onClose = { sheet = null },
                            onPlayHistory = { item ->
                                sheet = null
                                onPlayHistory(item)
                            },
                        )
                        HomeSheet.Settings -> SettingsPanel(
                            width = panelWidth,
                            onClose = { sheet = null },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun HomeTopBar(
    onOpenVideos: () -> Unit,
    onToggleTheme: () -> Unit,
    onOpenHistory: () -> Unit,
    onOpenSettings: () -> Unit,
    showUrlOpener: Boolean,
    onOpenUrl: () -> Unit,
) {
    val p = LocalPalette.current
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 28.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(9.dp)) {
            VedioSoulLogoMark(22.dp)
            Text(
                text = "VedioSoul",
                color = p.primaryText,
                fontSize = 20.sp,
                fontWeight = FontWeight.SemiBold,
                letterSpacing = (-0.4).sp,
            )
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
                icon = if (p.dark) VsRes.Sun else VsRes.Moon,
                contentDescription = "切换主题",
                onClick = onToggleTheme,
                filled = false,
            )
            if (showUrlOpener) {
                GlassIconButton(
                    icon = VsRes.Globe,
                    contentDescription = "通过插件打开链接",
                    onClick = onOpenUrl,
                    filled = false,
                )
            }
            GlassIconButton(
                icon = VsRes.Folder,
                contentDescription = "打开本地视频",
                onClick = onOpenVideos,
                filled = false,
            )
            GlassIconButton(
                icon = VsRes.History,
                contentDescription = "播放历史",
                onClick = onOpenHistory,
                filled = false,
            )
            GlassIconButton(
                icon = VsRes.Settings,
                contentDescription = "设置",
                onClick = onOpenSettings,
                filled = false,
            )
        }
    }
}

@Composable
private fun EmptyHero(
    isLoading: Boolean,
    onOpenVideos: () -> Unit,
    onOpenFolder: () -> Unit,
) {
    val p = LocalPalette.current
    Column(
        Modifier.fillMaxSize().padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        VedioSoulLogoMark(84.dp)
        Spacer(Modifier.height(18.dp))
        Text(
            text = "VedioSoul",
            color = p.primaryText,
            fontSize = 34.sp,
            fontWeight = FontWeight.SemiBold,
            letterSpacing = (-0.6).sp,
        )
        Spacer(Modifier.height(34.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
            GlassPillButton(
                text = "打开本地视频",
                onClick = onOpenVideos,
                icon = VsRes.Folder,
                primary = true,
            )
            GlassPillButton(
                text = "选择文件夹",
                onClick = onOpenFolder,
                icon = VsRes.FolderOpen,
            )
        }
        if (isLoading) {
            Spacer(Modifier.height(22.dp))
            CircularProgressIndicator(
                modifier = Modifier.size(20.dp),
                color = p.accent,
                strokeWidth = 2.dp,
            )
        }
    }
}

@Composable
private fun LibraryContent(
    filter: LibraryFilter,
    onPlayVideo: (VideoItem) -> Unit,
    onPlayHistory: (HistoryItem) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val library = app.library
    val history = app.history
    val p = LocalPalette.current
    val scope = rememberCoroutineScope()

    val videos = remember(library.videos, filter) {
        when (filter) {
            LibraryFilter.All -> library.videos
            LibraryFilter.Recent -> library.videos.sortedByDescending { it.dateAddedSec }.take(40)
            LibraryFilter.Name -> library.videos.sortedBy { it.title.lowercase() }
        }
    }
    val continuing = remember(history.items) {
        history.items.filter {
            !it.isFinished && it.positionMs > 3000L && it.progress > 0.01f
        }.take(8)
    }

    Column(Modifier.fillMaxSize()) {
        if (continuing.isNotEmpty() && filter == LibraryFilter.All) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 28.dp)) {
                SectionLabel("继续观看", Modifier.padding(bottom = 10.dp))
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(14.dp),
                    contentPadding = PaddingValues(end = 8.dp),
                ) {
                    items(continuing, key = { it.uri }) { item ->
                        ContinueCard(item = item, onClick = { onPlayHistory(item) })
                    }
                }
                Spacer(Modifier.height(16.dp))
            }
        }

        Row(
            Modifier.fillMaxWidth().padding(horizontal = 28.dp).padding(bottom = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = "本地视频",
                color = p.primaryText,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.width(10.dp))
            Text(
                text = "${videos.size} 个视频",
                color = p.secondaryText,
                fontSize = 12.sp,
                modifier = Modifier.weight(1f),
            )
            GlassIconButton(
                icon = VsRes.Refresh,
                contentDescription = "刷新媒体库",
                onClick = { scope.launch { library.refresh() } },
                filled = false,
                size = 34.dp,
                iconSize = 17.dp,
            )
        }

        if (videos.isEmpty() && library.isLoading) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(modifier = Modifier.size(22.dp), color = p.accent, strokeWidth = 2.dp)
            }
        } else if (videos.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text(
                    text = "没有找到视频，可以打开本地文件或选择文件夹",
                    color = p.secondaryText,
                    fontSize = 13.sp,
                )
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 200.dp),
                modifier = Modifier.fillMaxWidth().weight(1f),
                contentPadding = PaddingValues(start = 28.dp, end = 28.dp, bottom = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(16.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                items(videos, key = { it.key }) { video ->
                    VideoCard(
                        video = video,
                        progress = history.itemFor(video.key)?.takeIf { it.durationMs > 0 }?.progress ?: 0f,
                        onClick = { onPlayVideo(video) },
                    )
                }
            }
        }
    }
}

@Composable
private fun VideoCard(
    video: VideoItem,
    progress: Float,
    onClick: () -> Unit,
) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by androidx.compose.animation.core.animateFloatAsState(
        if (pressed) 0.97f else 1f,
        tween(90),
        label = "cardPress",
    )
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
            VideoThumbnail(video.uri, Modifier.fillMaxSize())
            Box(
                Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .height(52.dp)
                    .background(
                        Brush.verticalGradient(
                            listOf(Color.Transparent, Color.Black.copy(alpha = 0.62f))
                        )
                    )
            )
            if (video.durationMs > 0) {
                Text(
                    text = TimeFormat.ms(video.durationMs),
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
                            .background(
                                Brush.horizontalGradient(listOf(p.energyBlue, p.energySky, p.energyCyan))
                            )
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
        val meta = buildString {
            if (video.bucket.isNotBlank()) append(video.bucket)
            val sizeText = TimeFormat.size(video.sizeBytes)
            if (sizeText.isNotEmpty()) {
                if (isNotEmpty()) append(" · ")
                append(sizeText)
            }
        }
        if (meta.isNotEmpty()) {
            Spacer(Modifier.height(2.dp))
            Text(
                text = meta,
                color = p.secondaryText,
                fontSize = 11.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
private fun ContinueCard(item: HistoryItem, onClick: () -> Unit) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val scale by androidx.compose.animation.core.animateFloatAsState(
        if (pressed) 0.97f else 1f,
        tween(90),
        label = "continuePress",
    )
    val remaining = (item.durationMs - item.positionMs).coerceAtLeast(0L)
    Box(
        Modifier
            .width(272.dp)
            .graphicsLayer { scaleX = scale; scaleY = scale }
            .clickable(interactionSource = interaction, indication = null, onClick = onClick)
            .aspectRatio(16f / 9f)
            .clip(RoundedCornerShape(16.dp))
            .background(p.surfaceLow)
    ) {
        VideoThumbnail(android.net.Uri.parse(item.uri), Modifier.fillMaxSize())
        Box(
            Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        listOf(Color.Transparent, Color.Black.copy(alpha = 0.72f))
                    )
                )
        )
        Column(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .padding(12.dp)
        ) {
            Text(
                text = item.title.ifBlank { "视频" },
                color = Color.White,
                fontSize = 13.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Spacer(Modifier.height(3.dp))
            Text(
                text = "剩余 ${TimeFormat.ms(remaining)}",
                color = Color.White.copy(alpha = 0.78f),
                fontSize = 11.sp,
            )
        }
        Box(
            Modifier
                .align(Alignment.BottomStart)
                .fillMaxWidth()
                .height(3.dp)
                .background(Color.White.copy(alpha = 0.18f))
        ) {
            Box(
                Modifier
                    .fillMaxWidth(item.progress.coerceIn(0f, 1f))
                    .height(3.dp)
                    .background(Brush.horizontalGradient(listOf(p.energyBlue, p.energySky, p.energyCyan)))
            )
        }
    }
}

@Composable
private fun HomeBottomDock(
    filter: LibraryFilter,
    onFilterChange: (LibraryFilter) -> Unit,
    onRefresh: () -> Unit,
    onOpenFolder: () -> Unit,
) {
    val p = LocalPalette.current
    Box(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        Row(
            Modifier
                .vsGlass(CircleShape, GlassStyle.Dock, elevation = 14.dp)
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            for (option in LibraryFilter.entries) {
                val active = option == filter
                Row(
                    Modifier
                        .clip(CircleShape)
                        .background(if (active) p.energyContainer else Color.Transparent)
                        .then(
                            if (active) Modifier.border(1.dp, p.energyContainerBorder, CircleShape)
                            else Modifier
                        )
                        .tapClick { onFilterChange(option) }
                        .padding(horizontal = 13.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    VsIcon(
                        icon = option.icon,
                        contentDescription = null,
                        size = 16.dp,
                        tint = if (active) p.accent else p.secondaryText,
                    )
                    Text(
                        text = option.label,
                        color = if (active) p.accent else p.secondaryText,
                        fontSize = 12.5.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                    )
                }
            }
            Box(
                Modifier
                    .padding(horizontal = 4.dp)
                    .width(1.dp)
                    .height(18.dp)
                    .background(p.surfaceBorder)
            )
            GlassIconButton(
                icon = VsRes.Refresh,
                contentDescription = "刷新",
                onClick = onRefresh,
                filled = false,
                size = 36.dp,
                iconSize = 18.dp,
            )
            GlassIconButton(
                icon = VsRes.FolderOpen,
                contentDescription = "选择文件夹",
                onClick = onOpenFolder,
                filled = false,
                size = 36.dp,
                iconSize = 18.dp,
            )
        }
    }
}

@Composable
private fun HistoryPanel(
    width: androidx.compose.ui.unit.Dp,
    onClose: () -> Unit,
    onPlayHistory: (HistoryItem) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val history = app.history
    val p = LocalPalette.current
    var query by remember { mutableStateOf("") }
    var confirmClear by remember { mutableStateOf(false) }
    val filtered = remember(history.items, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) history.items
        else history.items.filter { it.title.lowercase().contains(q) || it.bucket.lowercase().contains(q) }
    }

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
            if (history.items.isNotEmpty()) {
                Text(
                    text = "清空",
                    color = p.destructiveTint,
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .tapClick { confirmClear = true }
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
        SearchField(value = query, onValueChange = { query = it }, placeholder = "搜索历史")
        Spacer(Modifier.height(10.dp))
        if (filtered.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text(
                    text = if (query.isBlank()) "暂无播放记录" else "没有匹配的记录",
                    color = p.secondaryText,
                    fontSize = 13.sp,
                )
            }
        } else {
            LazyColumn(
                Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
                contentPadding = PaddingValues(bottom = 8.dp),
            ) {
                items(filtered, key = { it.uri }) { item ->
                    HistoryRow(
                        item = item,
                        onClick = { onPlayHistory(item) },
                        onDelete = { history.remove(item.uri) },
                    )
                }
            }
        }
    }

    if (confirmClear) {
        AlertDialog(
            onDismissRequest = { confirmClear = false },
            containerColor = p.glassSolid,
            titleContentColor = p.primaryText,
            textContentColor = p.secondaryText,
            title = { Text("清空播放历史？", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text("所有观看记录与播放进度都会被移除。", fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = {
                    history.clear()
                    confirmClear = false
                }) {
                    Text("清空", color = p.destructiveTint, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmClear = false }) {
                    Text("取消", color = p.secondaryText)
                }
            },
        )
    }
}

@Composable
private fun HistoryRow(
    item: HistoryItem,
    onClick: () -> Unit,
    onDelete: () -> Unit,
) {
    val p = LocalPalette.current
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .tapClick(onClick)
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
            VideoThumbnail(android.net.Uri.parse(item.uri), Modifier.fillMaxSize(), logoSize = 18.dp)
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
                item.durationMs > 0 -> "${TimeFormat.ms(item.positionMs)} / ${TimeFormat.ms(item.durationMs)}"
                else -> item.bucket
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
            onClick = onDelete,
            filled = false,
            size = 34.dp,
            iconSize = 16.dp,
            tint = p.mutedIcon,
        )
    }
}

@Composable
private fun SettingsPanel(
    width: androidx.compose.ui.unit.Dp,
    onClose: () -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val settings = app.settings
    val p = LocalPalette.current
    val scrollState = rememberScrollState()

    Column(
        Modifier
            .width(width)
            .fillMaxHeight()
            .padding(12.dp)
            .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Panel, elevation = 16.dp)
            .padding(horizontal = 18.dp, vertical = 14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "设置",
                color = p.primaryText,
                fontSize = 18.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            GlassIconButton(
                icon = VsRes.Close,
                contentDescription = "关闭",
                onClick = onClose,
                filled = false,
                size = 34.dp,
                iconSize = 18.dp,
            )
        }
        Spacer(Modifier.height(8.dp))
        Column(Modifier.weight(1f).verticalScroll(scrollState)) {
            SectionLabel("外观")
            Spacer(Modifier.height(8.dp))
            SegmentedPills(
                options = ThemeMode.entries.map { it to it.label },
                selected = settings.themeMode,
                onSelect = { settings.themeMode = it },
            )
            Spacer(Modifier.height(16.dp))
            Hairline()
            Spacer(Modifier.height(14.dp))

            SectionLabel("播放")
            SettingsRow(
                title = "自动续播",
                subtitle = "从上次停止的位置继续播放",
                trailing = { VsSwitch(checked = settings.autoResume, onCheckedChange = { settings.autoResume = it }) },
            )
            SettingsRow(
                title = "播完自动下一集",
                trailing = { VsSwitch(checked = settings.autoPlayNext, onCheckedChange = { settings.autoPlayNext = it }) },
            )
            SettingsRow(
                title = "保持屏幕常亮",
                trailing = { VsSwitch(checked = settings.keepScreenOn, onCheckedChange = { settings.keepScreenOn = it }) },
            )
            Spacer(Modifier.height(8.dp))
            Hairline()
            Spacer(Modifier.height(14.dp))

            SectionLabel("手势")
            Spacer(Modifier.height(8.dp))
            SettingsRow(
                title = "双击跳转",
                trailing = {
                    SegmentedPills(
                        options = listOf(5 to "5 秒", 10 to "10 秒", 15 to "15 秒"),
                        selected = settings.doubleTapSeconds,
                        onSelect = { settings.doubleTapSeconds = it },
                    )
                },
            )
            SettingsRow(
                title = "手势控制",
                subtitle = "滑动调节进度、亮度与音量",
                trailing = { VsSwitch(checked = settings.gesturesEnabled, onCheckedChange = { settings.gesturesEnabled = it }) },
            )
            Spacer(Modifier.height(8.dp))
            Hairline()
            Spacer(Modifier.height(14.dp))

            SectionLabel("字幕")
            Spacer(Modifier.height(8.dp))
            SettingsRow(
                title = "字幕字号",
                trailing = {
                    SegmentedPills(
                        options = listOf(0 to "小", 1 to "中", 2 to "大"),
                        selected = settings.subtitleSize,
                        onSelect = { settings.subtitleSize = it },
                    )
                },
            )
            Spacer(Modifier.height(8.dp))
            Hairline()
            Spacer(Modifier.height(14.dp))

            PluginSettingsSection()
            Spacer(Modifier.height(8.dp))
            Hairline()
            Spacer(Modifier.height(16.dp))

            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                VedioSoulLogoMark(26.dp)
                Column {
                    Text("VedioSoul 0.3.0", color = p.primaryText, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                    Text("Android 平板版", color = p.secondaryText, fontSize = 11.sp)
                }
            }
            Spacer(Modifier.height(12.dp))
        }
    }
}

@Composable
fun SearchField(
    value: String,
    onValueChange: (String) -> Unit,
    placeholder: String,
    modifier: Modifier = Modifier,
) {
    val p = LocalPalette.current
    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(40.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(p.pillBg)
            .border(1.dp, p.surfaceBorder, RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        VsIcon(VsRes.Search, null, size = 17.dp, tint = p.secondaryText)
        Box(Modifier.weight(1f)) {
            if (value.isEmpty()) {
                Text(placeholder, color = p.mutedIcon, fontSize = 13.sp)
            }
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                singleLine = true,
                textStyle = TextStyle(color = p.primaryText, fontSize = 13.sp),
                cursorBrush = SolidColor(p.accent),
                modifier = Modifier.fillMaxWidth(),
            )
        }
        if (value.isNotEmpty()) {
            Box(
                Modifier.size(22.dp).clip(CircleShape).tapClick { onValueChange("") },
                contentAlignment = Alignment.Center,
            ) {
                VsIcon(VsRes.Close, "清除", size = 14.dp, tint = p.secondaryText)
            }
        }
    }
}
