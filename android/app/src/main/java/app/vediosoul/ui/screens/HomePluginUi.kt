package app.vediosoul.ui.screens

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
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
import androidx.compose.ui.geometry.Offset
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
import androidx.compose.ui.window.Dialog
import app.vediosoul.VedioSoulApp
import app.vediosoul.plugins.InstalledPlugin
import app.vediosoul.plugins.PluginBrand
import app.vediosoul.plugins.PluginCapability
import app.vediosoul.plugins.PluginException
import app.vediosoul.plugins.PluginManager
import app.vediosoul.plugins.PluginResolvedPlayback
import app.vediosoul.plugins.PluginVideoItem
import app.vediosoul.ui.components.GlassIconButton
import app.vediosoul.ui.components.GlassPillButton
import app.vediosoul.ui.components.SectionLabel
import app.vediosoul.ui.components.VsIcon
import app.vediosoul.ui.components.VsRes
import app.vediosoul.ui.components.VsSwitch
import app.vediosoul.ui.components.tapClick
import app.vediosoul.ui.theme.GlassStyle
import app.vediosoul.ui.theme.LocalDarkTheme
import app.vediosoul.ui.theme.LocalPalette
import app.vediosoul.ui.theme.vsGlass
import kotlinx.coroutines.launch

@Composable
fun PluginBrandTile(
    brand: PluginBrand,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    wordmarkSize: Int = 24,
) {
    val p = LocalPalette.current
    val isLight = !LocalDarkTheme.current
    val primary = brandColor(brand.primaryColor)
    val secondary = brandColor(brand.secondaryColor)
    val shape = RoundedCornerShape(16.dp)
    Box(
        modifier
            .clip(shape)
            .background(
                if (isLight) Color.White.copy(alpha = 0.38f) else Color(0xFF161820).copy(alpha = 0.72f)
            )
            .border(0.75.dp, p.surfaceBorder, shape),
        contentAlignment = Alignment.Center,
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val radius = size.minDimension * 0.85f
            val c1 = Offset(size.width * 0.22f, size.height * 0.32f)
            val c2 = Offset(size.width * 0.80f, size.height * 0.72f)
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        primary.copy(alpha = if (enabled) 0.42f else 0.10f),
                        Color.Transparent
                    ),
                    center = c1,
                    radius = radius
                ),
                radius = radius,
                center = c1
            )
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        secondary.copy(alpha = if (enabled) 0.50f else 0.10f),
                        Color.Transparent
                    ),
                    center = c2,
                    radius = radius
                ),
                radius = radius,
                center = c2
            )
        }
        Text(
            text = brand.wordmark,
            color = primary.copy(alpha = if (enabled) 1f else 0.42f),
            fontSize = wordmarkSize.sp,
            fontWeight = FontWeight.Black,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(horizontal = 12.dp),
        )
    }
}

