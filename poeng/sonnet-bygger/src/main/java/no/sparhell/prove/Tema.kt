package no.sparhell.prove

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.size
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.unit.dp

// Grønnblått og gull. Ingen rødfarger, heller ikke for «error».
private val Lyst = lightColorScheme(
    primary = Color(0xFF1F6F68), onPrimary = Color.White,
    primaryContainer = Color(0xFFC4EBE4), onPrimaryContainer = Color(0xFF06302C),
    inversePrimary = Color(0xFF86D5CA),
    secondary = Color(0xFF45637A), onSecondary = Color.White,
    secondaryContainer = Color(0xFFD2E6F5), onSecondaryContainer = Color(0xFF0C2435),
    tertiary = Color(0xFFB8860B), onTertiary = Color.White,
    tertiaryContainer = Color(0xFFF8E6B0), onTertiaryContainer = Color(0xFF3A2C00),
    error = Color(0xFF7A5900), onError = Color.White,
    errorContainer = Color(0xFFF8E6B0), onErrorContainer = Color(0xFF3A2C00),
    background = Color(0xFFF6F9F8), onBackground = Color(0xFF17201F),
    surface = Color(0xFFF6F9F8), onSurface = Color(0xFF17201F),
    surfaceVariant = Color(0xFFDCE7E5), onSurfaceVariant = Color(0xFF43524F),
    surfaceContainerLowest = Color.White, surfaceContainerLow = Color(0xFFF0F5F4),
    surfaceContainer = Color(0xFFEAF1EF), surfaceContainerHigh = Color(0xFFE4ECEA),
    surfaceContainerHighest = Color(0xFFDEE7E5),
    outline = Color(0xFF72827F), outlineVariant = Color(0xFFC1CECB),
)

private val Morkt = darkColorScheme(
    primary = Color(0xFF86D5CA), onPrimary = Color(0xFF003732),
    primaryContainer = Color(0xFF0E514A), onPrimaryContainer = Color(0xFFC4EBE4),
    inversePrimary = Color(0xFF1F6F68),
    secondary = Color(0xFFADCBE3), onSecondary = Color(0xFF153448),
    secondaryContainer = Color(0xFF2D4B61), onSecondaryContainer = Color(0xFFD2E6F5),
    tertiary = Color(0xFFE7C35A), onTertiary = Color(0xFF3A2C00),
    tertiaryContainer = Color(0xFF574400), onTertiaryContainer = Color(0xFFF8E6B0),
    error = Color(0xFFE7C35A), onError = Color(0xFF3A2C00),
    errorContainer = Color(0xFF574400), onErrorContainer = Color(0xFFF8E6B0),
    background = Color(0xFF101514), onBackground = Color(0xFFDFE5E3),
    surface = Color(0xFF101514), onSurface = Color(0xFFDFE5E3),
    surfaceVariant = Color(0xFF3D4947), onSurfaceVariant = Color(0xFFBDCAC7),
    surfaceContainerLowest = Color(0xFF0B0F0E), surfaceContainerLow = Color(0xFF181D1C),
    surfaceContainer = Color(0xFF1C2221), surfaceContainerHigh = Color(0xFF262C2B),
    surfaceContainerHighest = Color(0xFF313736),
    outline = Color(0xFF879491), outlineVariant = Color(0xFF3D4947),
)

@Composable
fun Tema(innhold: @Composable () -> Unit) {
    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) Morkt else Lyst, content = innhold)
}

/** Egne små ikoner, så vi slipper et ikonbibliotek. */
@Composable
fun FaneIkon(nummer: Int) {
    val farge = LocalContentColor.current
    Canvas(Modifier.size(24.dp)) {
        val e = size.width / 24f
        val strek = 2.5f * e
        fun linje(x1: Float, y1: Float, x2: Float, y2: Float) =
            drawLine(farge, Offset(x1 * e, y1 * e), Offset(x2 * e, y2 * e), strek, StrokeCap.Round)
        when (nummer) {
            0 -> for (x in listOf(3f, 13f)) for (y in listOf(3f, 13f)) drawRect(farge, Offset(x * e, y * e), Size(8f * e, 8f * e))
            1 -> for (y in listOf(6f, 12f, 18f)) {
                linje(4f, y, 5f, y)
                linje(10f, y, 20f, y)
            }
            else -> {
                linje(5f, 20f, 5f, 13f)
                linje(12f, 20f, 12f, 4f)
                linje(19f, 20f, 19f, 9f)
            }
        }
    }
}

@Composable
fun Hake() {
    val farge = LocalContentColor.current
    Canvas(Modifier.size(20.dp)) {
        val s = size.width
        val strek = s * 0.14f
        drawLine(farge, Offset(s * 0.15f, s * 0.55f), Offset(s * 0.4f, s * 0.78f), strek, StrokeCap.Round)
        drawLine(farge, Offset(s * 0.4f, s * 0.78f), Offset(s * 0.85f, s * 0.25f), strek, StrokeCap.Round)
    }
}

@Composable
fun Pil(motHoyre: Boolean = false) {
    val farge = LocalContentColor.current
    Canvas(Modifier.size(20.dp)) {
        val s = size.width
        val strek = s * 0.12f
        val spiss = if (motHoyre) s * 0.68f else s * 0.32f
        val bak = if (motHoyre) s * 0.35f else s * 0.65f
        drawLine(farge, Offset(bak, s * 0.18f), Offset(spiss, s * 0.5f), strek, StrokeCap.Round)
        drawLine(farge, Offset(spiss, s * 0.5f), Offset(bak, s * 0.82f), strek, StrokeCap.Round)
    }
}
