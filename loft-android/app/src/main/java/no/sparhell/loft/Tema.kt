package no.sparhell.loft

import android.app.Activity
import android.content.Context
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Fargene i et Løft-tema. Nye temaer (f.eks. goth) legges til som en ny [Palett] og en ny linje i [Tema] –
 * skjermene bruker bare [LocalPalett] og MaterialTheme, aldri faste farger.
 */
data class Palett(
    val bakgrunn: Color,
    val kort: Color,
    val kort2: Color,
    val aksent: Color,
    val paAksent: Color,
    val tekst: Color,
    val dempet: Color,
    val ferdigRad: Color,
    val delvis: Color,
    val linje: Color,
    val mork: Boolean = true,
)

val MorkLime = Palett(
    bakgrunn = Color(0xFF121417), kort = Color(0xFF1D2126), kort2 = Color(0xFF2A2F36),
    aksent = Color(0xFFC6F432), paAksent = Color(0xFF121417), tekst = Color(0xFFF2F4F5), dempet = Color(0xFF8A9199),
    ferdigRad = Color(0xFF1E3A1A), delvis = Color(0xFF5E7A1C), linje = Color(0xFF2A2F36),
)

/** Temaene hun kan velge under Profil. Foreløpig ett; flere kommer. */
enum class Tema(val tekst: String, val beskrivelse: String, val palett: Palett) {
    MORK_LIME("Mørk lime", "Mørk bakgrunn med lime aksent.", MorkLime),
}

val LocalPalett = staticCompositionLocalOf { MorkLime }

object Fargetema {
    private val _valgt = MutableStateFlow(Tema.MORK_LIME)
    val valgt: StateFlow<Tema> = _valgt
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun last(ctx: Context): Tema {
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: Tema.MORK_LIME
        _valgt.value = t
        return t
    }

    fun sett(ctx: Context, t: Tema) {
        prefs(ctx).edit().putString("tema", t.name).apply()
        _valgt.value = t
    }
}

private fun skjema(p: Palett) = darkColorScheme(
    primary = p.aksent, onPrimary = p.paAksent,
    primaryContainer = p.kort2, onPrimaryContainer = p.tekst,
    secondary = p.dempet, onSecondary = p.bakgrunn,
    secondaryContainer = p.kort2, onSecondaryContainer = p.tekst,
    tertiary = p.aksent, onTertiary = p.paAksent,
    tertiaryContainer = p.delvis, onTertiaryContainer = p.tekst,
    background = p.bakgrunn, onBackground = p.tekst,
    surface = p.bakgrunn, onSurface = p.tekst,
    surfaceVariant = p.kort2, onSurfaceVariant = p.dempet,
    surfaceContainerLowest = p.bakgrunn, surfaceContainerLow = p.kort,
    surfaceContainer = p.kort, surfaceContainerHigh = p.kort2, surfaceContainerHighest = p.kort2,
    inverseSurface = p.tekst, inverseOnSurface = p.bakgrunn, inversePrimary = p.ferdigRad,
    outline = p.dempet, outlineVariant = p.linje,
)

/** Store, tydelige tall (som i Hevy). */
private val Typo = Typography().let { t ->
    t.copy(
        displayLarge = t.displayLarge.copy(fontWeight = FontWeight.Bold),
        displayMedium = t.displayMedium.copy(fontWeight = FontWeight.Bold),
        headlineLarge = t.headlineLarge.copy(fontWeight = FontWeight.Bold),
        headlineMedium = t.headlineMedium.copy(fontWeight = FontWeight.Bold, fontSize = 26.sp),
        titleLarge = t.titleLarge.copy(fontWeight = FontWeight.Bold),
        titleMedium = t.titleMedium.copy(fontWeight = FontWeight.SemiBold),
    )
}

@Composable
fun LoftTema(innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current
    remember { Fargetema.last(ctx) }
    val tema by Fargetema.valgt.collectAsState()
    val p = tema.palett
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = !p.mork }
    }
    CompositionLocalProvider(LocalPalett provides p) {
        MaterialTheme(colorScheme = skjema(p), typography = Typo, content = innhold)
    }
}