@Composable
fun HomePluginDock(
    plugins: List<InstalledPlugin>,
    onOpenChannel: (String) -> Unit,
    onOpenAll: () -> Unit,
) {
    if (plugins.isEmpty()) return
    val p = LocalPalette.current
    val enabledChannels = plugins.filter {
        it.isEnabled && it.manifest.capabilities.contains(PluginCapability.Channel)
    }
    Column(
        Modifier.fillMaxWidth().padding(horizontal = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (enabledChannels.isNotEmpty()) {
            Row(
                Modifier
                    .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Dock, elevation = 12.dp)
                    .horizontalScroll(rememberScrollState())
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                for (plugin in enabledChannels) {
                    Box(
                        Modifier
                            .width(146.dp)
                            .height(74.dp)
                            .clip(RoundedCornerShape(15.dp))
                            .tapClick { onOpenChannel(plugin.id) }
                    ) {
                        PluginBrandTile(
                            brand = plugin.manifest.effectiveBrand,
                            modifier = Modifier.fillMaxSize(),
                            wordmarkSize = 22,
                        )
                    }
                }
            }
            Spacer(Modifier.height(6.dp))
        }
        Row(
            Modifier
                .vsGlass(CircleShape, GlassStyle.Floating, elevation = 6.dp)
                .tapClick(onOpenAll)
                .padding(horizontal = 13.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            VsIcon(
                VsRes.ChevronDown,
                null,
                size = 14.dp,
                tint = p.primaryText,
                modifier = Modifier.graphicsLayer { rotationZ = 180f },
            )
            Text(
                text = "全部插件 ${plugins.size}",
                color = p.primaryText,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
            )
        }
    }
}

@Composable
fun AllPluginsOverlay(
    pluginManager: PluginManager,
    onDismiss: () -> Unit,
    onOpenChannel: (String) -> Unit,
    onOpenUrl: () -> Unit,
    onManage: () -> Unit,
) {
    val p = LocalPalette.current
    val plugins = pluginManager.plugins
    var pendingRemove by remember { mutableStateOf<InstalledPlugin?>(null) }

    Column(
        Modifier
            .fillMaxSize()
            .background(p.canvas)
            .windowInsetsPadding(WindowInsets.safeDrawing)
    ) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 28.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                Modifier
                    .vsGlass(CircleShape, GlassStyle.Floating, elevation = 6.dp)
                    .tapClick(onDismiss)
                    .padding(horizontal = 13.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp),
            ) {
                VsIcon(VsRes.ChevronDown, null, size = 15.dp)
                Text("收起", color = p.primaryText, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            }
            Spacer(Modifier.width(14.dp))
            Text(
                text = "全部插件",
                color = p.primaryText,
                fontSize = 19.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.width(8.dp))
            Text(
                text = "${plugins.size}",
                color = p.secondaryText,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(p.surfaceHigh)
                    .padding(horizontal = 8.dp, vertical = 2.dp),
            )
            Spacer(Modifier.weight(1f))
            GlassPillButton(
                text = "管理插件",
                onClick = onManage,
                icon = VsRes.Settings,
            )
        }
        if (plugins.isEmpty()) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text("尚未安装插件", color = p.secondaryText, fontSize = 13.sp)
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Adaptive(minSize = 190.dp),
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(start = 28.dp, end = 28.dp, top = 8.dp, bottom = 30.dp),
                horizontalArrangement = Arrangement.spacedBy(18.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                items(plugins, key = { it.id }) { plugin ->
                    val brand = plugin.manifest.effectiveBrand
                    val enabled = plugin.isEnabled
                    Column(Modifier.fillMaxWidth()) {
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .aspectRatio(16f / 10f)
                                .clip(RoundedCornerShape(18.dp))
                                .tapClick {
                                    if (!plugin.isEnabled) {
                                        pluginManager.setEnabled(plugin.id, true)
                                        if (plugin.manifest.capabilities.contains(PluginCapability.Channel)) {
                                            onDismiss()
                                            onOpenChannel(plugin.id)
                                        } else if (plugin.manifest.capabilities.contains(PluginCapability.UrlOpener)) {
                                            onDismiss()
                                            onOpenUrl()
                                        }
                                    } else if (plugin.manifest.capabilities.contains(PluginCapability.Channel)) {
                                        onDismiss()
                                        onOpenChannel(plugin.id)
                                    } else if (plugin.manifest.capabilities.contains(PluginCapability.UrlOpener)) {
                                        onDismiss()
                                        onOpenUrl()
                                    }
                                }
                        ) {
                            PluginBrandTile(
                                brand = brand,
                                modifier = Modifier.fillMaxSize(),
                                enabled = enabled,
                                wordmarkSize = 28,
                            )
                        }
                        Spacer(Modifier.height(7.dp))
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = plugin.manifest.name,
                                    color = p.primaryText,
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "v${plugin.manifest.version} · ${
                                        if (enabled) "已启用" else "已停用"
                                    }",
                                    color = p.secondaryText,
                                    fontSize = 11.sp,
                                    maxLines = 1,
                                )
                            }
                            VsSwitch(
                                checked = enabled,
                                onCheckedChange = { pluginManager.setEnabled(plugin.id, it) },
                            )
                            Spacer(Modifier.width(4.dp))
                            GlassIconButton(
                                icon = VsRes.Delete,
                                contentDescription = "移除插件",
                                onClick = { pendingRemove = plugin },
                                filled = false,
                                size = 32.dp,
                                iconSize = 16.dp,
                                tint = p.mutedIcon,
                            )
                        }
                    }
                }
            }
        }
    }

    val removeTarget = pendingRemove
    if (removeTarget != null) {
        AlertDialog(
            onDismissRequest = { pendingRemove = null },
            containerColor = p.glassSolid,
            titleContentColor = p.primaryText,
            textContentColor = p.secondaryText,
            title = { Text("移除「${removeTarget.manifest.name}」？", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text("插件文件会被删除，之后可以重新导入。", fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = {
                    pluginManager.removePlugin(removeTarget.id)
                    pendingRemove = null
                }) {
                    Text("移除", color = p.destructiveTint, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingRemove = null }) {
                    Text("取消", color = p.secondaryText)
                }
            },
        )
    }
}

