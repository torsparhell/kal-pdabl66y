package no.sparhell.hard75

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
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
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.view.WindowCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Fargene i et tema. Skjermene bruker bare [LocalPalett] og MaterialTheme, aldri faste farger. */
data class Palett(
    val bakgrunn: Color,
    val kort: Color,
    val kort2: Color,
    val aksent: Color,
    val paAksent: Color,
    /** Andre aksent (lilla i søt goth). */
    val aksent2: Color,
    val tekst: Color,
    val dempet: Color,
    val linje: Color,
    val mork: Boolean = true,
)

val MorkLime = Palett(
    bakgrunn = Color(0xFF121417), kort = Color(0xFF1D2126), kort2 = Color(0xFF2A2F36),
    aksent = Color(0xFFC6F432), paAksent = Color(0xFF121417), aksent2 = Color(0xFF9FE1CB),
    tekst = Color(0xFFF2F4F5), dempet = Color(0xFF8A9199), linje = Color(0xFF2A2F36),
)

val SotGoth = Palett(
    bakgrunn = Color(0xFF0C0810), kort = Color(0xFF1C1224), kort2 = Color(0xFF2A1A34),
    aksent = Color(0xFFFFA8D8), paAksent = Color(0xFF3A0A2C), aksent2 = Color(0xFFC8A0FF),
    tekst = Color(0xFFF6E4F2), dempet = Color(0xFFB89AB4), linje = Color(0xFF2A1A34),
)

val Lyst = Palett(
    bakgrunn = Color(0xFFF6F7F2), kort = Color(0xFFFFFFFF), kort2 = Color(0xFFE9ECE3),
    aksent = Color(0xFF4E6B00), paAksent = Color(0xFFFFFFFF), aksent2 = Color(0xFF0F6E56),
    tekst = Color(0xFF15181B), dempet = Color(0xFF5E656D), linje = Color(0xFFE0E3DA), mork = false,
)

/** Temaene under Profil › Tema. Søt goth er standard første gang appen åpnes (Tor 14.12.2026). */
enum class Tema(val tekst: String, val beskrivelse: String, val palett: Palett) {
    SOT_GOTH("Søt goth", "Nesten svart med rosa og lilla.", SotGoth),
    MORK_LIME("Mørk lime", "Mørk bakgrunn med lime aksent.", MorkLime),
    LYST("Lyst", "Lys bakgrunn med grønn aksent.", Lyst),
}

val LocalPalett = staticCompositionLocalOf { SotGoth }
/** Pynt (skaller med sløyfe, flaggermus, spøkelser og hjerter) er på. */
val LocalPynt = staticCompositionLocalOf { false }

object Fargetema {
    private val _valgt = MutableStateFlow(Tema.SOT_GOTH)
    val valgt: StateFlow<Tema> = _valgt
    private val _pynt = MutableStateFlow(true)
    val pynt: StateFlow<Boolean> = _pynt
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun last(ctx: Context): Tema {
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: Tema.SOT_GOTH
        _valgt.value = t
        _pynt.value = prefs(ctx).getBoolean("pynt", true)
        return t
    }

    fun sett(ctx: Context, t: Tema) { prefs(ctx).edit().putString("tema", t.name).apply(); _valgt.value = t }
    fun settPynt(ctx: Context, pa: Boolean) { prefs(ctx).edit().putBoolean("pynt", pa).apply(); _pynt.value = pa }
}

