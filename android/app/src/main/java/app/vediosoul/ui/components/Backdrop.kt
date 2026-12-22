package app.vediosoul.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import app.vediosoul.ui.theme.LocalDarkTheme
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

@Composable
fun EnergyFieldBackdrop(
    modifier: Modifier = Modifier,
    energized: Boolean = false,
) {
    val isLight = !LocalDarkTheme.current
    val time by produceState(0f) {
        var lastFrame = 0L
        while (true) {
            androidx.compose.runtime.withFrameNanos { now ->
                if (lastFrame == 0L || now - lastFrame >= 33_000_000L) {
                    lastFrame = now
                    value = now / 1_000_000_000f
                }
            }
        }
    }

    val baseColor = if (isLight) Color(0xFFF6F8FC) else Color(0xFF0D0E12)
    val coolPrimary = if (isLight) Color(0xFF60A5FA) else Color(0xFF4C8DF6)
    val coolSecondary = if (isLight) Color(0xFF22D3EE) else Color(0xFF5CE1E6)
    val warmPrimary = if (isLight) Color(0xFFFB7185) else Color(0xFFFF7B89)
    val warmSecondary = if (isLight) Color(0xFFFCD34D) else Color(0xFFFFD966)
    val irisColor = Color(0xFFA78BFA)
    val filamentBlue = if (isLight) Color(0xFF2563EB) else Color(0xFF4C8DF6)
    val filamentCyan = if (isLight) Color(0xFF06B6D4) else Color(0xFF5CE1E6)
    val filamentIris = if (isLight) Color(0xFF8B5CF6) else Color(0xFFA78BFA)
    val filamentWarm = if (isLight) Color(0xFFF43F5E) else Color(0xFFFF7B89)

    Canvas(modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        val t = time
        val boost = if (energized) 1.48f else 1.0f
        val waveA = sin(t * 0.24f)
        val waveB = cos(t * 0.18f + 1.2f)
        val waveC = sin(t * 0.13f + 2.5f)
        val maxDim = max(w, h)

        drawRect(baseColor)

        drawRect(
            Brush.radialGradient(
                colors = listOf(
                    coolPrimary.copy(alpha = (min((if (isLight) 0.24 else 0.22) * boost, 0.42) + 0.04 * waveA).toFloat()),
                    coolSecondary.copy(alpha = (min((if (isLight) 0.13 else 0.11) * boost, 0.26) + 0.03 * waveB).toFloat()),
                    Color.Transparent
                ),
                center = Offset(w * (0.28f + 0.09f * waveB), h * (0.24f + 0.07f * waveA)),
                radius = maxDim * 0.68f
            )
        )

        drawRect(
            Brush.radialGradient(
                colors = listOf(
                    warmPrimary.copy(alpha = (min((if (isLight) 0.16 else 0.14) * boost, 0.32) + 0.03 * waveC).toFloat()),
                    warmSecondary.copy(alpha = (min((if (isLight) 0.12 else 0.08) * boost, 0.22) + 0.02 * waveB).toFloat()),
                    Color.Transparent
                ),
                center = Offset(w * (0.78f - 0.08f * waveA), h * (0.74f - 0.07f * waveC)),
                radius = maxDim * 0.65f
            )
        )

        drawRect(
            Brush.radialGradient(
                colors = listOf(
                    irisColor.copy(alpha = (min((if (isLight) 0.18 else 0.16) * boost, 0.34) + 0.04 * waveB).toFloat()),
                    Color.Transparent
                ),
                center = Offset(w * (0.52f + 0.06f * waveC), h * (0.48f + 0.05f * waveA)),
                radius = maxDim * 0.48f
            )
        )

        // 28 silky harmonic energy ribbons
        val ribbonCount = 28
        for (i in 0 until ribbonCount) {
            val frac = i.toFloat() / (ribbonCount - 1)
            val envelope = sin(frac * PI.toFloat())
            val phase = t * 0.34f + frac * 3.4f
            val driftL = sin(phase) * h * 0.035f
            val driftR = cos(phase * 0.78f) * h * 0.035f
            val swayC1 = sin(phase * 0.92f + 0.6f) * h * 0.045f
            val swayC2 = cos(phase * 0.88f + 1.1f) * h * 0.045f

            val startY = h * (0.24f + frac * 0.38f) + driftL
            val endY = h * (0.66f - frac * 0.34f) + driftR
            val c1Y = h * (0.64f - frac * 0.18f) + swayC1
            val c2Y = h * (0.22f + (1f - frac) * 0.24f) + swayC2

            val path = Path().apply {
                moveTo(-w * 0.06f, startY)
                cubicTo(
                    w * 0.32f, c1Y,
                    w * 0.68f, c2Y,
                    w * 1.06f, endY
                )
            }

            val breath = 0.80f + 0.20f * sin(t * 0.42f + frac * 4.2f)
            val baseAlpha = if (isLight) 0.22f else 0.17f
            val alpha = baseAlpha * (0.28f + 0.72f * envelope) * breath * boost
            val isWarmHarmonic = abs(frac - 0.52f) < 0.22f && i % 3 == 1
            val midAccent = if (isWarmHarmonic) {
                filamentWarm.copy(alpha = alpha * 0.95f)
            } else {
                filamentCyan.copy(alpha = alpha * 1.15f)
            }
            val brush = Brush.linearGradient(
                colors = listOf(
                    Color.Transparent,
                    filamentBlue.copy(alpha = alpha * 0.90f),
                    midAccent,
                    filamentIris.copy(alpha = alpha * 0.95f),
                    Color.Transparent
                ),
                start = Offset(0f, startY),
                end = Offset(w, endY)
            )
            drawPath(
                path = path,
                brush = brush,
                style = Stroke(width = (0.65f + 0.55f * envelope) * density, cap = StrokeCap.Round)
            )
        }
    }
}