@Composable
fun PluginSettingsSection() {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val manager = app.plugins
    val p = LocalPalette.current
    val scope = rememberCoroutineScope()
    var notice by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    var pendingRemove by remember { mutableStateOf<InstalledPlugin?>(null) }

    val zipLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) {
            busy = true
            notice = null
            scope.launch {
                try {
                    val installed = manager.importZip(uri)
                    notice = "已导入 ${installed.manifest.name}"
                } catch (e: Exception) {
                    notice = e.message ?: "导入失败"
                } finally {
                    busy = false
                }
            }
        }
    }
    val folderLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        if (uri != null) {
            busy = true
            notice = null
            scope.launch {
                try {
                    val installed = manager.importFolder(uri)
                    notice = "已导入 ${installed.manifest.name}"
                } catch (e: Exception) {
                    notice = e.message ?: "导入失败"
                } finally {
                    busy = false
                }
            }
        }
    }

    Column {
        SectionLabel("插件")
        Spacer(Modifier.height(9.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            GlassPillButton(
                text = "导入插件",
                onClick = {
                    zipLauncher.launch(
                        arrayOf(
                            "application/zip",
                            "application/x-zip-compressed",
                            "application/octet-stream",
                            "*/*"
                        )
                    )
                },
                icon = VsRes.Add,
                enabled = !busy,
            )
            GlassPillButton(
                text = "导入文件夹",
                onClick = { folderLauncher.launch(null) },
                icon = VsRes.FolderOpen,
                enabled = !busy,
            )
        }
        if (busy) {
            Spacer(Modifier.height(8.dp))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CircularProgressIndicator(
                    modifier = Modifier.size(14.dp),
                    color = p.accent,
                    strokeWidth = 1.6.dp,
                )
                Text("正在导入…", color = p.secondaryText, fontSize = 12.sp)
            }
        }
        notice?.let { text ->
            Spacer(Modifier.height(8.dp))
            Text(text, color = p.secondaryText, fontSize = 11.5.sp, lineHeight = 16.sp)
        }
        Spacer(Modifier.height(8.dp))
        if (manager.plugins.isEmpty()) {
            Text("尚未安装插件", color = p.secondaryText, fontSize = 12.sp)
        } else {
            for (plugin in manager.plugins) {
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    PluginBrandTile(
                        brand = plugin.manifest.effectiveBrand,
                        modifier = Modifier.width(64.dp).height(40.dp),
                        enabled = plugin.isEnabled,
                        wordmarkSize = 13,
                    )
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = plugin.manifest.name,
                            color = p.primaryText,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        val sub = buildString {
                            append("v${plugin.manifest.version}")
                            plugin.manifest.description?.takeIf { it.isNotBlank() }?.let { append(" · $it") }
                        }
                        Text(
                            text = sub,
                            color = p.secondaryText,
                            fontSize = 11.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    VsSwitch(
                        checked = plugin.isEnabled,
                        onCheckedChange = { manager.setEnabled(plugin.id, it) },
                    )
                    GlassIconButton(
                        icon = VsRes.Delete,
                        contentDescription = "移除插件",
                        onClick = { pendingRemove = plugin },
                        filled = false,
                        size = 32.dp,
                        iconSize = 16.dp,
                        tint = p.mutedIcon,
                    )
                }
            }
        }
    }

    val removeTarget = pendingRemove
    if (removeTarget != null) {
        AlertDialog(
            onDismissRequest = { pendingRemove = null },
            containerColor = p.glassSolid,
            titleContentColor = p.primaryText,
            textContentColor = p.secondaryText,
            title = { Text("移除「${removeTarget.manifest.name}」？", fontSize = 16.sp, fontWeight = FontWeight.SemiBold) },
            text = { Text("插件文件会被删除，之后可以重新导入。", fontSize = 13.sp) },
            confirmButton = {
                TextButton(onClick = {
                    manager.removePlugin(removeTarget.id)
                    pendingRemove = null
                }) {
                    Text("移除", color = p.destructiveTint, fontWeight = FontWeight.SemiBold)
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingRemove = null }) {
                    Text("取消", color = p.secondaryText)
                }
            },
        )
    }
}