private fun skjema(p: Palett) = (if (p.mork) darkColorScheme() else lightColorScheme()).copy(
    primary = p.aksent, onPrimary = p.paAksent,
    primaryContainer = p.kort2, onPrimaryContainer = p.tekst,
    secondary = p.aksent2, onSecondary = p.bakgrunn,
    secondaryContainer = p.kort2, onSecondaryContainer = p.tekst,
    tertiary = p.aksent2, onTertiary = p.bakgrunn,
    tertiaryContainer = p.kort2, onTertiaryContainer = p.tekst,
    background = p.bakgrunn, onBackground = p.tekst,
    surface = p.bakgrunn, onSurface = p.tekst,
    surfaceVariant = p.kort2, onSurfaceVariant = p.dempet,
    surfaceContainerLowest = p.bakgrunn, surfaceContainerLow = p.kort,
    surfaceContainer = p.kort, surfaceContainerHigh = p.kort2, surfaceContainerHighest = p.kort2,
    inverseSurface = p.tekst, inverseOnSurface = p.bakgrunn, inversePrimary = p.aksent,
    outline = p.dempet, outlineVariant = p.linje,
)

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
fun Hard75Tema(innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current
    remember { Fargetema.last(ctx) }
    val tema by Fargetema.valgt.collectAsState()
    val pynt by Fargetema.pynt.collectAsState()
    val p = tema.palett
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = !p.mork }
    }
    CompositionLocalProvider(LocalPalett provides p, LocalPynt provides pynt) {
        MaterialTheme(colorScheme = skjema(p), typography = Typo, content = innhold)
    }
}

// ---------- Pynt: egne, originale figurer tegnet i Canvas (ingen kjente figurer) ----------

enum class Figur { SKALLE, FLAGGERMUS, SPOKELSE, HJERTE }

/** En liten søt figur. Skallen har rosa sløyfe. */
@Composable
fun PyntFigur(figur: Figur, storrelse: Dp, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier.size(storrelse)) {
        val c = Offset(size.width / 2, size.height / 2); val r = size.minDimension / 2
        when (figur) {
            Figur.SKALLE -> skalle(c, r, p.tekst, p.bakgrunn, p.aksent)
            Figur.FLAGGERMUS -> flaggermus(c, r, p.aksent2)
            Figur.SPOKELSE -> spokelse(c, r, p.tekst, p.bakgrunn)
            Figur.HJERTE -> hjerte(c, r, p.aksent)
        }
    }
}

fun DrawScope.hjerte(c: Offset, r: Float, farge: Color) {
    val path = Path().apply {
        moveTo(c.x, c.y + r * 0.8f)
        cubicTo(c.x - r * 1.3f, c.y - r * 0.1f, c.x - r * 0.6f, c.y - r * 1.0f, c.x, c.y - r * 0.35f)
        cubicTo(c.x + r * 0.6f, c.y - r * 1.0f, c.x + r * 1.3f, c.y - r * 0.1f, c.x, c.y + r * 0.8f)
        close()
    }
    drawPath(path, farge)
}

fun DrawScope.skalle(c: Offset, r: Float, ben: Color, hull: Color, sloyfe: Color) {
    // Rundt hode og smal kjeve, store runde øyne (søt, ikke skummel).
    drawCircle(ben, r * 0.62f, Offset(c.x, c.y - r * 0.08f))
    drawRoundRect(ben, Offset(c.x - r * 0.34f, c.y + r * 0.25f), Size(r * 0.68f, r * 0.42f), CornerRadius(r * 0.14f))
    drawCircle(hull, r * 0.17f, Offset(c.x - r * 0.24f, c.y - r * 0.05f))
    drawCircle(hull, r * 0.17f, Offset(c.x + r * 0.24f, c.y - r * 0.05f))
    drawCircle(ben, r * 0.05f, Offset(c.x - r * 0.19f, c.y - r * 0.1f))
    drawCircle(ben, r * 0.05f, Offset(c.x + r * 0.29f, c.y - r * 0.1f))
    val nese = Path().apply { moveTo(c.x, c.y + r * 0.1f); lineTo(c.x - r * 0.07f, c.y + r * 0.22f); lineTo(c.x + r * 0.07f, c.y + r * 0.22f); close() }
    drawPath(nese, hull)
    for (i in -1..1) drawLine(hull, Offset(c.x + i * r * 0.14f, c.y + r * 0.42f), Offset(c.x + i * r * 0.14f, c.y + r * 0.62f), strokeWidth = r * 0.05f)
    // Sløyfe på toppen til høyre.
    val s = Offset(c.x + r * 0.38f, c.y - r * 0.58f); val b = r * 0.26f
    drawPath(Path().apply { moveTo(s.x, s.y); lineTo(s.x - b, s.y - b * 0.7f); lineTo(s.x - b, s.y + b * 0.7f); close() }, sloyfe)
    drawPath(Path().apply { moveTo(s.x, s.y); lineTo(s.x + b, s.y - b * 0.7f); lineTo(s.x + b, s.y + b * 0.7f); close() }, sloyfe)
    drawCircle(sloyfe, b * 0.32f, s)
}

