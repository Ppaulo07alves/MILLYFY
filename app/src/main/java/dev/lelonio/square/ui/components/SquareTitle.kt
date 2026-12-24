package dev.lelonio.square.ui.components

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import dev.lelonio.square.ui.theme.Ink

/**
 * The title of a main tab, in the app's own type and in the letters it is
 * written with, at the size of the name on the home page.
 *
 * [height] is the capitals' height.
 */
@Composable
fun SquareTitle(
    text: String,
    height: Dp,
    modifier: Modifier = Modifier,
    color: Color = Ink,
) {
    val size = with(LocalDensity.current) { (height * 1.6f).toSp() }
    Text(
        text,
        modifier = modifier.semantics { heading() },
        color = color,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        style = MaterialTheme.typography.displayLarge.copy(fontSize = size, lineHeight = size * 1.2f),
    )
}