@Composable
fun PluginUrlDialog(
    plugins: List<InstalledPlugin>,
    onDismiss: () -> Unit,
    onPlay: (InstalledPlugin, PluginVideoItem, PluginResolvedPlayback, Uri, Long) -> Unit,
) {
    if (plugins.isEmpty()) return
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val manager = app.plugins
    val p = LocalPalette.current
    val scope = rememberCoroutineScope()
    var selectedId by remember(plugins.map { it.id }) { mutableStateOf(plugins.first().id) }
    val selected = plugins.firstOrNull { it.id == selectedId } ?: plugins.first()
    var url by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }

    Dialog(onDismissRequest = { if (!busy) onDismiss() }) {
        Column(
            Modifier
                .width(560.dp)
                .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Panel, elevation = 24.dp)
                .padding(20.dp)
        ) {
            Text(
                text = "通过插件打开链接",
                color = p.primaryText,
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.height(12.dp))
            if (plugins.size > 1) {
                Row(
                    Modifier.horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    for (plugin in plugins) {
                        val active = plugin.id == selected.id
                        Text(
                            text = plugin.manifest.effectiveBrand.displayName,
                            color = if (active) p.accent else p.secondaryText,
                            fontSize = 12.sp,
                            fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (active) p.energyContainer else p.pillBg)
                                .border(
                                    1.dp,
                                    if (active) p.energyContainerBorder else p.surfaceBorder,
                                    CircleShape
                                )
                                .tapClick { selectedId = plugin.id }
                                .padding(horizontal = 12.dp, vertical = 6.dp),
                        )
                    }
                }
                Spacer(Modifier.height(10.dp))
            }
            val placeholder = selected.manifest.urlPlaceholder?.takeIf { it.isNotBlank() }
                ?: "粘贴链接…"
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(46.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(p.pillBg)
                    .border(1.dp, p.surfaceBorder, RoundedCornerShape(13.dp))
                    .padding(horizontal = 13.dp),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (url.isEmpty()) {
                    Text(placeholder, color = p.mutedIcon, fontSize = 13.sp, maxLines = 1)
                }
                BasicTextField(
                    value = url,
                    onValueChange = {
                        url = it
                        error = null
                    },
                    singleLine = true,
                    textStyle = TextStyle(color = p.primaryText, fontSize = 13.5.sp),
                    cursorBrush = SolidColor(p.accent),
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            error?.let {
                Spacer(Modifier.height(8.dp))
                Text(it, color = p.destructiveTint, fontSize = 12.sp, lineHeight = 17.sp)
            }
            Spacer(Modifier.height(16.dp))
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
                        .tapClick { if (!busy) onDismiss() }
                        .padding(horizontal = 14.dp, vertical = 9.dp),
                )
                Spacer(Modifier.width(8.dp))
                GlassPillButton(
                    text = if (busy) "解析中…" else "打开",
                    primary = true,
                    enabled = url.isNotBlank() && !busy,
                    onClick = {
                        val raw = url.trim()
                        busy = true
                        error = null
                        scope.launch {
                            try {
                                val resolved = manager.resolveUrl(selected, raw)
                                val uri = manager.resolvePlaybackUri(selected, resolved)
                                    ?: throw PluginException("插件未返回可播放地址")
                                val history = manager.pluginHistory(selected.id)
                                    .firstOrNull { it.videoID == raw }
                                val resumeMs = if (history != null && !history.isFinished && history.lastPosition > 3.0) {
                                    (history.lastPosition * 1000.0).toLong()
                                } else 0L
                                val video = PluginVideoItem(
                                    id = raw,
                                    title = resolved.title?.takeIf { it.isNotBlank() } ?: raw,
                                    canonicalURL = raw,
                                )
                                onDismiss()
                                onPlay(selected, video, resolved, uri, resumeMs)
                            } catch (e: Exception) {
                                error = e.message ?: "解析失败"
                            } finally {
                                busy = false
                            }
                        }
                    },
                )
            }
        }
    }
}
