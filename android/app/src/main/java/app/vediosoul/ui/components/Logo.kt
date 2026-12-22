package app.vediosoul.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.vediosoul.ui.theme.LocalPalette

@Composable
fun VedioSoulLogoMark(size: Dp = 20.dp, modifier: Modifier = Modifier) {
    val p = LocalPalette.current
    val rimOpacity = if (p.dark) 0.30f else 0.45f
    Canvas(modifier.size(size)) {
        val w = this.size.width
        val h = this.size.height
        val first = playTriangle(w * 0.78f, h * 0.84f)
        val second = playTriangle(w * 0.78f, h * 0.84f)

        rotate(-7f, pivot = Offset(w * 0.45f, h * 0.48f)) {
            translate(w * 0.11f, h * 0.08f) {
                drawPath(
                    path = first,
                    brush = Brush.linearGradient(
                        colors = listOf(p.energyBlue, p.energyCyan).map { it.copy(alpha = 0.78f) },
                        start = Offset.Zero,
                        end = Offset(w, h),
                    )
                )
            }
        }
        translate(w * 0.19f, h * 0.12f) {
            drawPath(
                path = second,
                brush = Brush.linearGradient(
                    colors = listOf(
                        p.energySky.copy(alpha = 0.86f),
                        p.energyIris.copy(alpha = 0.86f),
                        p.energyCoral.copy(alpha = 0.86f)
                    ),
                    start = Offset.Zero,
                    end = Offset(w, h),
                )
            )
            drawPath(
                path = first,
                color = Color.White.copy(alpha = rimOpacity * 0.35f),
                style = androidx.compose.ui.graphics.drawscope.Stroke(width = 1f)
            )
        }
    }
}

private fun DrawScope.playTriangle(w: Float, h: Float): Path {
    return Path().apply {
        moveTo(w * 0.08f, h * 0.06f)
        lineTo(w * 0.96f, h * 0.50f)
        lineTo(w * 0.08f, h * 0.94f)
        close()
    }
}
