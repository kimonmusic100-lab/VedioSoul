package app.vediosoul.player

import android.content.Context
import android.net.Uri
import android.os.SystemClock
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.TrackGroup
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.trackselection.DefaultTrackSelector
import app.vediosoul.data.HistoryStore
import app.vediosoul.data.SettingsStore
import app.vediosoul.data.VideoItem
import app.vediosoul.plugins.PluginManager
import app.vediosoul.plugins.PluginResolvedPlayback
import app.vediosoul.plugins.PluginVideoItem
import app.vediosoul.util.TimeFormat
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory

data class PluginPlayback(
    val pluginId: String,
    val pluginName: String,
    val video: PluginVideoItem?,
    val canonicalURL: String,
    val playback: PluginResolvedPlayback,
    val startPositionMs: Long = 0L,
)

data class PlayerSession(
    val videos: List<VideoItem>,
    val startIndex: Int,
    val pluginPlayback: PluginPlayback? = null,
)

enum class ResizeMode(val label: String) {
    Fit("适应"),
    Fill("填充"),
    Zoom("裁剪"),
}

enum class LoopMode(val label: String) {
    None("不循环"),
    One("单集循环"),
    All("列表循环"),
}

enum class PlayerPanel(val title: String) {
    None(""),
    Playlist("播放列表"),
    Tracks("字幕与音轨"),
    Settings("播放设置"),
}

data class TrackChoice(
    val key: String,
    val label: String,
    val group: TrackGroup,
    val trackIndex: Int,
    val type: Int,
)

