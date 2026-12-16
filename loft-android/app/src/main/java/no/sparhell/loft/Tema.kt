package no.sparhell.loft

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.Modifier
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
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
    /** Andre aksentfarge (lilla i søt goth). */
    val aksent2: Color = aksent,
    /** Søt goth: hjerte i stedet for flamme, sløyfeskalle på rekordkortet, og pynt når den er slått på. */
    val goth: Boolean = false,
    /** Creepy-cute: skogsilhuett, stjernehimmel og fullmåne tegnes bak alle skjermer, og flatene er gjennomsiktige. */
    val tegning: Boolean = false,
) {
    /** Fargen på hele skjermflater: gjennomsiktig når bakgrunnen tegnes av [SkogBakgrunn]. */
    val flate: Color get() = if (tegning) Color.Transparent else bakgrunn
}

val MorkLime = Palett(
    bakgrunn = Color(0xFF121417), kort = Color(0xFF1D2126), kort2 = Color(0xFF2A2F36),
    aksent = Color(0xFFC6F432), paAksent = Color(0xFF121417), tekst = Color(0xFFF2F4F5), dempet = Color(0xFF8A9199),
    ferdigRad = Color(0xFF1E3A1A), delvis = Color(0xFF5E7A1C), linje = Color(0xFF2A2F36),
)

val SotGoth = Palett(
    bakgrunn = Color(0xFF0C0810), kort = Color(0xFF1C1224), kort2 = Color(0xFF2A1A34),
    aksent = Color(0xFFFFA8D8), paAksent = Color(0xFF3A0A2C), tekst = Color(0xFFF6E4F2), dempet = Color(0xFFB89AB4),
    ferdigRad = Color(0xFF3A1636), delvis = Color(0xFF7A2A68), linje = Color(0xFF2A1A34),
    aksent2 = Color(0xFFC8A0FF), goth = true,
)

val CreepyCute = Palett(
    bakgrunn = Color(0xFF05070F), kort = Color(0xFF0F1426), kort2 = Color(0xFF1B2240),
    aksent = Color(0xFFC4263F), paAksent = Color(0xFFFFF4F5), tekst = Color(0xFFF5ECF0), dempet = Color(0xFFB3AFC8),
    ferdigRad = Color(0xFF3A1226), delvis = Color(0xFF8A2A44), linje = Color(0xFF1B2240),
    aksent2 = Color(0xFF7C95E8), tegning = true,
)

val Lyst = Palett(
    bakgrunn = Color(0xFFF5F6F3), kort = Color(0xFFFFFFFF), kort2 = Color(0xFFE9ECE6),
    aksent = Color(0xFF4E7A00), paAksent = Color(0xFFFFFFFF), tekst = Color(0xFF15181B), dempet = Color(0xFF5F6670),
    ferdigRad = Color(0xFFE2F1C6), delvis = Color(0xFFB7D77E), linje = Color(0xFFDDE1DA), mork = false,
)

/** Temaene hun kan velge under Profil › Tema. Søt goth er standard første gang appen åpnes (Tor 15.12.2026). */
enum class Tema(val tekst: String, val beskrivelse: String, val palett: Palett) {
    SOT_GOTH("Søt goth", "Svart, rosa og lilla med søte skaller, flaggermus og hjerter.", SotGoth),
    CREEPY_CUTE("Creepy-cute", "Svart, mørk rød og mørk blå med skog, stjerner, fullmåne og søte flaggermus.", CreepyCute),
    MORK_LIME("Mørk lime", "Mørk bakgrunn med lime aksent.", MorkLime),
    LYST("Lyst", "Lys bakgrunn med grønn aksent.", Lyst),
}

val LocalPalett = staticCompositionLocalOf { MorkLime }

object Fargetema {
    private val _valgt = MutableStateFlow(Tema.SOT_GOTH)
    val valgt: StateFlow<Tema> = _valgt
    private val _pynt = MutableStateFlow(true)
    /** «Pynt (skaller, flaggermus)» – tegningene i søt goth. På som standard. */
    val pynt: StateFlow<Boolean> = _pynt
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun last(ctx: Context): Tema {
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: Tema.SOT_GOTH
        _valgt.value = t
        _pynt.value = prefs(ctx).getBoolean("pynt", true)
        return t
    }

    fun settPynt(ctx: Context, paa: Boolean) {
        prefs(ctx).edit().putBoolean("pynt", paa).apply()
        _pynt.value = paa
    }

    fun sett(ctx: Context, t: Tema) {
        prefs(ctx).edit().putString("tema", t.name).apply()
        _valgt.value = t
    }
}

private fun skjema(p: Palett) = if (p.mork) morkSkjema(p) else lysSkjema(p)

private fun lysSkjema(p: Palett) = lightColorScheme(
    primary = p.aksent, onPrimary = p.paAksent,
    primaryContainer = p.kort2, onPrimaryContainer = p.tekst,
    secondary = p.dempet, onSecondary = p.kort,
    secondaryContainer = p.kort2, onSecondaryContainer = p.tekst,
    tertiary = p.aksent2, onTertiary = p.paAksent,
    tertiaryContainer = p.delvis, onTertiaryContainer = p.tekst,
    background = p.bakgrunn, onBackground = p.tekst,
    surface = p.bakgrunn, onSurface = p.tekst,
    surfaceVariant = p.kort2, onSurfaceVariant = p.dempet,
    surfaceContainerLowest = p.kort, surfaceContainerLow = p.kort,
    surfaceContainer = p.kort, surfaceContainerHigh = p.kort2, surfaceContainerHighest = p.kort2,
    inverseSurface = p.tekst, inverseOnSurface = p.bakgrunn, inversePrimary = p.ferdigRad,
    outline = p.dempet, outlineVariant = p.linje,
)

private fun morkSkjema(p: Palett) = darkColorScheme(
    primary = p.aksent, onPrimary = p.paAksent,
    primaryContainer = p.kort2, onPrimaryContainer = p.tekst,
    secondary = p.dempet, onSecondary = p.bakgrunn,
    secondaryContainer = p.kort2, onSecondaryContainer = p.tekst,
    tertiary = p.aksent2, onTertiary = p.paAksent,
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
        MaterialTheme(colorScheme = skjema(p), typography = Typo) {
            CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides p.tekst) {
                Box(Modifier.fillMaxSize().background(p.bakgrunn)) {
                    if (p.tegning) SkogBakgrunn(Modifier.fillMaxSize())
                    innhold()
                }
            }
        }
    }
}
