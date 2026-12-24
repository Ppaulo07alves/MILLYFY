package dev.lelonio.square.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.ui.draw.drawBehind
import androidx.compose.material3.Icon
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import dev.lelonio.square.R
import dev.lelonio.square.ui.theme.Ink

/** The app's name, from marca.properties, set to stand [height] tall. */
@Composable
fun SquareWordmark(
    height: Dp,
    modifier: Modifier = Modifier,
    color: Color = Ink,
) {
    val size = with(androidx.compose.ui.platform.LocalDensity.current) { height.toSp() }
    androidx.compose.material3.Text(
        brandName(androidx.compose.ui.res.stringResource(R.string.app_name)),
        modifier = modifier,
        color = color,
        maxLines = 1,
        style = androidx.compose.material3.MaterialTheme.typography.displayLarge.copy(
            fontSize = size,
            lineHeight = size * 1.2f,
        ),
    )
}

/** The name with its last capital onwards in the accent: Milly + Fy. */
@Composable
private fun brandName(name: String) = androidx.compose.ui.text.buildAnnotatedString {
    val cut = name.indexOfLast { it.isUpperCase() }
    append(name)
    if (cut > 0) {
        addStyle(
            androidx.compose.ui.text.SpanStyle(color = dev.lelonio.square.ui.theme.Accent),
            cut,
            name.length,
        )
    }
}

/**
 * The launcher art beside the name.
 *
 * The real icon rather than a drawing of one: this is what the user tapped to
 * get here, and showing the same thing is what says the two are one app.
 */
@Composable
fun AppLockup(
    modifier: Modifier = Modifier,
    iconSize: Dp = 28.dp,
    nameHeight: Dp = 14.dp,
    /**
     * What to put the mark on, when it should sit on glass.
     *
     * Null leaves it bare, which is what everywhere but the home header wants:
     * a plate is a control, and a mark in the middle of a login page is not one.
     */
    plate: dev.lelonio.square.ui.glass.backdrop.Backdrop? = null,
) {
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        if (plate == null) {
            AppGlyph(iconSize)
        } else {
            AppPlate(iconSize, plate)
        }
        Spacer(Modifier.width(iconSize * 0.26f))
        SquareWordmark(nameHeight)
    }
}

/**
 * The mark on a round pane of the app's own glass.
 *
 * The same material and the same rim as the round buttons — see CircleAction —
 * so it belongs to the same row of controls even though there is nothing to
 * press. What it gives the mark is a place to stand.
 *
 * With something behind it to bend. Glass over the page's own flat colour has
 * nothing to refract and comes out as a grey disc, so the pane is given a wash
 * of the accent the app takes from the artwork that is playing: off-centre, so
 * the film and the rim have a gradient to sit on, and alive, because that
 * colour slides to a new one every time the music changes.
 *
 * Flat, deliberately. This sits in a header that moves with the scroll, and a
 * pane that samples the screen re-photographs it every frame — for a
 * reflection of a colour this already knows.
 */
@Composable
fun AppPlate(
    size: Dp,
    backdrop: dev.lelonio.square.ui.glass.backdrop.Backdrop,
    modifier: Modifier = Modifier,
) {
    val accent = dev.lelonio.square.ui.theme.SlidingAccent
    // The iOS 27 glass, its own edge and light, over the artwork behind the
    // page: that layer stands still while the page scrolls, so the pane is
    // not taken again on every frame of it.
    dev.lelonio.square.ui.glass.LiquidButton(
        onClick = {},
        backdrop = backdrop,
        isInteractive = false,
        modifier = modifier.size(size),
        contentHeight = size,
        contentPadding = 0.dp,
    ) {
        Box(Modifier.size(size), contentAlignment = Alignment.Center) {
            // A veil of the accent the app takes from the artwork playing,
            // light enough that the glass is what reads: it slides to a new
            // colour every time the music changes.
            androidx.compose.foundation.Canvas(Modifier.matchParentSize()) {
                drawCircle(
                    androidx.compose.ui.graphics.Brush.linearGradient(
                        0f to accent.copy(alpha = 0.34f),
                        1f to accent.copy(alpha = 0f),
                        start = androidx.compose.ui.geometry.Offset.Zero,
                        end = androidx.compose.ui.geometry.Offset(this.size.width, this.size.height),
                    ),
                )
            }
            AppGlyph(size * 0.58f)
        }
    }
}

/** The app's icon, in its own colours; see res/drawable-nodpi/logo_app.png. */
@Composable
fun AppGlyph(size: Dp, modifier: Modifier = Modifier) {
    androidx.compose.foundation.Image(
        painter = painterResource(R.drawable.logo_app),
        contentDescription = null,
        modifier = modifier.size(size),
    )
}
