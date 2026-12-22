package app.vediosoul.ui.screens

import android.content.Context
import android.content.Intent
import android.graphics.Color as AndroidColor
import android.net.Uri
import android.provider.Settings as AndroidSettings
import android.util.TypedValue
import android.view.WindowManager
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
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.PlayerView
import app.vediosoul.VedioSoulApp
import app.vediosoul.player.LoopMode
import app.vediosoul.player.PlayerController
import app.vediosoul.player.PlayerPanel
import app.vediosoul.player.PlayerSession
import app.vediosoul.player.ResizeMode
import app.vediosoul.player.TrackChoice
import app.vediosoul.player.playerGestures
import app.vediosoul.ui.components.GlassIconButton
import app.vediosoul.ui.components.GlassPillButton
import app.vediosoul.ui.components.Hairline
import app.vediosoul.ui.components.MonoTabularText
import app.vediosoul.ui.components.ScrubSlider
import app.vediosoul.ui.components.SectionLabel
import app.vediosoul.ui.components.SegmentedPills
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
import kotlin.math.abs
import kotlin.math.min

@Composable
fun PlayerScreen(
    session: PlayerSession,
    isInPip: Boolean,
    onBack: () -> Unit,
    onEnterPip: (Float) -> Unit,
    backLabel: String = "首页",
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val activity = context.findActivityCompat()
    val p = LocalPalette.current
    val controller = remember(session) {
        PlayerController(context, session, app.settings, app.history, app.plugins)
    }

    DisposableEffect(controller) {
        onDispose { controller.release() }
    }

    LaunchedEffect(controller) {
        while (true) {
            controller.tick()
            delay(180)
        }
    }

    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner, isInPip) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP && activity?.isInPictureInPictureMode != true) {
                controller.pauseForBackground()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    DisposableEffect(activity, isInPip) {
        val window = activity?.window
        val insetsController = if (window != null) {
            WindowCompat.getInsetsController(window, window.decorView)
        } else null
        if (!isInPip) {
            insetsController?.hide(WindowInsetsCompat.Type.systemBars())
            insetsController?.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        } else {
            insetsController?.show(WindowInsetsCompat.Type.systemBars())
        }
        onDispose {
            insetsController?.show(WindowInsetsCompat.Type.systemBars())
        }
    }

    val window = activity?.window
    DisposableEffect(window, controller.settings.keepScreenOn) {
        if (controller.settings.keepScreenOn) {
            window?.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }
        onDispose { window?.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) }
    }

    var brightness by remember { mutableFloatStateOf(readInitialBrightness(context, window)) }
    DisposableEffect(window) {
        onDispose {
            if (window != null) {
                val attrs = window.attributes
                attrs.screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                window.attributes = attrs
            }
        }
    }
    val applyBrightness: (Float) -> Unit = { value ->
        brightness = value
        val attrs = window?.attributes
        if (attrs != null) {
            attrs.screenBrightness = value.coerceIn(0.01f, 1f)
            window.attributes = attrs
        }
    }

    var seekPreviewMs by remember { mutableStateOf<Long?>(null) }

    val subtitlePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            try {
                context.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Exception) {
            }
            controller.addExternalSubtitle(uri)
        }
    }

    BackHandler {
        when {
            controller.activePanel != PlayerPanel.None -> controller.closePanel()
            controller.zoom > 1.005f -> controller.resetZoomPan()
            else -> onBack()
        }
    }

    BoxWithConstraints(Modifier.fillMaxSize().background(Color.Black)) {
        val panelWidth = minOf(344.dp, maxWidth * 0.46f)
        val compact = maxWidth < 820.dp

        AndroidView(
            factory = { ctx ->
                PlayerView(ctx).apply {
                    useController = false
                    setShowBuffering(PlayerView.SHOW_BUFFERING_NEVER)
                    setShutterBackgroundColor(AndroidColor.BLACK)
                    setKeepContentOnPlayerReset(true)
                    setShutterBackgroundColor(AndroidColor.BLACK)
                    resizeMode = AspectRatioFrameLayout.RESIZE_MODE_FIT
                    subtitleView?.setBottomPaddingFraction(0.14f)
                }
            },
            update = { view ->
                if (view.player !== controller.player) {
                    view.player = controller.player
                }
                view.resizeMode = when (controller.resizeMode) {
                    ResizeMode.Fit -> AspectRatioFrameLayout.RESIZE_MODE_FIT
                    ResizeMode.Fill -> AspectRatioFrameLayout.RESIZE_MODE_FILL
                    ResizeMode.Zoom -> AspectRatioFrameLayout.RESIZE_MODE_ZOOM
                }
                view.subtitleView?.setStyle(
                    CaptionStyleCompat(
                        AndroidColor.WHITE,
                        AndroidColor.TRANSPARENT,
                        AndroidColor.TRANSPARENT,
                        CaptionStyleCompat.EDGE_TYPE_OUTLINE,
                        AndroidColor.BLACK,
                        null,
                    )
                )
                val sp = when (controller.settings.subtitleSize) {
                    0 -> 17f
                    1 -> 22f
                    else -> 28f
                }
                view.subtitleView?.setFixedTextSize(TypedValue.COMPLEX_UNIT_SP, sp)
            },
            modifier = Modifier
                .fillMaxSize()
                .graphicsLayer {
                    val rot = controller.rotation
                    rotationZ = rot.toFloat()
                    val rotateScale = if (rot % 180 != 0) {
                        val sw = size.width.coerceAtLeast(1f)
                        val sh = size.height.coerceAtLeast(1f)
                        min(sw / sh, sh / sw)
                    } else 1f
                    val scale = rotateScale * controller.zoom
                    scaleX = scale
                    scaleY = scale
                    translationX = controller.panX
                    translationY = controller.panY
                }
        )

        if (!isInPip) {
            Box(
                Modifier
                    .fillMaxSize()
                    .playerGestures(
                        controller = controller,
                        enabled = controller.settings.gesturesEnabled,
                        doubleTapSeconds = controller.settings.doubleTapSeconds,
                        currentBrightness = { brightness },
                        onChangeBrightness = applyBrightness,
                        onSeekPreview = { seekPreviewMs = it },
                    )
            )
        }

        if (!isInPip) {
            if (controller.activePanel != PlayerPanel.None) {
                Box(
                    Modifier
                        .fillMaxSize()
                        .background(Color.Black.copy(alpha = 0.22f))
                        .tapClick { controller.closePanel() }
                )
            }

            AnimatedVisibility(
                visible = controller.controlsVisible,
                enter = fadeIn(tween(180)),
                exit = fadeOut(tween(180)),
                modifier = Modifier.fillMaxSize(),
            ) {
                Box(Modifier.fillMaxSize()) {
                    Box(
                        Modifier
                            .align(Alignment.TopCenter)
                            .fillMaxWidth()
                            .height(112.dp)
                            .background(
                                Brush.verticalGradient(
                                    listOf(Color.Black.copy(alpha = 0.66f), Color.Transparent)
                                )
                            )
                    )
                    Box(
                        Modifier
                            .align(Alignment.BottomCenter)
                            .fillMaxWidth()
                            .height(150.dp)
                            .background(
                                Brush.verticalGradient(
                                    listOf(Color.Transparent, Color.Black.copy(alpha = 0.62f))
                                )
                            )
                    )

                    // Top bar
                    Box(
                        Modifier
                            .align(Alignment.TopCenter)
                            .fillMaxWidth()
                            .windowInsetsPadding(WindowInsets.displayCutout)
                            .padding(horizontal = 18.dp, vertical = 12.dp)
                    ) {
                        Row(
                            Modifier
                                .align(Alignment.CenterStart)
                                .vsGlass(CircleShape, GlassStyle.Floating, elevation = 8.dp)
                                .tapClick { onBack() }
                                .padding(horizontal = 12.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            VsIcon(VsRes.ChevronLeft, "返回", size = 16.dp)
                            Text(backLabel, color = p.primaryText, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
                        }
                        Text(
                            text = controller.current?.title?.ifBlank { "VedioSoul" } ?: "VedioSoul",
                            color = Color.White,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .align(Alignment.Center)
                                .padding(horizontal = 130.dp),
                        )
                        val aspect = remember(controller.videoWidth, controller.videoHeight, controller.rotation) {
                            val w = controller.videoWidth
                            val h = controller.videoHeight
                            if (w > 0 && h > 0) {
                                if (controller.rotation % 180 != 0) h.toFloat() / w.toFloat()
                                else w.toFloat() / h.toFloat()
                            } else 16f / 9f
                        }
                        Box(
                            Modifier
                                .align(Alignment.CenterEnd)
                                .size(38.dp)
                                .vsGlass(CircleShape, GlassStyle.Floating, elevation = 8.dp)
                                .tapClick { onEnterPip(aspect) },
                            contentAlignment = Alignment.Center,
                        ) {
                            VsIcon(VsRes.Pip, "画中画", size = 18.dp)
                        }
                    }

                    if (!controller.isPlaying && !controller.isBuffering) {
                        Box(
                            Modifier
                                .align(Alignment.Center)
                                .size(84.dp)
                                .vsGlass(CircleShape, GlassStyle.Floating, elevation = 16.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            VsIcon(
                                icon = VsRes.Play,
                                contentDescription = "播放",
                                size = 32.dp,
                                tint = p.primaryText,
                            )
                        }
                    }

                    if (!compact || controller.activePanel == PlayerPanel.None) {
                        Box(
                            Modifier
                                .align(Alignment.BottomCenter)
                                .fillMaxWidth()
                                .padding(
                                    start = 16.dp,
                                    end = if (controller.activePanel != PlayerPanel.None) panelWidth + 24.dp else 16.dp,
                                    bottom = 16.dp,
                                )
                                .windowInsetsPadding(WindowInsets.displayCutout),
                            contentAlignment = Alignment.Center,
                        ) {
                            PlayerControlBar(
                                controller = controller,
                                compact = compact,
                                seekPreviewMs = seekPreviewMs,
                                onPreview = { seekPreviewMs = it },
                                modifier = Modifier.fillMaxWidth().widthIn(max = 920.dp),
                            )
                        }
                    }
                }
            }

            if (controller.isBuffering && !controller.isPlaying) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(28.dp),
                        color = Color.White,
                        strokeWidth = 2.5.dp,
                    )
                }
            }

        }

        // Side panel (playlist / tracks / settings)
        var lastPanel by remember { mutableStateOf(PlayerPanel.Playlist) }
        if (controller.activePanel != PlayerPanel.None) lastPanel = controller.activePanel
        val shownPanel = if (controller.activePanel != PlayerPanel.None) controller.activePanel else lastPanel
        AnimatedVisibility(
            visible = controller.activePanel != PlayerPanel.None,
            enter = slideInHorizontally(tween(260)) { it + 24 } + fadeIn(tween(180)),
            exit = slideOutHorizontally(tween(220)) { it + 24 } + fadeOut(tween(160)),
            modifier = Modifier
                .align(Alignment.CenterEnd)
                .padding(top = 12.dp, bottom = 12.dp, end = 12.dp),
        ) {
            PlayerSidePanel(
                panel = shownPanel,
                controller = controller,
                width = panelWidth,
                onClose = { controller.closePanel() },
                onImportSubtitle = { subtitlePicker.launch(arrayOf("*/*")) },
            )
        }

        if (!isInPip) {
            // Seek preview indicator
            val preview = seekPreviewMs
            if (preview != null) {
                Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Column(
                        Modifier
                            .vsGlass(RoundedCornerShape(18.dp), GlassStyle.Floating, elevation = 14.dp)
                            .padding(horizontal = 20.dp, vertical = 12.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                    ) {
                        MonoTabularText(
                            text = TimeFormat.ms(preview),
                            color = p.accent,
                            fontSize = 22,
                            fontWeight = FontWeight.SemiBold,
                        )
                        Text(
                            text = "/ ${TimeFormat.ms(controller.durationMs)}",
                            color = p.secondaryText,
                            fontSize = 11.sp,
                        )
                    }
                }
            }

            // OSD
            val osd = controller.osd
            if (osd != null && seekPreviewMs == null) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .windowInsetsPadding(WindowInsets.displayCutout)
                        .padding(top = 76.dp),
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
    }
}

