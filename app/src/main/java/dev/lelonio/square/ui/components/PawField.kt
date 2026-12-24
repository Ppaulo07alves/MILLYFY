package dev.lelonio.square.ui.components

import androidx.compose.foundation.layout.Spacer
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.dp

/**
 * The launcher icon's own ground, behind every page: its blue-green, with its
 * paws scattered over it.
 *
 * Deeper than on the icon, towards the foot most of all, and the paws barely
 * there: text is read over this, and on the icon's own tone it is not.
 */
@Composable
fun PawField(light: Boolean, modifier: Modifier = Modifier) {
    Spacer(
        modifier.drawWithCache {
            val paw = PathParser().parsePathString(PAW).toPath()
            val ground = Brush.linearGradient(
                if (light) listOf(Color(0xFFDDF3F4), Color(0xFFC5E5EA)) else listOf(Color(0xFF13717C), Color(0xFF0B3C52)),
            )
            val ink = if (light) Color(0xFF13717C).copy(alpha = 0.10f) else Color(0xFF9FE3EA).copy(alpha = 0.13f)
            val cell = CELL.dp.toPx()
            val columns = (size.width / cell).toInt() + 1
            val lines = (size.height / cell).toInt() + 1
            onDrawBehind {
                drawRect(ground)
                for (line in 0..lines) for (column in 0..columns) {
                    // Set by its place, so the field is the same on every page.
                    val seed = (line * 7 + column * 13) % 11
                    val side = (24 + seed * 2).dp.toPx()
                    val x = (column + (line % 2) * 0.5f - 0.15f) * cell + seed * 1.5f.dp.toPx()
                    val y = (line + 0.2f) * cell + (seed % 4) * 7.dp.toPx()
                    print(paw, x, y, side, -32f + seed * 6.4f, ink)
                }
            }
        },
    )
}

private fun DrawScope.print(
    paw: androidx.compose.ui.graphics.Path,
    x: Float,
    y: Float,
    side: Float,
    turn: Float,
    ink: Color,
) = withTransform({
    translate(x, y)
    rotate(turn, androidx.compose.ui.geometry.Offset(side / 2, side / 2))
    scale(side / PAW_SIDE, side / PAW_SIDE, androidx.compose.ui.geometry.Offset.Zero)
}) { drawPath(paw, ink) }

private const val CELL = 104
private const val PAW_SIDE = 256f

/** The paw of ic_launcher_monochrome. */
private const val PAW =
    "M35,122a21,27,0,1,0,42,0a21,27,0,1,0,-42,0ZM76,72a22,30,0,1,0,44,0a22,30,0,1,0,-44,0Z" +
        "M136,72a22,30,0,1,0,44,0a22,30,0,1,0,-44,0ZM179,122a21,27,0,1,0,42,0a21,27,0,1,0,-42,0Z" +
        "M128,120C160,120,202,164,202,196C202,222,178,228,158,220C138,212,118,212,98,220C78,228,54,222,54,196C54,164,96,120,128,120Z"
