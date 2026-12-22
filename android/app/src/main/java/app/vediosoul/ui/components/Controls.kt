package app.vediosoul.ui.components

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.vediosoul.ui.theme.GlassStyle
import app.vediosoul.ui.theme.LocalPalette
import app.vediosoul.ui.theme.vsGlass

@Composable
fun Modifier.tapClick(onClick: () -> Unit): Modifier {
    val interaction = remember { MutableInteractionSource() }
    return clickable(interactionSource = interaction, indication = null, onClick = onClick)
}

@Composable
fun Modifier.pressScale(interactionSource: MutableInteractionSource, pressedScale: Float = 0.94f): Modifier {
    val pressed by interactionSource.collectIsPressedAsState()
    val scale by animateFloatAsState(if (pressed) pressedScale else 1f, tween(90), label = "pressScale")
    return this.graphicsLayer {
        scaleX = scale
        scaleY = scale
    }
}

@Composable
fun GlassIconButton(
    icon: Int,
    contentDescription: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 40.dp,
    iconSize: Dp = 20.dp,
    active: Boolean = false,
    filled: Boolean = true,
    primary: Boolean = false,
    enabled: Boolean = true,
    tint: Color? = null,
) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val bg = when {
        primary -> p.primaryActionFill
        active -> p.energyContainer
        filled -> p.pillBg
        else -> Color.Transparent
    }
    val fg = tint ?: when {
        !enabled -> p.mutedIcon
        primary -> p.primaryActionInk
        active -> p.accent
        else -> p.primaryText
    }
    var boxModifier = modifier
        .pressScale(interaction)
        .size(size)
        .clip(CircleShape)
        .background(bg)
    if (active && filled && !primary) {
        boxModifier = boxModifier.border(1.dp, p.energyContainerBorder, CircleShape)
    }
    boxModifier = boxModifier.clickable(
        interactionSource = interaction,
        indication = null,
        enabled = enabled,
        onClick = onClick,
    )
    Box(boxModifier, contentAlignment = Alignment.Center) {
        VsIcon(icon, contentDescription, size = iconSize, tint = fg)
    }
}

@Composable
fun GlassPillButton(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    icon: Int? = null,
    primary: Boolean = false,
    enabled: Boolean = true,
) {
    val p = LocalPalette.current
    val interaction = remember { MutableInteractionSource() }
    val shape = CircleShape
    var mod = modifier.pressScale(interaction)
    if (primary) {
        mod = mod.clip(shape).background(p.primaryActionFill)
    } else {
        mod = mod.vsGlass(shape, GlassStyle.Floating, elevation = 6.dp)
    }
    mod = mod.clickable(interactionSource = interaction, indication = null, enabled = enabled, onClick = onClick)
    Row(
        modifier = mod.padding(horizontal = 18.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        if (icon != null) {
            VsIcon(
                icon,
                null,
                size = 18.dp,
                tint = if (primary) p.primaryActionInk else p.primaryText,
            )
        }
        Text(
            text = text,
            color = if (primary) p.primaryActionInk else p.primaryText,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
        )
    }
}

@Composable
fun <T> SegmentedPills(
    options: List<Pair<T, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
) {
    val p = LocalPalette.current
    Row(
        modifier = modifier
            .clip(CircleShape)
            .background(p.pillBg)
            .border(1.dp, p.surfaceBorder, CircleShape)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        for ((value, label) in options) {
            val active = value == selected
            val interaction = remember(value) { MutableInteractionSource() }
            var itemMod = Modifier
                .pressScale(interaction, 0.96f)
                .clip(CircleShape)
                .background(if (active) p.energyContainer else Color.Transparent)
            if (active) itemMod = itemMod.border(1.dp, p.energyContainerBorder, CircleShape)
            itemMod = itemMod.clickable(interactionSource = interaction, indication = null) { onSelect(value) }
            Box(
                modifier = itemMod.padding(horizontal = 13.dp, vertical = 7.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    color = if (active) p.accent else p.secondaryText,
                    fontSize = 12.sp,
                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                )
            }
        }
    }
}

@Composable
fun VsSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val p = LocalPalette.current
    val thumbOffset by animateDpAsState(if (checked) 18.dp else 0.dp, tween(160), label = "switchOffset")
    val track by animateColorAsState(if (checked) p.energyBlue else p.sliderTrack, tween(160), label = "switchTrack")
    Box(
        modifier = modifier
            .size(width = 46.dp, height = 28.dp)
            .clip(CircleShape)
            .background(track)
            .border(1.dp, p.surfaceBorder, CircleShape)
            .clickable { onCheckedChange(!checked) }
            .padding(2.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(
            Modifier
                .offset(x = thumbOffset)
                .size(24.dp)
                .clip(CircleShape)
                .background(Color.White)
        )
    }
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    Text(
        text = text,
        modifier = modifier,
        color = p.secondaryText,
        fontSize = 11.sp,
        fontWeight = FontWeight.Medium,
        letterSpacing = 0.4.sp,
    )
}

@Composable
fun Hairline(modifier: Modifier = Modifier) {
    Box(
        modifier
            .fillMaxWidth()
            .height(1.dp)
            .background(LocalPalette.current.surfaceBorder)
    )
}

@Composable
fun SettingsRow(
    title: String,
    modifier: Modifier = Modifier,
    subtitle: String? = null,
    trailing: @Composable () -> Unit,
) {
    val p = LocalPalette.current
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = p.primaryText, fontSize = 13.5.sp, fontWeight = FontWeight.Medium)
            if (!subtitle.isNullOrBlank()) {
                Text(
                    subtitle,
                    color = p.secondaryText,
                    fontSize = 11.sp,
                    modifier = Modifier.padding(top = 2.dp),
                )
            }
        }
        trailing()
    }
}

