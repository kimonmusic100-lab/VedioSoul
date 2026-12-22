package app.vediosoul.ui.theme

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat

@Immutable
data class VsPalette(
    val dark: Boolean,
    val canvas: Color,
    val surfaceLow: Color,
    val surface: Color,
    val surfaceHigh: Color,
    val surfaceHover: Color,
    val brightText: Color,
    val primaryText: Color,
    val secondaryText: Color,
    val mutedIcon: Color,
    val primaryActionFill: Color,
    val primaryActionInk: Color,
    val accent: Color,
    val energyBlue: Color,
    val energySky: Color,
    val energyCyan: Color,
    val energyIris: Color,
    val energyCoral: Color,
    val energyAmber: Color,
    val energyMint: Color,
    val energyContainer: Color,
    val energyContainerHover: Color,
    val energyContainerBorder: Color,
    val pillBg: Color,
    val pillHoverBg: Color,
    val currentRowBg: Color,
    val currentRowBorder: Color,
    val sliderFill: Color,
    val sliderTrack: Color,
    val surfaceBorder: Color,
    val surfaceBorderStrong: Color,
    val destructiveTint: Color,
    val glassDock: Color,
    val glassFloating: Color,
    val glassPanel: Color,
    val glassSolid: Color,
    val rimTop: Color,
    val rimBottom: Color,
    val sheenTop: Color,
    val scrim: Color,
    val mediaScrim: Color,
)

val DarkPalette = VsPalette(
    dark = true,
    canvas = Color(0xFF0D0E12),
    surfaceLow = Color(0xFF14161B),
    surface = Color(0x11FFFFFF),
    surfaceHigh = Color(0x1BFFFFFF),
    surfaceHover = Color(0x2AFFFFFF),
    brightText = Color(0xFFFFFFFF),
    primaryText = Color(0xF5F1F3F4),
    secondaryText = Color(0xFF9AA0A6),
    mutedIcon = Color(0xFF71767F),
    primaryActionFill = Color(0xFFF1F3F4),
    primaryActionInk = Color(0xFF0D0E12),
    accent = Color(0xFFA8C7FA),
    energyBlue = Color(0xFF4C8DF6),
    energySky = Color(0xFF7CACF8),
    energyCyan = Color(0xFF5CE1E6),
    energyIris = Color(0xFFA78BFA),
    energyCoral = Color(0xFFFF7B89),
    energyAmber = Color(0xFFFFD966),
    energyMint = Color(0xFF4ADE80),
    energyContainer = Color(0x473B82F6),
    energyContainerHover = Color(0x5C3B82F6),
    energyContainerBorder = Color(0x617CACF8),
    pillBg = Color(0x11FFFFFF),
    pillHoverBg = Color(0x1FFFFFFF),
    currentRowBg = Color(0x383B82F6),
    currentRowBorder = Color(0x5C7CACF8),
    sliderFill = Color(0xFFE8EAED),
    sliderTrack = Color(0x29FFFFFF),
    surfaceBorder = Color(0x17FFFFFF),
    surfaceBorderStrong = Color(0x38FFFFFF),
    destructiveTint = Color(0xFFFF8A95),
    glassDock = Color(0xD6141720),
    glassFloating = Color(0xC7161922),
    glassPanel = Color(0xDD11141B),
    glassSolid = Color(0xFF14171F),
    rimTop = Color(0x1CFFFFFF),
    rimBottom = Color(0x0DFFFFFF),
    sheenTop = Color(0x08FFFFFF),
    scrim = Color(0xD90A0B0E),
    mediaScrim = Color(0xFF0A0B0E),
)

val LightPalette = VsPalette(
    dark = false,
    canvas = Color(0xFFF6F8FC),
    surfaceLow = Color(0xFFEFF3F9),
    surface = Color(0x3DFFFFFF),
    surfaceHigh = Color(0x110F172A),
    surfaceHover = Color(0x1D0F172A),
    brightText = Color(0xFF111318),
    primaryText = Color(0xF51F2229),
    secondaryText = Color(0xFF5F6368),
    mutedIcon = Color(0xFF80868B),
    primaryActionFill = Color(0xFF1A1D24),
    primaryActionInk = Color(0xFFFFFFFF),
    accent = Color(0xFF1A73E8),
    energyBlue = Color(0xFF1A73E8),
    energySky = Color(0xFF3B82F6),
    energyCyan = Color(0xFF06B6D4),
    energyIris = Color(0xFF8B5CF6),
    energyCoral = Color(0xFFEA4335),
    energyAmber = Color(0xFFF59E0B),
    energyMint = Color(0xFF10B981),
    energyContainer = Color(0x291A73E8),
    energyContainerHover = Color(0x381A73E8),
    energyContainerBorder = Color(0x471A73E8),
    pillBg = Color(0x0E0F172A),
    pillHoverBg = Color(0x1A0F172A),
    currentRowBg = Color(0x241A73E8),
    currentRowBorder = Color(0x4D1A73E8),
    sliderFill = Color(0xFF1F2229),
    sliderTrack = Color(0x210F172A),
    surfaceBorder = Color(0x130F172A),
    surfaceBorderStrong = Color(0x2E0F172A),
    destructiveTint = Color(0xFFD93025),
    glassDock = Color(0xA6FFFFFF),
    glassFloating = Color(0xB8FFFFFF),
    glassPanel = Color(0xCCFFFFFF),
    glassSolid = Color(0xFFFBFDFF),
    rimTop = Color(0x80FFFFFF),
    rimBottom = Color(0x2EFFFFFF),
    sheenTop = Color(0x40FFFFFF),
    scrim = Color(0x520F172A),
    mediaScrim = Color(0xFF0A0B0E),
)

