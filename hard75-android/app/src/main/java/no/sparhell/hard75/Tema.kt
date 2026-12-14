package no.sparhell.hard75

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/** Samme Material-stil som Vaner, i en dyp grønn (75 Hard). Følger mørk modus på telefonen. */
private val Lys = lightColorScheme(
    primary = Color(0xFF0F6E56), onPrimary = Color.White,
    primaryContainer = Color(0xFF9FE1CB), onPrimaryContainer = Color(0xFF04342C),
    secondary = Color(0xFF4C6359), onSecondary = Color.White,
    secondaryContainer = Color(0xFFCFE9DC), onSecondaryContainer = Color(0xFF082018),
    tertiary = Color(0xFF854F0B), tertiaryContainer = Color(0xFFFAEEDA), onTertiaryContainer = Color(0xFF412402),
    background = Color(0xFFF4FBF7), surface = Color(0xFFF4FBF7),
)

private val Mork = darkColorScheme(
    primary = Color(0xFF5DCAA5), onPrimary = Color(0xFF04342C),
    primaryContainer = Color(0xFF085041), onPrimaryContainer = Color(0xFF9FE1CB),
    secondary = Color(0xFFB3CCC0), secondaryContainer = Color(0xFF34493F), onSecondaryContainer = Color(0xFFCFE9DC),
    tertiary = Color(0xFFFAC775), tertiaryContainer = Color(0xFF633806), onTertiaryContainer = Color(0xFFFAEEDA),
    background = Color(0xFF10140F), surface = Color(0xFF10140F),
)

@Composable
fun Hard75Tema(innhold: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Mork else Lys, content = innhold)
}
