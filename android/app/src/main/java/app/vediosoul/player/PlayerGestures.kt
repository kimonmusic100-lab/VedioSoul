package app.vediosoul.player

import android.os.SystemClock
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.pointerInput
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.max

private enum class GestureMode { Undecided, Seek, Brightness, Volume, Pan, Zoom }

@Composable
fun Modifier.playerGestures(
    controller: PlayerController,
    enabled: Boolean,
    doubleTapSeconds: Int,
    currentBrightness: () -> Float,
    onChangeBrightness: (Float) -> Unit,
    onSeekPreview: (Long?) -> Unit,
): Modifier {
    val scope = rememberCoroutineScope()
    return this.pointerInput(controller, enabled, doubleTapSeconds) {
        if (!enabled) {
            awaitEachGesture {
                awaitFirstDown(requireUnconsumed = false)
                while (true) {
                    val event = awaitPointerEvent()
                    if (event.changes.none { it.pressed }) break
                }
                controller.toggleControls()
            }
            return@pointerInput
        }

        var lastTapTime = 0L
        var lastTapPos = Offset.Zero
        var tapGeneration = 0

        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false)
            val startPos = down.position
            val w = size.width.toFloat().coerceAtLeast(1f)
            val h = size.height.toFloat().coerceAtLeast(1f)
            val touchSlop = viewConfiguration.touchSlop
            val duration = if (controller.durationMs > 0) {
                controller.durationMs
            } else {
                controller.player.duration.takeIf { it > 0L } ?: 0L
            }

            var mode = GestureMode.Undecided
            var upPos = startPos
            var lastPos = startPos
            var seekStart = controller.positionMs
            var preview = seekStart
            var volStart = controller.player.volume
            var brightStart = currentBrightness()
            val seekSpan = if (duration > 0L) {
                max(duration * 0.25, 60_000.0).coerceAtMost(duration.toDouble()).toFloat()
            } else {
                0f
            }

            while (true) {
                val event = awaitPointerEvent()
                val pressed = event.changes.filter { it.pressed }
                if (pressed.isEmpty()) {
                    upPos = event.changes.firstOrNull()?.position ?: lastPos
                    break
                }

                if (pressed.size >= 2) {
                    if (mode != GestureMode.Zoom) {
                        mode = GestureMode.Zoom
                        onSeekPreview(null)
                    }
                    val zoomChange = event.calculateZoom()
                    val panChange = event.calculatePan()
                    if (zoomChange != 1f) {
                        controller.changeZoom(controller.zoom * zoomChange)
                    }
                    if (controller.zoom > 1.005f) {
                        controller.panBy(panChange.x, panChange.y)
                    }
                    event.changes.forEach { it.consume() }
                    continue
                }

                val primary = pressed.first()
                val delta = primary.position - startPos
                if (mode == GestureMode.Undecided && delta.getDistance() > touchSlop) {
                    mode = when {
                        controller.zoom > 1.005f -> GestureMode.Pan
                        abs(delta.x) > abs(delta.y) -> {
                            seekStart = controller.positionMs
                            preview = seekStart
                            GestureMode.Seek
                        }
                        startPos.x < w / 2f -> {
                            brightStart = currentBrightness()
                            GestureMode.Brightness
                        }
                        else -> {
                            volStart = controller.player.volume
                            GestureMode.Volume
                        }
                    }
                }

                when (mode) {
                    GestureMode.Seek -> {
                        if (duration > 0L) {
                            val offset = (delta.x / w) * seekSpan
                            preview = (seekStart + offset.toLong()).coerceIn(0L, duration)
                            onSeekPreview(preview)
                        }
                        primary.consume()
                    }
                    GestureMode.Brightness -> {
                        val dy = startPos.y - primary.position.y
                        val value = (brightStart + dy / (h * 0.6f)).coerceIn(0.01f, 1f)
                        onChangeBrightness(value)
                        controller.showOsd("亮度 ${(value * 100).toInt()}%")
                        primary.consume()
                    }
                    GestureMode.Volume -> {
                        val dy = startPos.y - primary.position.y
                        val value = (volStart + dy / (h * 0.6f)).coerceIn(0f, 1f)
                        controller.player.volume = value
                        controller.showOsd("音量 ${(value * 100).toInt()}%")
                        primary.consume()
                    }
                    GestureMode.Pan -> {
                        controller.panBy(primary.position.x - lastPos.x, primary.position.y - lastPos.y)
                        primary.consume()
                    }
                    GestureMode.Zoom -> Unit
                    GestureMode.Undecided -> Unit
                }
                lastPos = primary.position
            }

            when (mode) {
                GestureMode.Seek -> {
                    if (duration > 0L) controller.seekTo(preview)
                    onSeekPreview(null)
                    controller.interact()
                }
                GestureMode.Brightness, GestureMode.Volume, GestureMode.Pan, GestureMode.Zoom -> {
                    controller.interact()
                }
                GestureMode.Undecided -> {
                    val now = SystemClock.uptimeMillis()
                    val isDouble = now - lastTapTime < 320L &&
                        (upPos - lastTapPos).getDistance() < 180f
                    if (isDouble) {
                        lastTapTime = 0L
                        tapGeneration += 1
                        when {
                            upPos.x < w * 0.35f -> controller.seekRelative(-doubleTapSeconds * 1000L)
                            upPos.x > w * 0.65f -> controller.seekRelative(doubleTapSeconds * 1000L)
                            else -> controller.togglePlayPause()
                        }
                    } else {
                        lastTapTime = now
                        lastTapPos = upPos
                        tapGeneration += 1
                        val generation = tapGeneration
                        scope.launch {
                            delay(280)
                            if (generation == tapGeneration) {
                                controller.toggleControls()
                            }
                        }
                    }
                }
            }
        }
    }
}
