package no.sparhell.prove

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

// Granngrønt for Anna og knapper, gyllent for Bjørn og det som haster. Feilfargene er satt til gyllent, så ingenting blir rødt.
private val Lyst = lightColorScheme(
    primary = Color(0xFF1F6B5E), onPrimary = Color.White,
    primaryContainer = Color(0xFFCBE8DF), onPrimaryContainer = Color(0xFF07372E),
    inversePrimary = Color(0xFF8FD3C3),
    secondary = Color(0xFF4C635D), onSecondary = Color.White,
    secondaryContainer = Color(0xFFD5E8E1), onSecondaryContainer = Color(0xFF16302A),
    tertiary = Color(0xFF946200), onTertiary = Color.White,
    tertiaryContainer = Color(0xFFFBE4B4), onTertiaryContainer = Color(0xFF3E2900),
    background = Color(0xFFF4F6F1), onBackground = Color(0xFF1A211F),
    surface = Color(0xFFFFFFFF), onSurface = Color(0xFF1A211F),
    surfaceVariant = Color(0xFFE2E8E3), onSurfaceVariant = Color(0xFF4C5753),
    surfaceTint = Color(0xFF1F6B5E),
    inverseSurface = Color(0xFF2A3330), inverseOnSurface = Color(0xFFEFF3F0),
    error = Color(0xFF946200), onError = Color.White,
    errorContainer = Color(0xFFFBE4B4), onErrorContainer = Color(0xFF3E2900),
    outline = Color(0xFF74807B), outlineVariant = Color(0xFFCAD2CD),
)

private val Morkt = darkColorScheme(
    primary = Color(0xFF7FCBB9), onPrimary = Color(0xFF05382F),
    primaryContainer = Color(0xFF1D5046), onPrimaryContainer = Color(0xFFCBE8DF),
    inversePrimary = Color(0xFF1F6B5E),
    secondary = Color(0xFFB4CCC4), onSecondary = Color(0xFF1F352F),
    secondaryContainer = Color(0xFF2F4841), onSecondaryContainer = Color(0xFFD5E8E1),
    tertiary = Color(0xFFEDBE62), onTertiary = Color(0xFF3E2900),
    tertiaryContainer = Color(0xFF5A3F05), onTertiaryContainer = Color(0xFFFBE4B4),
    background = Color(0xFF101614), onBackground = Color(0xFFE2E9E5),
    surface = Color(0xFF1B2320), onSurface = Color(0xFFE2E9E5),
    surfaceVariant = Color(0xFF313B37), onSurfaceVariant = Color(0xFFB6C1BC),
    surfaceTint = Color(0xFF7FCBB9),
    inverseSurface = Color(0xFFE2E9E5), inverseOnSurface = Color(0xFF242D2A),
    error = Color(0xFFEDBE62), onError = Color(0xFF3E2900),
    errorContainer = Color(0xFF5A3F05), onErrorContainer = Color(0xFFFBE4B4),
    outline = Color(0xFF89958F), outlineVariant = Color(0xFF3F4A45),
)

@Composable
fun AppTema(innhold: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Morkt else Lyst, content = innhold)
}

@Composable
fun Person.farge(): Color = when (this) {
    Person.ANNA -> MaterialTheme.colorScheme.primary
    Person.BJORN -> MaterialTheme.colorScheme.tertiary
}