@Composable
fun ScrubSlider(
    valueMs: Long,
    durationMs: Long,
    bufferedMs: Long,
    modifier: Modifier = Modifier,
    onPreview: (Long?) -> Unit = {},
    onSeek: (Long) -> Unit,
) {
    val p = LocalPalette.current
    val duration = durationMs.coerceAtLeast(1L)
    var dragging by remember { mutableStateOf(false) }
    var dragFraction by remember { mutableFloatStateOf(0f) }
    val fraction = if (dragging) dragFraction else (valueMs.toFloat() / duration.toFloat()).coerceIn(0f, 1f)
    val bufferedFraction = (bufferedMs.toFloat() / duration.toFloat()).coerceIn(0f, 1f)

    Canvas(
        modifier = modifier
            .height(28.dp)
            .pointerInput(duration) {
                awaitEachGesture {
                    val down = awaitFirstDown()
                    val w = size.width.toFloat().coerceAtLeast(1f)
                    dragging = true
                    var f = (down.position.x / w).coerceIn(0f, 1f)
                    dragFraction = f
                    down.consume()
                    onPreview((f * duration).toLong())
                    while (true) {
                        val event = awaitPointerEvent()
                        val change = event.changes.firstOrNull { it.id == down.id } ?: break
                        if (!change.pressed) break
                        f = (change.position.x / w).coerceIn(0f, 1f)
                        dragFraction = f
                        onPreview((f * duration).toLong())
                        change.consume()
                    }
                    dragging = false
                    onSeek((f * duration).toLong())
                    onPreview(null)
                }
            }
    ) {
        val w = size.width
        val cy = size.height / 2f
        val trackH = if (dragging) 6.dp.toPx() else 4.dp.toPx()
        val knobR = if (dragging) 7.5.dp.toPx() else 5.5.dp.toPx()
        val radius = CornerRadius(trackH / 2f, trackH / 2f)

        drawRoundRect(
            color = p.sliderTrack,
            topLeft = Offset(0f, cy - trackH / 2f),
            size = Size(w, trackH),
            cornerRadius = radius,
        )
        if (bufferedFraction > 0.01f) {
            drawRoundRect(
                color = p.surfaceBorderStrong.copy(alpha = p.surfaceBorderStrong.alpha * 0.7f),
                topLeft = Offset(0f, cy - trackH / 2f),
                size = Size(w * bufferedFraction, trackH),
                cornerRadius = radius,
            )
        }
        val progressW = (w * fraction).coerceAtLeast(if (fraction > 0f) trackH else 0f)
        if (progressW > 0f) {
            drawRoundRect(
                brush = Brush.horizontalGradient(
                    colors = listOf(p.energyBlue, p.energySky, p.energyCyan),
                    startX = 0f,
                    endX = w,
                ),
                topLeft = Offset(0f, cy - trackH / 2f),
                size = Size(progressW.coerceAtMost(w), trackH),
                cornerRadius = radius,
            )
        }
        val knobX = (w * fraction).coerceIn(knobR, (w - knobR).coerceAtLeast(knobR))
        if (dragging) {
            drawCircle(color = p.energySky.copy(alpha = 0.30f), radius = knobR + 5.dp.toPx(), center = Offset(knobX, cy))
        }
        drawCircle(color = Color.White, radius = knobR, center = Offset(knobX, cy))
    }
}

@Composable
fun MonoTabularText(
    text: String,
    modifier: Modifier = Modifier,
    color: Color = LocalPalette.current.primaryText,
    fontSize: Int = 12,
    fontWeight: FontWeight = FontWeight.Medium,
    maxLines: Int = 1,
) {
    Text(
        text = text,
        modifier = modifier,
        color = color,
        fontSize = fontSize.sp,
        fontFamily = FontFamily.Monospace,
        fontWeight = fontWeight,
        maxLines = maxLines,
        overflow = TextOverflow.Ellipsis,
    )
}