@Composable
private fun PlayerControlBar(
    controller: PlayerController,
    compact: Boolean,
    seekPreviewMs: Long?,
    onPreview: (Long?) -> Unit,
    modifier: Modifier = Modifier,
) {
    val p = LocalPalette.current
    val displayPos = seekPreviewMs ?: controller.positionMs
    val subtitleActive = controller.activePanel == PlayerPanel.Tracks ||
        (!controller.subtitlesOff && controller.selectedSubtitleKey != null)

    Row(
        modifier = modifier
            .vsGlass(RoundedCornerShape(32.dp), GlassStyle.Floating, elevation = 16.dp)
            .padding(horizontal = 10.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        GlassIconButton(
            icon = if (controller.isPlaying) VsRes.Pause else VsRes.Play,
            contentDescription = if (controller.isPlaying) "暂停" else "播放",
            onClick = { controller.togglePlayPause() },
            filled = false,
            size = 42.dp,
            iconSize = 24.dp,
        )
        if (!compact) {
            GlassIconButton(
                icon = VsRes.SkipPrevious,
                contentDescription = "上一个",
                onClick = { controller.playPrevious() },
                filled = false,
                size = 36.dp,
                iconSize = 19.dp,
                enabled = controller.hasPrevious,
            )
            GlassIconButton(
                icon = VsRes.SkipNext,
                contentDescription = "下一个",
                onClick = { controller.playNext() },
                filled = false,
                size = 36.dp,
                iconSize = 19.dp,
                enabled = controller.hasNext || controller.loopMode == LoopMode.All,
            )
        }
        MonoTabularText(
            text = TimeFormat.ms(displayPos),
            color = if (seekPreviewMs != null) p.accent else p.primaryText,
            fontSize = 11,
            modifier = Modifier.width(50.dp).padding(start = 4.dp),
        )
        ScrubSlider(
            valueMs = controller.positionMs,
            durationMs = controller.durationMs,
            bufferedMs = controller.bufferedMs,
            onPreview = onPreview,
            onSeek = { controller.seekTo(it) },
            modifier = Modifier.weight(1f),
        )
        if (!compact) {
            MonoTabularText(
                text = if (controller.durationMs > 0) TimeFormat.ms(controller.durationMs) else "--:--",
                color = p.secondaryText,
                fontSize = 11,
                modifier = Modifier.width(52.dp),
            )
        }
        SpeedChip(controller = controller, showLabel = !compact)
        GlassIconButton(
            icon = VsRes.Subtitles,
            contentDescription = "字幕与音轨",
            onClick = { controller.togglePanel(PlayerPanel.Tracks) },
            active = subtitleActive,
            filled = false,
            size = 38.dp,
            iconSize = 19.dp,
        )
        if (!compact) {
            GlassIconButton(
                icon = VsRes.Rotate,
                contentDescription = "旋转画面",
                onClick = { controller.rotateClockwise() },
                active = controller.rotation != 0,
                filled = false,
                size = 38.dp,
                iconSize = 19.dp,
            )
        }
        GlassIconButton(
            icon = VsRes.List,
            contentDescription = "播放列表",
            onClick = { controller.togglePanel(PlayerPanel.Playlist) },
            active = controller.activePanel == PlayerPanel.Playlist,
            filled = false,
            size = 38.dp,
            iconSize = 19.dp,
        )
        GlassIconButton(
            icon = VsRes.Settings,
            contentDescription = "播放设置",
            onClick = { controller.togglePanel(PlayerPanel.Settings) },
            active = controller.activePanel == PlayerPanel.Settings,
            filled = false,
            size = 38.dp,
            iconSize = 19.dp,
        )
    }
}

@Composable
private fun SpeedChip(controller: PlayerController, showLabel: Boolean) {
    val p = LocalPalette.current
    val speeds = remember { listOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 2f, 3f) }
    val active = abs(controller.speed - 1f) > 0.01f
    Row(
        Modifier
            .clip(CircleShape)
            .background(if (active) p.energyContainer else Color.Transparent)
            .then(if (active) Modifier.border(1.dp, p.energyContainerBorder, CircleShape) else Modifier)
            .tapClick {
                val idx = speeds.indexOfFirst { abs(it - controller.speed) < 0.01f }
                val next = speeds[if (idx < 0) 2 else (idx + 1) % speeds.size]
                controller.changeSpeed(next)
            }
            .padding(horizontal = if (showLabel) 8.dp else 7.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (showLabel) {
            Text(
                text = TimeFormat.speed(controller.speed),
                color = if (active) p.accent else p.primaryText,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
            )
        } else {
            VsIcon(VsRes.Speed, "倍速", size = 18.dp, tint = if (active) p.accent else p.primaryText)
        }
    }
}

@Composable
private fun PlayerSidePanel(
    panel: PlayerPanel,
    controller: PlayerController,
    width: Dp,
    onClose: () -> Unit,
    onImportSubtitle: () -> Unit,
) {
    val p = LocalPalette.current
    Column(
        Modifier
            .width(width)
            .fillMaxHeight()
            .vsGlass(RoundedCornerShape(22.dp), GlassStyle.Panel, elevation = 18.dp)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = panel.title,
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
        when (panel) {
            PlayerPanel.Playlist -> PlaylistPanelContent(controller)
            PlayerPanel.Tracks -> TracksPanelContent(controller, onImportSubtitle)
            PlayerPanel.Settings -> PlayerSettingsPanelContent(controller)
            PlayerPanel.None -> Unit
        }
    }
}

@Composable
private fun ColumnScope.PlaylistPanelContent(controller: PlayerController) {
    val p = LocalPalette.current
    val current = controller.current
    if (current != null && current.bucket.isNotBlank()) {
        Text(
            text = "${current.bucket} · ${controller.playlist.size} 个视频",
            color = p.secondaryText,
            fontSize = 11.5.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Spacer(Modifier.height(8.dp))
    }
    LazyColumn(
        Modifier.weight(1f),
        verticalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        itemsIndexed(controller.playlist, key = { _, item -> item.key }) { index, item ->
            val active = index == controller.currentIndex
            Row(
                Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (active) p.currentRowBg else Color.Transparent)
                    .then(
                        if (active) Modifier.border(1.dp, p.currentRowBorder, RoundedCornerShape(10.dp))
                        else Modifier
                    )
                    .tapClick {
                        controller.playIndex(index)
                        controller.closePanel()
                    }
                    .padding(horizontal = 10.dp, vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                if (active) {
                    Box(
                        Modifier
                            .width(3.dp)
                            .height(16.dp)
                            .clip(CircleShape)
                            .background(
                                Brush.verticalGradient(listOf(p.energyBlue, p.energyCyan))
                            )
                    )
                }
                Column(Modifier.weight(1f)) {
                    Text(
                        text = item.title.ifBlank { "视频" },
                        color = if (active) p.accent else p.primaryText,
                        fontSize = 12.5.sp,
                        fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                        maxLines = 2,
                        lineHeight = 16.sp,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (active && controller.durationMs > 0) {
                        Spacer(Modifier.height(3.dp))
                        Box(
                            Modifier
                                .fillMaxWidth()
                                .height(2.dp)
                                .clip(CircleShape)
                                .background(p.sliderTrack)
                        ) {
                            Box(
                                Modifier
                                    .fillMaxWidth(
                                        (controller.positionMs.toFloat() / controller.durationMs.toFloat())
                                            .coerceIn(0f, 1f)
                                    )
                                    .height(2.dp)
                                    .background(
                                        Brush.horizontalGradient(listOf(p.energyBlue, p.energyCyan))
                                    )
                            )
                        }
                    }
                }
                if (item.durationMs > 0) {
                    MonoTabularText(
                        text = TimeFormat.ms(item.durationMs),
                        color = p.secondaryText,
                        fontSize = 10,
                    )
                }
            }
        }
    }
}

@Composable
private fun ColumnScope.TracksPanelContent(
    controller: PlayerController,
    onImportSubtitle: () -> Unit,
) {
    val p = LocalPalette.current
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        SectionLabel("字幕")
        Spacer(Modifier.height(6.dp))
        TrackRow(
            label = "关闭",
            selected = controller.subtitlesOff,
            onClick = { controller.disableSubtitles() },
        )
        TrackRow(
            label = "自动",
            selected = !controller.subtitlesOff && controller.selectedSubtitleKey == null,
            onClick = { controller.autoSubtitles() },
        )
        for (track in controller.subtitleTracks) {
            TrackRow(
                label = track.label,
                selected = !controller.subtitlesOff && controller.selectedSubtitleKey == track.key,
                onClick = { controller.selectSubtitle(track) },
            )
        }
        Spacer(Modifier.height(6.dp))
        Row(
            Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(10.dp))
                .border(1.dp, p.surfaceBorder, RoundedCornerShape(10.dp))
                .tapClick(onImportSubtitle)
                .padding(horizontal = 10.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            VsIcon(VsRes.Add, null, size = 16.dp, tint = p.accent)
            Text("导入外挂字幕", color = p.primaryText, fontSize = 12.5.sp, fontWeight = FontWeight.Medium)
        }
        Spacer(Modifier.height(14.dp))

        SectionLabel("字幕字号")
        Spacer(Modifier.height(8.dp))
        SegmentedPills(
            options = listOf(0 to "小", 1 to "中", 2 to "大"),
            selected = controller.settings.subtitleSize,
            onSelect = { controller.settings.subtitleSize = it },
        )
        Spacer(Modifier.height(16.dp))
        Hairline()
        Spacer(Modifier.height(14.dp))

        SectionLabel("音轨")
        Spacer(Modifier.height(6.dp))
        if (controller.audioTracks.isEmpty()) {
            Text("暂无音轨信息", color = p.secondaryText, fontSize = 12.sp)
        } else {
            for (track in controller.audioTracks) {
                TrackRow(
                    label = track.label,
                    selected = controller.selectedAudioKey == track.key,
                    onClick = { controller.selectAudio(track) },
                )
            }
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun TrackRow(label: String, selected: Boolean, onClick: () -> Unit) {
    val p = LocalPalette.current
    Row(
        Modifier
            .fillMaxWidth()
            .padding(vertical = 2.dp)
            .clip(RoundedCornerShape(9.dp))
            .background(if (selected) p.energyContainer else Color.Transparent)
            .then(
                if (selected) Modifier.border(1.dp, p.energyContainerBorder, RoundedCornerShape(9.dp))
                else Modifier
            )
            .tapClick(onClick)
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = label,
            color = if (selected) p.accent else p.primaryText,
            fontSize = 12.5.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (selected) {
            VsIcon(VsRes.Check, null, size = 14.dp, tint = p.accent)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColumnScope.PlayerSettingsPanelContent(controller: PlayerController) {
    val p = LocalPalette.current
    val settings = controller.settings
    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
        SectionLabel("倍速")
        Spacer(Modifier.height(8.dp))
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            for (speed in listOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 2f, 3f)) {
                ChoiceChip(
                    label = TimeFormat.speed(speed),
                    selected = abs(controller.speed - speed) < 0.01f,
                    onClick = { controller.changeSpeed(speed) },
                )
            }
        }
        Spacer(Modifier.height(16.dp))
        Hairline()
        Spacer(Modifier.height(14.dp))

        SectionLabel("循环")
        Spacer(Modifier.height(8.dp))
        SegmentedPills(
            options = LoopMode.entries.map { it to it.label },
            selected = controller.loopMode,
            onSelect = { controller.changeLoopMode(it) },
        )
        Spacer(Modifier.height(16.dp))

        SectionLabel("画面")
        Spacer(Modifier.height(8.dp))
        SegmentedPills(
            options = ResizeMode.entries.map { it to it.label },
            selected = controller.resizeMode,
            onSelect = { controller.resizeMode = it },
        )
        Spacer(Modifier.height(10.dp))
        if (controller.isTransformed) {
            GlassPillButton(
                text = "重置画面",
                onClick = { controller.resetAllTransforms() },
                icon = VsRes.Refresh,
            )
        }
        Spacer(Modifier.height(16.dp))
        Hairline()
        Spacer(Modifier.height(14.dp))

        SectionLabel("播放")
        SettingsRow(
            title = "自动续播",
            trailing = {
                VsSwitch(checked = settings.autoResume, onCheckedChange = { settings.autoResume = it })
            },
        )
        SettingsRow(
            title = "播完自动下一集",
            trailing = {
                VsSwitch(
                    checked = settings.autoPlayNext,
                    onCheckedChange = {
                        settings.autoPlayNext = it
                        controller.refreshPlaybackSettings()
                    },
                )
            },
        )
        SettingsRow(
            title = "保持屏幕常亮",
            trailing = {
                VsSwitch(checked = settings.keepScreenOn, onCheckedChange = { settings.keepScreenOn = it })
            },
        )
        Spacer(Modifier.height(10.dp))
        Hairline()
        Spacer(Modifier.height(14.dp))

        SectionLabel("睡眠定时")
        Spacer(Modifier.height(8.dp))
        FlowRow(
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            for ((minutes, label) in listOf(
                0 to "关闭",
                15 to "15 分钟",
                30 to "30 分钟",
                60 to "60 分钟",
                -1 to "播完当前",
            )) {
                ChoiceChip(
                    label = label,
                    selected = controller.sleepSelectedMinutes == minutes,
                    onClick = { controller.setSleepTimer(minutes) },
                )
            }
        }
        if (controller.sleepRemainingMs > 0) {
            Spacer(Modifier.height(8.dp))
            MonoTabularText(
                text = "剩余 ${TimeFormat.ms(controller.sleepRemainingMs)}",
                color = p.accent,
                fontSize = 11,
            )
        }
        Spacer(Modifier.height(12.dp))
    }
}

@Composable
private fun ChoiceChip(label: String, selected: Boolean, onClick: () -> Unit) {
    val p = LocalPalette.current
    Box(
        Modifier
            .clip(CircleShape)
            .background(if (selected) p.energyContainer else p.pillBg)
            .border(1.dp, if (selected) p.energyContainerBorder else p.surfaceBorder, CircleShape)
            .tapClick(onClick)
            .padding(horizontal = 12.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = if (selected) p.accent else p.primaryText,
            fontSize = 12.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
        )
    }
}

private fun readInitialBrightness(context: Context, window: android.view.Window?): Float {
    val attr = window?.attributes?.screenBrightness ?: -1f
    if (attr >= 0f) return attr.coerceIn(0.01f, 1f)
    return try {
        val value = AndroidSettings.System.getInt(
            context.contentResolver,
            AndroidSettings.System.SCREEN_BRIGHTNESS,
            128
        )
        (value / 255f).coerceIn(0.01f, 1f)
    } catch (_: Exception) {
        0.5f
    }
}

private fun Context.findActivityCompat(): android.app.Activity? {
    var ctx: Context = this
    while (ctx is android.content.ContextWrapper) {
        if (ctx is android.app.Activity) return ctx
        ctx = ctx.baseContext
    }
    return null
}
