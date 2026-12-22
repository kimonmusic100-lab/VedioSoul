package app.vediosoul

import android.Manifest
import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.Rational
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.core.content.ContextCompat
import app.vediosoul.data.HistoryItem
import app.vediosoul.data.VideoItem
import app.vediosoul.player.PlayerSession
import app.vediosoul.player.PluginPlayback
import app.vediosoul.plugins.InstalledPlugin
import app.vediosoul.plugins.PluginResolvedPlayback
import app.vediosoul.plugins.PluginVideoItem
import app.vediosoul.ui.screens.ChannelScreen
import app.vediosoul.ui.screens.HomeScreen
import app.vediosoul.ui.screens.PlayerScreen
import app.vediosoul.ui.theme.VedioSoulTheme
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private var pendingUri by mutableStateOf<Uri?>(null)
    private var inPip by mutableStateOf(false)

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        handleIntent(intent)
        setContent {
            val app = application as VedioSoulApp
            VedioSoulTheme(app.settings.themeMode) {
                AppRoot(
                    pendingUri = pendingUri,
                    isInPip = inPip,
                    onPendingHandled = { pendingUri = null },
                    onEnterPip = { aspect -> enterPip(aspect) },
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
            }
            else -> null
        }
        if (uri == null) return
        try {
            contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } catch (_: Exception) {
        }
        pendingUri = uri
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        inPip = isInPictureInPictureMode
    }

    private fun enterPip(aspect: Float) {
        try {
            val ratio = aspect.coerceIn(0.42f, 2.39f)
            val params = PictureInPictureParams.Builder()
                .setAspectRatio(Rational(1000, (1000 / ratio).toInt().coerceAtLeast(1)))
                .build()
            enterPictureInPictureMode(params)
        } catch (_: Exception) {
        }
    }
}

@Composable
private fun AppRoot(
    pendingUri: Uri?,
    isInPip: Boolean,
    onPendingHandled: () -> Unit,
    onEnterPip: (Float) -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as VedioSoulApp
    val scope = rememberCoroutineScope()
    var session by remember { mutableStateOf<PlayerSession?>(null) }
    var channelPluginId by remember { mutableStateOf<String?>(null) }

    val permissionLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions()
    ) { _ ->
        scope.launch { app.library.refresh() }
    }

    LaunchedEffect(Unit) {
        val required = requiredPermissions()
        val missing = required.filter {
            ContextCompat.checkSelfPermission(context, it) != PackageManager.PERMISSION_GRANTED
        }
        if (missing.isNotEmpty()) {
            permissionLauncher.launch(missing.toTypedArray())
        }
        scope.launch { app.library.refresh() }
    }

    val openVideosLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenMultipleDocuments()
    ) { uris ->
        if (uris.isNotEmpty()) {
            uris.forEach { uri ->
                try {
                    context.contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                } catch (_: Exception) {
                }
            }
            scope.launch {
                val items = app.library.importUris(uris)
                if (items.isNotEmpty()) {
                    session = PlayerSession(items, 0)
                }
            }
        }
    }

    val openFolderLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocumentTree()
    ) { uri ->
        if (uri != null) {
            try {
                context.contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            } catch (_: Exception) {
            }
            app.settings.addFolder(uri)
            scope.launch { app.library.refresh() }
        }
    }

    fun playVideo(video: VideoItem) {
        scope.launch {
            val list = app.library.playlistFor(video).ifEmpty { listOf(video) }
            val index = list.indexOfFirst { it.key == video.key }.coerceAtLeast(0)
            session = PlayerSession(list, index)
        }
    }

    fun playHistory(item: HistoryItem) {
        scope.launch {
            val video = app.library.videos.firstOrNull { it.key == item.uri }
                ?: VideoItem(
                    uri = Uri.parse(item.uri),
                    title = item.title,
                    bucket = item.bucket,
                    durationMs = item.durationMs,
                )
            val list = app.library.playlistFor(video).ifEmpty { listOf(video) }
            val index = list.indexOfFirst { it.key == video.key }.coerceAtLeast(0)
            session = PlayerSession(list, index)
        }
    }

    fun openPluginPlayback(
        plugin: InstalledPlugin,
        video: PluginVideoItem,
        resolved: PluginResolvedPlayback,
        uri: Uri,
        startMs: Long,
    ) {
        val pluginName = plugin.manifest.effectiveBrand.displayName
        val title = resolved.title?.takeIf { it.isNotBlank() }
            ?: video.title.takeIf { it.isNotBlank() }
            ?: pluginName
        val item = VideoItem(uri = uri, title = title, bucket = pluginName)
        val canonical = video.canonicalURL.takeIf { it.isNotBlank() }
            ?: video.id.takeIf { it.startsWith("http://") || it.startsWith("https://") }
            ?: ""
        session = PlayerSession(
            videos = listOf(item),
            startIndex = 0,
            pluginPlayback = PluginPlayback(
                pluginId = plugin.id,
                pluginName = pluginName,
                video = video,
                canonicalURL = canonical,
                playback = resolved,
                startPositionMs = startMs,
            ),
        )
    }

    LaunchedEffect(pendingUri) {
        val uri = pendingUri ?: return@LaunchedEffect
        onPendingHandled()
        val item = app.library.describeUri(uri)
        channelPluginId = null
        session = PlayerSession(listOf(item), 0)
    }

    Box(Modifier.fillMaxSize()) {
        val active = session
        if (active != null) {
            PlayerScreen(
                session = active,
                isInPip = isInPip,
                onBack = { session = null },
                onEnterPip = onEnterPip,
                backLabel = if (channelPluginId != null) {
                    active.pluginPlayback?.pluginName ?: "首页"
                } else "首页",
            )
        } else if (channelPluginId != null) {
            ChannelScreen(
                pluginId = channelPluginId!!,
                onBack = { channelPluginId = null },
                onPlayPluginPlayback = { plugin, video, resolved, uri, startMs ->
                    openPluginPlayback(plugin, video, resolved, uri, startMs)
                },
            )
        } else {
            HomeScreen(
                onOpenVideos = { openVideosLauncher.launch(arrayOf("video/*")) },
                onOpenFolder = { openFolderLauncher.launch(null) },
                onPlayVideo = { playVideo(it) },
                onPlayHistory = { playHistory(it) },
                onOpenChannel = { id -> channelPluginId = id },
                onPlayPluginPlayback = { plugin, video, resolved, uri, startMs ->
                    openPluginPlayback(plugin, video, resolved, uri, startMs)
                },
            )
        }
    }
}

private fun requiredPermissions(): List<String> {
    return when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> listOf(
            Manifest.permission.READ_MEDIA_VIDEO,
            Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED,
        )
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU -> listOf(
            Manifest.permission.READ_MEDIA_VIDEO,
        )
        else -> listOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }
}