val LocalPalette = staticCompositionLocalOf { DarkPalette }
val LocalDarkTheme = staticCompositionLocalOf { true }

enum class ThemeMode(val key: String, val label: String) {
    System("system", "跟随系统"),
    Dark("dark", "深色"),
    Light("light", "浅色");

    companion object {
        fun from(key: String?): ThemeMode = entries.firstOrNull { it.key == key } ?: System
    }
}

enum class GlassStyle { Dock, Floating, Panel, Bar }

@Composable
fun Modifier.vsGlass(
    shape: Shape = RoundedCornerShape(20.dp),
    style: GlassStyle = GlassStyle.Floating,
    elevation: Dp = 12.dp,
): Modifier {
    val p = LocalPalette.current
    val fill = when (style) {
        GlassStyle.Dock -> p.glassDock
        GlassStyle.Floating -> p.glassFloating
        GlassStyle.Panel -> p.glassPanel
        GlassStyle.Bar -> p.glassSolid
    }
    return this
        .shadow(elevation, shape, clip = false)
        .clip(shape)
        .background(fill, shape)
        .background(
            Brush.verticalGradient(listOf(p.sheenTop, Color.Transparent)),
            shape
        )
        .border(
            width = 0.75.dp,
            brush = Brush.verticalGradient(listOf(p.rimTop, p.rimBottom)),
            shape = shape
        )
}

val VsTypography = Typography(
    displayLarge = TextStyle(
        fontFamily = FontFamily.Default,
        fontWeight = FontWeight.SemiBold,
        fontSize = 34.sp,
        letterSpacing = (-0.6).sp,
    ),
    headlineSmall = TextStyle(
        fontFamily = FontFamily.Default,
        fontWeight = FontWeight.SemiBold,
        fontSize = 20.sp,
        letterSpacing = (-0.2).sp,
    ),
    titleMedium = TextStyle(
        fontFamily = FontFamily.Default,
        fontWeight = FontWeight.SemiBold,
        fontSize = 15.sp,
    ),
    bodyMedium = TextStyle(
        fontFamily = FontFamily.Default,
        fontWeight = FontWeight.Normal,
        fontSize = 13.sp,
    ),
    labelSmall = TextStyle(
        fontFamily = FontFamily.Default,
        fontWeight = FontWeight.Medium,
        fontSize = 11.sp,
        letterSpacing = 0.1.sp,
    ),
)

@Composable
fun VedioSoulTheme(mode: ThemeMode, content: @Composable () -> Unit) {
    val dark = when (mode) {
        ThemeMode.System -> isSystemInDarkTheme()
        ThemeMode.Dark -> true
        ThemeMode.Light -> false
    }
    val palette = if (dark) DarkPalette else LightPalette
    val view = LocalView.current
    if (!view.isInEditMode) {
        SideEffect {
            val window = view.context.findActivity()?.window ?: return@SideEffect
            val controller = WindowCompat.getInsetsController(window, view)
            controller.isAppearanceLightStatusBars = !dark
            controller.isAppearanceLightNavigationBars = !dark
        }
    }
    CompositionLocalProvider(
        LocalPalette provides palette,
        LocalDarkTheme provides dark,
    ) {
        MaterialTheme(
            colorScheme = if (dark) {
                darkColorScheme(
                    primary = palette.accent,
                    onPrimary = Color(0xFF0D0E12),
                    secondary = palette.energySky,
                    background = palette.canvas,
                    surface = palette.canvas,
                    onBackground = palette.primaryText,
                    onSurface = palette.primaryText,
                    surfaceContainer = palette.glassSolid,
                    surfaceContainerHigh = palette.glassSolid,
                    surfaceContainerLow = palette.glassSolid,
                    onSurfaceVariant = palette.secondaryText,
                    outline = palette.surfaceBorder,
                )
            } else {
                lightColorScheme(
                    primary = palette.accent,
                    onPrimary = Color.White,
                    secondary = palette.energySky,
                    background = palette.canvas,
                    surface = palette.canvas,
                    onBackground = palette.primaryText,
                    onSurface = palette.primaryText,
                    surfaceContainer = palette.glassSolid,
                    surfaceContainerHigh = palette.glassSolid,
                    surfaceContainerLow = palette.glassSolid,
                    onSurfaceVariant = palette.secondaryText,
                    outline = palette.surfaceBorder,
                )
            },
            typography = VsTypography,
            content = content,
        )
    }
}

fun Context.findActivity(): Activity? {
    var ctx = this
    while (ctx is ContextWrapper) {
        if (ctx is Activity) return ctx
        ctx = ctx.baseContext
    }
    return null
}
