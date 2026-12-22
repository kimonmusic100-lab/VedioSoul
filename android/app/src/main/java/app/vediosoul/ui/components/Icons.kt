package app.vediosoul.ui.components

import androidx.annotation.DrawableRes
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import app.vediosoul.R
import app.vediosoul.ui.theme.LocalPalette

object VsRes {
    val Play = R.drawable.ic_play
    val Pause = R.drawable.ic_pause
    val SkipNext = R.drawable.ic_skip_next
    val SkipPrevious = R.drawable.ic_skip_previous
    val ChevronLeft = R.drawable.ic_chevron_left
    val ChevronRight = R.drawable.ic_chevron_right
    val ChevronDown = R.drawable.ic_chevron_down
    val Close = R.drawable.ic_close
    val Check = R.drawable.ic_check
    val Search = R.drawable.ic_search
    val Folder = R.drawable.ic_folder
    val FolderOpen = R.drawable.ic_folder_open
    val History = R.drawable.ic_history
    val Sun = R.drawable.ic_sun
    val Moon = R.drawable.ic_moon
    val List = R.drawable.ic_list
    val Subtitles = R.drawable.ic_subtitles
    val Rotate = R.drawable.ic_rotate
    val Speed = R.drawable.ic_speed
    val Volume = R.drawable.ic_volume
    val Lock = R.drawable.ic_lock
    val Delete = R.drawable.ic_delete
    val Info = R.drawable.ic_info
    val Loop = R.drawable.ic_loop
    val Pip = R.drawable.ic_pip
    val Refresh = R.drawable.ic_refresh
    val Add = R.drawable.ic_add
    val Fullscreen = R.drawable.ic_fullscreen
    val Grid = R.drawable.ic_grid
    val Film = R.drawable.ic_film
    val Brightness = R.drawable.ic_brightness
    val ArrowDown = R.drawable.ic_arrow_down
    val Sort = R.drawable.ic_sort
    val Settings = R.drawable.ic_settings
    val MoreVert = R.drawable.ic_more_vert
    val Globe = R.drawable.ic_public
}

@Composable
fun VsIcon(
    @DrawableRes icon: Int,
    contentDescription: String?,
    modifier: Modifier = Modifier,
    size: Dp = 20.dp,
    tint: Color = LocalPalette.current.primaryText,
) {
    Icon(
        painter = painterResource(icon),
        contentDescription = contentDescription,
        modifier = modifier.size(size),
        tint = tint,
    )
}