fun DrawScope.flaggermus(c: Offset, r: Float, farge: Color) {
    drawCircle(farge, r * 0.28f, c)
    val venstre = Path().apply {
        moveTo(c.x - r * 0.2f, c.y - r * 0.1f)
        quadraticTo(c.x - r * 0.7f, c.y - r * 0.6f, c.x - r, c.y - r * 0.15f)
        quadraticTo(c.x - r * 0.75f, c.y + r * 0.05f, c.x - r * 0.6f, c.y + r * 0.3f)
        quadraticTo(c.x - r * 0.45f, c.y + r * 0.1f, c.x - r * 0.2f, c.y + r * 0.2f)
        close()
    }
    drawPath(venstre, farge)
    val hoyre = Path().apply {
        moveTo(c.x + r * 0.2f, c.y - r * 0.1f)
        quadraticTo(c.x + r * 0.7f, c.y - r * 0.6f, c.x + r, c.y - r * 0.15f)
        quadraticTo(c.x + r * 0.75f, c.y + r * 0.05f, c.x + r * 0.6f, c.y + r * 0.3f)
        quadraticTo(c.x + r * 0.45f, c.y + r * 0.1f, c.x + r * 0.2f, c.y + r * 0.2f)
        close()
    }
    drawPath(hoyre, farge)
    drawPath(Path().apply { moveTo(c.x - r * 0.2f, c.y - r * 0.15f); lineTo(c.x - r * 0.12f, c.y - r * 0.42f); lineTo(c.x - r * 0.04f, c.y - r * 0.2f); close() }, farge)
    drawPath(Path().apply { moveTo(c.x + r * 0.2f, c.y - r * 0.15f); lineTo(c.x + r * 0.12f, c.y - r * 0.42f); lineTo(c.x + r * 0.04f, c.y - r * 0.2f); close() }, farge)
}

fun DrawScope.spokelse(c: Offset, r: Float, farge: Color, oyne: Color) {
    val kropp = Path().apply {
        moveTo(c.x - r * 0.55f, c.y + r * 0.7f)
        lineTo(c.x - r * 0.55f, c.y - r * 0.1f)
        cubicTo(c.x - r * 0.55f, c.y - r * 0.9f, c.x + r * 0.55f, c.y - r * 0.9f, c.x + r * 0.55f, c.y - r * 0.1f)
        lineTo(c.x + r * 0.55f, c.y + r * 0.7f)
        quadraticTo(c.x + r * 0.37f, c.y + r * 0.5f, c.x + r * 0.18f, c.y + r * 0.7f)
        quadraticTo(c.x, c.y + r * 0.5f, c.x - r * 0.18f, c.y + r * 0.7f)
        quadraticTo(c.x - r * 0.37f, c.y + r * 0.5f, c.x - r * 0.55f, c.y + r * 0.7f)
        close()
    }
    drawPath(kropp, farge)
    drawCircle(oyne, r * 0.09f, Offset(c.x - r * 0.18f, c.y - r * 0.15f))
    drawCircle(oyne, r * 0.09f, Offset(c.x + r * 0.18f, c.y - r * 0.15f))
    drawCircle(oyne, r * 0.06f, Offset(c.x, c.y + r * 0.08f))
}