@UnstableApi
class PlayerController(
    private val context: Context,
    session: PlayerSession,
    val settings: SettingsStore,
    private val history: HistoryStore,
    private val pluginManager: PluginManager? = null,
) {
    private val pluginPlayback: PluginPlayback? = session.pluginPlayback
    private val trackSelector = DefaultTrackSelector(context)
    private val httpDataSourceFactory: DefaultHttpDataSource.Factory = DefaultHttpDataSource.Factory()
        .setUserAgent(session.pluginPlayback?.playback?.userAgent ?: "VedioSoul/0.2.0")
        .setAllowCrossProtocolRedirects(true)
        .apply {
            session.pluginPlayback?.playback?.referrer?.takeIf { it.isNotBlank() }?.let { ref ->
                setDefaultRequestProperties(mapOf("Referer" to ref))
            }
        }
    val player: ExoPlayer = ExoPlayer.Builder(context)
        .setTrackSelector(trackSelector)
        .setMediaSourceFactory(DefaultMediaSourceFactory(httpDataSourceFactory))
        .build()

    val playlist = mutableStateListOf<VideoItem>().apply { addAll(session.videos) }

    var currentIndex by mutableIntStateOf(session.startIndex)
        private set
    var isPlaying by mutableStateOf(false)
        private set
    var isBuffering by mutableStateOf(true)
        private set
    var positionMs by mutableLongStateOf(0L)
        private set
    var durationMs by mutableLongStateOf(0L)
        private set
    var bufferedMs by mutableLongStateOf(0L)
        private set
    var videoWidth by mutableIntStateOf(0)
        private set
    var videoHeight by mutableIntStateOf(0)
        private set

    var speed by mutableFloatStateOf(1f)
        private set
    var rotation by mutableIntStateOf(0)
        private set
    var zoom by mutableFloatStateOf(1f)
        private set
    var panX by mutableFloatStateOf(0f)
        private set
    var panY by mutableFloatStateOf(0f)
        private set
    var resizeMode by mutableStateOf(ResizeMode.Fit)
    var loopMode by mutableStateOf(LoopMode.None)
        private set

    var controlsVisible by mutableStateOf(true)
    var activePanel by mutableStateOf(PlayerPanel.None)
        private set

    var osd by mutableStateOf<String?>(null)
        private set
    private var osdUntil = 0L

    var audioTracks by mutableStateOf<List<TrackChoice>>(emptyList())
        private set
    var subtitleTracks by mutableStateOf<List<TrackChoice>>(emptyList())
        private set
    var selectedAudioKey by mutableStateOf<String?>(null)
        private set
    var selectedSubtitleKey by mutableStateOf<String?>(null)
        private set
    var subtitlesOff by mutableStateOf(false)
        private set

    var sleepRemainingMs by mutableLongStateOf(0L)
        private set
    var sleepAfterCurrent by mutableStateOf(false)
        private set
    var sleepSelectedMinutes by mutableIntStateOf(0)
        private set

    var playerError by mutableStateOf<String?>(null)
        private set

    private val externalSubtitles = HashMap<String, MutableList<Uri>>()
    private var pendingSelectLastSubtitle = false
    private var lastInteractionAt = SystemClock.elapsedRealtime()
    private var lastSaveAt = 0L
    private var sleepDeadlineMs = 0L
    private var released = false

    val current: VideoItem? get() = playlist.getOrNull(currentIndex)
    val hasNext: Boolean get() = currentIndex + 1 < playlist.size
    val hasPrevious: Boolean get() = currentIndex > 0 || positionMs > 3000L
    val isTransformed: Boolean get() = rotation != 0 || zoom > 1.005f || panX != 0f || panY != 0f

    init {
        player.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(C.USAGE_MEDIA)
                .setContentType(C.AUDIO_CONTENT_TYPE_MOVIE)
                .build(),
            true
        )
        player.addListener(object : Player.Listener {
            override fun onIsPlayingChanged(playing: Boolean) {
                isPlaying = playing
            }

            override fun onPlaybackStateChanged(state: Int) {
                isBuffering = state == Player.STATE_BUFFERING
                if (state == Player.STATE_READY) {
                    val d = player.duration
                    if (d != C.TIME_UNSET && d > 0) durationMs = d
                }
                if (state == Player.STATE_ENDED) {
                    if (sleepAfterCurrent) {
                        sleepAfterCurrent = false
                        sleepSelectedMinutes = 0
                        showOsd("睡眠定时结束")
                    }
                    if (loopMode == LoopMode.None && !settings.autoPlayNext) {
                        controlsVisible = true
                        lastInteractionAt = SystemClock.elapsedRealtime()
                    }
                }
            }

            override fun onTracksChanged(tracks: Tracks) {
                syncTracks(tracks)
            }

            override fun onVideoSizeChanged(videoSize: VideoSize) {
                videoWidth = (videoSize.width * videoSize.pixelWidthHeightRatio).toInt()
                videoHeight = videoSize.height
            }

            override fun onMediaItemTransition(mediaItem: MediaItem?, reason: Int) {
                val newIndex = player.currentMediaItemIndex
                val changed = newIndex != currentIndex
                currentIndex = newIndex.coerceIn(0, (playlist.size - 1).coerceAtLeast(0))
                if (changed) {
                    rotation = 0
                    zoom = 1f
                    panX = 0f
                    panY = 0f
                    durationMs = 0L
                    positionMs = 0L
                }
                if (sleepAfterCurrent && (reason == Player.MEDIA_ITEM_TRANSITION_REASON_AUTO ||
                        reason == Player.MEDIA_ITEM_TRANSITION_REASON_REPEAT)
                ) {
                    player.pause()
                    sleepAfterCurrent = false
                    sleepSelectedMinutes = 0
                    showOsd("睡眠定时结束")
                }
            }

            override fun onPlayerError(error: PlaybackException) {
                playerError = "无法播放该视频"
                showOsd("无法播放该视频")
            }
        })

        val items = playlist.map { buildMediaItem(it) }
        val startPos = if (pluginPlayback != null) {
            pluginPlayback.startPositionMs
        } else {
            this@PlayerController.current?.let { video ->
                if (settings.autoResume) history.resumePosition(video.key) else 0L
            } ?: 0L
        }
        if (items.isNotEmpty()) {
            player.setMediaItems(items, session.startIndex.coerceIn(0, items.size - 1), startPos)
            player.prepare()
            player.playWhenReady = true
        }
        applySpeed()
        applyRepeat()
    }

    private fun buildMediaItem(video: VideoItem): MediaItem {
        val builder = MediaItem.Builder()
            .setUri(video.uri)
            .setMediaId(video.key)
            .setMediaMetadata(
                MediaMetadata.Builder()
                    .setTitle(video.title)
                    .setArtist(video.bucket)
                    .build()
            )
        val uriText = video.uri.toString().lowercase()
        if (uriText.contains(".m3u8")) {
            builder.setMimeType(MimeTypes.APPLICATION_M3U8)
        }
        val subs = externalSubtitles[video.key].orEmpty()
        if (subs.isNotEmpty()) {
            builder.setSubtitleConfigurations(subs.map { uri ->
                MediaItem.SubtitleConfiguration.Builder(uri)
                    .setMimeType(mimeForSubtitle(uri))
                    .setLanguage("und")
                    .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
                    .build()
            })
        }
        return builder.build()
    }

    private fun mimeForSubtitle(uri: Uri): String {
        val name = (uri.lastPathSegment ?: "").lowercase()
        return when {
            name.endsWith(".vtt") -> MimeTypes.TEXT_VTT
            name.endsWith(".ass") || name.endsWith(".ssa") -> "text/x-ssa"
            name.endsWith(".ttml") || name.endsWith(".xml") -> MimeTypes.APPLICATION_TTML
            else -> MimeTypes.APPLICATION_SUBRIP
        }
    }

    private fun syncTracks(tracks: Tracks) {
        val audio = ArrayList<TrackChoice>()
        val subs = ArrayList<TrackChoice>()
        var selectedAudio: String? = null
        var selectedSub: String? = null
        var audioCounter = 0
        var subCounter = 0
        for (group in tracks.groups) {
            when (group.type) {
                C.TRACK_TYPE_AUDIO -> {
                    for (i in 0 until group.length) {
                        val format = group.getTrackFormat(i)
                        val key = "a:${System.identityHashCode(group.mediaTrackGroup)}:$i"
                        val label = audioLabel(format, audioCounter)
                        audioCounter++
                        audio.add(TrackChoice(key, label, group.mediaTrackGroup, i, C.TRACK_TYPE_AUDIO))
                        if (group.isTrackSelected(i)) selectedAudio = key
                    }
                }
                C.TRACK_TYPE_TEXT -> {
                    for (i in 0 until group.length) {
                        val format = group.getTrackFormat(i)
                        val key = "t:${System.identityHashCode(group.mediaTrackGroup)}:$i"
                        val label = subtitleLabel(format, subCounter)
                        subCounter++
                        subs.add(TrackChoice(key, label, group.mediaTrackGroup, i, C.TRACK_TYPE_TEXT))
                        if (group.isTrackSelected(i)) selectedSub = key
                    }
                }
            }
        }
        audioTracks = audio
        subtitleTracks = subs
        selectedAudioKey = selectedAudio
        selectedSubtitleKey = selectedSub
        if (selectedSub != null) subtitlesOff = false
        if (pendingSelectLastSubtitle && subs.isNotEmpty()) {
            pendingSelectLastSubtitle = false
            selectSubtitle(subs.last())
        }
    }

    private fun audioLabel(format: androidx.media3.common.Format, index: Int): String {
        val base = format.label?.takeIf { it.isNotBlank() }
            ?: languageName(format.language)
            ?: "音轨 ${index + 1}"
        val channels = when (format.channelCount) {
            1 -> "单声道"
            2 -> "立体声"
            6 -> "5.1"
            8 -> "7.1"
            else -> null
        }
        return if (channels != null) "$base · $channels" else base
    }

    private fun subtitleLabel(format: androidx.media3.common.Format, index: Int): String {
        val base = format.label?.takeIf { it.isNotBlank() }
            ?: languageName(format.language)
            ?: "字幕 ${index + 1}"
        val mime = format.sampleMimeType ?: ""
        val suffix = when {
            mime.contains("ssa", true) -> "ASS"
            mime.contains("vtt", true) -> "VTT"
            mime.contains("subrip", true) -> "SRT"
            else -> null
        }
        return if (suffix != null) "$base · $suffix" else base
    }

    private fun languageName(language: String?): String? {
        return when (language?.lowercase()?.substringBefore('-')) {
            "zh", "chi", "zho" -> "中文"
            "en", "eng" -> "English"
            "ja", "jpn" -> "日本語"
            "ko", "kor" -> "한국어"
            "fr", "fra", "fre" -> "Français"
            "de", "deu", "ger" -> "Deutsch"
            "es", "spa" -> "Español"
            else -> language?.takeIf { it.isNotBlank() && it != "und" }
        }
    }

    // ---- Playback controls ----

    fun togglePlayPause() {
        interact()
        if (player.playbackState == Player.STATE_ENDED) {
            player.seekTo(currentIndex, 0L)
            player.play()
            return
        }
        if (player.isPlaying) player.pause() else player.play()
    }

    fun play() {
        interact()
        if (player.playbackState == Player.STATE_ENDED) {
            player.seekTo(currentIndex, 0L)
        }
        player.play()
    }

    fun pause() {
        player.pause()
    }

    fun pauseForBackground() {
        if (released) return
        saveProgress(player.currentPosition)
        player.pause()
    }

    fun playIndex(index: Int) {
        if (index !in playlist.indices) return
        val item = playlist[index]
        val resume = if (settings.autoResume) history.resumePosition(item.key) else 0L
        player.seekTo(index, resume)
        player.playWhenReady = true
        interact()
    }

    fun playNext() {
        if (hasNext) {
            playIndex(currentIndex + 1)
        } else if (loopMode == LoopMode.All && playlist.isNotEmpty()) {
            playIndex(0)
        } else {
            showOsd("已是最后一个视频")
        }
    }

    fun playPrevious() {
        if (player.currentPosition > 3000L) {
            player.seekTo(0L)
            positionMs = 0L
            interact()
            return
        }
        if (currentIndex > 0) playIndex(currentIndex - 1)
        else if (loopMode == LoopMode.All && playlist.isNotEmpty()) playIndex(playlist.size - 1)
        else player.seekTo(0L)
    }

    fun seekTo(ms: Long) {
        val target = ms.coerceIn(0L, if (durationMs > 0) durationMs else Long.MAX_VALUE)
        player.seekTo(target)
        positionMs = target
        interact()
    }

    fun seekRelative(deltaMs: Long) {
        val dur = if (durationMs > 0) durationMs else player.duration.coerceAtLeast(0L)
        val target = (player.currentPosition + deltaMs).coerceIn(0L, dur.coerceAtLeast(0L))
        player.seekTo(target)
        positionMs = target
        val secs = kotlin.math.abs(deltaMs) / 1000
        showOsd(if (deltaMs >= 0) "快进 ${secs} 秒" else "后退 ${secs} 秒")
        interact()
    }

    fun changeSpeed(value: Float) {
        speed = value
        applySpeed()
        showOsd("倍速 ${TimeFormat.speed(value)}")
        interact()
    }

    private fun applySpeed() {
        player.setPlaybackSpeed(speed)
    }

    fun cycleLoopMode() {
        loopMode = when (loopMode) {
            LoopMode.None -> LoopMode.One
            LoopMode.One -> LoopMode.All
            LoopMode.All -> LoopMode.None
        }
        applyRepeat()
        showOsd("循环：${loopMode.label}")
        interact()
    }

    fun changeLoopMode(mode: LoopMode) {
        loopMode = mode
        applyRepeat()
        interact()
    }

    private fun applyRepeat() {
        player.repeatMode = when (loopMode) {
            LoopMode.None -> Player.REPEAT_MODE_OFF
            LoopMode.One -> Player.REPEAT_MODE_ONE
            LoopMode.All -> Player.REPEAT_MODE_ALL
        }
        player.pauseAtEndOfMediaItems = !settings.autoPlayNext && loopMode == LoopMode.None
    }

    fun refreshPlaybackSettings() {
        applyRepeat()
    }

    // ---- Video transforms ----

    fun rotateClockwise() {
        rotation = (rotation + 90) % 360
        showOsd("画面旋转 $rotation°")
        interact()
    }

    fun resetZoomPan() {
        zoom = 1f
        panX = 0f
        panY = 0f
        showOsd("已恢复原始缩放")
        interact()
    }

    fun resetAllTransforms() {
        rotation = 0
        zoom = 1f
        panX = 0f
        panY = 0f
        interact()
    }

    fun changeZoom(newZoom: Float) {
        zoom = newZoom.coerceIn(1f, 4f)
        if (zoom <= 1.0001f) {
            panX = 0f
            panY = 0f
        }
        interact()
    }

    fun panBy(dx: Float, dy: Float) {
        if (zoom <= 1.005f) return
        val limitX = 900f * (zoom - 1f) + 80f
        val limitY = 600f * (zoom - 1f) + 80f
        panX = (panX + dx).coerceIn(-limitX, limitX)
        panY = (panY + dy).coerceIn(-limitY, limitY)
        interact()
    }

    fun cycleResizeMode() {
        resizeMode = when (resizeMode) {
            ResizeMode.Fit -> ResizeMode.Fill
            ResizeMode.Fill -> ResizeMode.Zoom
            ResizeMode.Zoom -> ResizeMode.Fit
        }
        showOsd("画面：${resizeMode.label}")
        interact()
    }

    // ---- Tracks & subtitles ----

    fun selectAudio(choice: TrackChoice) {
        trackSelector.setParameters(
            trackSelector.buildUponParameters()
                .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, false)
                .clearOverridesOfType(C.TRACK_TYPE_AUDIO)
                .setOverrideForType(TrackSelectionOverride(choice.group, choice.trackIndex))
        )
        selectedAudioKey = choice.key
        showOsd("音轨：${choice.label}")
        interact()
    }

    fun selectSubtitle(choice: TrackChoice) {
        trackSelector.setParameters(
            trackSelector.buildUponParameters()
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                .setOverrideForType(TrackSelectionOverride(choice.group, choice.trackIndex))
        )
        selectedSubtitleKey = choice.key
        subtitlesOff = false
        showOsd("字幕：${choice.label}")
        interact()
    }

    fun disableSubtitles() {
        trackSelector.setParameters(
            trackSelector.buildUponParameters()
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
        )
        subtitlesOff = true
        selectedSubtitleKey = null
        showOsd("字幕已关闭")
        interact()
    }

    fun autoSubtitles() {
        trackSelector.setParameters(
            trackSelector.buildUponParameters()
                .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                .clearOverridesOfType(C.TRACK_TYPE_TEXT)
        )
        subtitlesOff = false
        interact()
    }

    fun addExternalSubtitle(uri: Uri) {
        val video = current ?: return
        val list = externalSubtitles.getOrPut(video.key) { ArrayList() }
        if (list.none { it == uri }) list.add(uri)
        val pos = player.currentPosition
        val wasPlaying = player.playWhenReady
        pendingSelectLastSubtitle = true
        player.replaceMediaItem(currentIndex, buildMediaItem(video))
        player.prepare()
        player.seekTo(pos)
        player.playWhenReady = wasPlaying
        showOsd("已载入外挂字幕")
        interact()
    }

    // ---- Panels, OSD, sleep timer ----

    fun interact() {
        controlsVisible = true
        lastInteractionAt = SystemClock.elapsedRealtime()
    }

    fun toggleControls() {
        controlsVisible = !controlsVisible
        lastInteractionAt = SystemClock.elapsedRealtime()
    }

    fun openPanel(panel: PlayerPanel) {
        activePanel = panel
        interact()
    }

    fun togglePanel(panel: PlayerPanel) {
        activePanel = if (activePanel == panel) PlayerPanel.None else panel
        interact()
    }

    fun closePanel() {
        activePanel = PlayerPanel.None
        lastInteractionAt = SystemClock.elapsedRealtime()
    }

    fun showOsd(message: String) {
        osd = message
        osdUntil = SystemClock.elapsedRealtime() + 1500L
    }

    fun setSleepTimer(minutes: Int) {
        sleepSelectedMinutes = minutes
        sleepAfterCurrent = minutes < 0
        if (minutes > 0) {
            sleepDeadlineMs = SystemClock.elapsedRealtime() + minutes * 60_000L
            sleepRemainingMs = minutes * 60_000L
            showOsd("睡眠定时 $minutes 分钟")
        } else {
            sleepDeadlineMs = 0L
            sleepRemainingMs = 0L
            if (minutes < 0) showOsd("播完当前视频后停止")
        }
        interact()
    }

    fun tick() {
        if (released) return
        val now = SystemClock.elapsedRealtime()
        val dur = player.duration
        if (dur != C.TIME_UNSET && dur > 0) durationMs = dur
        positionMs = player.currentPosition.coerceAtLeast(0L)
        bufferedMs = player.bufferedPosition.coerceAtLeast(0L)
        isPlaying = player.isPlaying
        if (now > osdUntil && osd != null) osd = null

        if (positionMs > 0 && now - lastSaveAt >= 1000L) {
            lastSaveAt = now
            saveProgress(positionMs)
        }
        if (sleepDeadlineMs > 0L) {
            val remaining = sleepDeadlineMs - now
            if (remaining <= 0L) {
                sleepDeadlineMs = 0L
                sleepRemainingMs = 0L
                sleepSelectedMinutes = 0
                player.pause()
                controlsVisible = true
                showOsd("睡眠定时结束")
            } else if (sleepRemainingMs / 1000 != remaining / 1000) {
                sleepRemainingMs = remaining
            }
        }
        if (isPlaying && activePanel == PlayerPanel.None && controlsVisible &&
            now - lastInteractionAt > 3800L
        ) {
            controlsVisible = false
        }
    }

    private fun saveProgress(position: Long) {
        val dur = if (durationMs > 0) durationMs else player.duration.coerceAtLeast(0L)
        val pb = pluginPlayback
        if (pb != null) {
            if (dur > 0 && position > 0) {
                pluginManager?.recordPluginPlayback(
                    pluginId = pb.pluginId,
                    video = pb.video,
                    fallbackTitle = pb.video?.title ?: pb.canonicalURL,
                    canonicalURL = pb.canonicalURL,
                    positionSec = position.coerceAtMost(dur) / 1000.0,
                    durationSec = dur / 1000.0,
                )
            }
            return
        }
        val video = current ?: return
        if (dur > 0 && position > 0) {
            history.upsert(video.key, video.title, dur, position.coerceAtMost(dur), video.bucket)
        }
    }

    fun release() {
        if (released) return
        released = true
        try {
            saveProgress(player.currentPosition)
        } catch (_: Exception) {
        }
        player.release()
    }
}
