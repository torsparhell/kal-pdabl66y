package no.sparhell.hard75

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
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
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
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
    /** Tegn skogsilhuett, stjernehimmel og fullmåne bak alle hovedskjermer. */
    val tegning: Boolean = false,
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

val CreepyCute = Palett(
    bakgrunn = Color(0xFF05070F), kort = Color(0xFF0F1426), kort2 = Color(0xFF1B2240),
    aksent = Color(0xFFC4263F), paAksent = Color(0xFFFFF4F5), aksent2 = Color(0xFF7C95E8),
    tekst = Color(0xFFF5ECF0), dempet = Color(0xFFB3AFC8), linje = Color(0xFF1B2240), tegning = true,
)

val Lyst = Palett(
    bakgrunn = Color(0xFFF6F7F2), kort = Color(0xFFFFFFFF), kort2 = Color(0xFFE9ECE3),
    aksent = Color(0xFF4E6B00), paAksent = Color(0xFFFFFFFF), aksent2 = Color(0xFF0F6E56),
    tekst = Color(0xFF15181B), dempet = Color(0xFF5E656D), linje = Color(0xFFE0E3DA), mork = false,
)

/** Temaene under Profil › Tema. Søt goth er standard første gang appen åpnes (Tor 14.12.2026). */
enum class Tema(val tekst: String, val beskrivelse: String, val palett: Palett) {
    CREEPY_CUTE("Creepy-cute", "Svart, mørk rød og mørk blå med skog, stjerner og fullmåne.", CreepyCute),
    SOT_GOTH("Søt goth", "Nesten svart med rosa og lilla.", SotGoth),
    MORK_LIME("Mørk lime", "Mørk bakgrunn med lime aksent.", MorkLime),
    LYST("Lyst", "Lys bakgrunn med grønn aksent.", Lyst),
}

val LocalPalett = staticCompositionLocalOf { SotGoth }
/** Pynt (skaller med sløyfe, flaggermus, spøkelser og hjerter) er på. */
val LocalPynt = staticCompositionLocalOf { false }

object Fargetema {
    private val _valgt = MutableStateFlow(Tema.CREEPY_CUTE)
    val valgt: StateFlow<Tema> = _valgt
    private val _pynt = MutableStateFlow(true)
    val pynt: StateFlow<Boolean> = _pynt
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    fun last(ctx: Context): Tema {
        // Creepy-cute er standard (Elisabeth ba om det 15.12.2026); første start etter oppdateringen setter det én gang.
        if (!prefs(ctx).getBoolean("creepy_satt", false)) prefs(ctx).edit().putString("tema", Tema.CREEPY_CUTE.name).putBoolean("creepy_satt", true).commit()
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: Tema.CREEPY_CUTE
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
        MaterialTheme(colorScheme = skjema(p), typography = Typo) {
            // Samme struktur for alle temaer, ellers nullstilles fane og sider når temaet byttes.
            Box(Modifier.fillMaxSize().background(p.bakgrunn)) {
                if (p.tegning) SkogBakgrunn(Modifier.fillMaxSize())
                innhold()
            }
        }
    }
}

// ---------- Pynt: egne, originale figurer tegnet i Canvas (ingen kjente figurer) ----------

enum class Figur { SKALLE, FLAGGERMUS, SPOKELSE, HJERTE, VAMPYR, CHIBI_FLAGGERMUS }

/** En liten søt figur. Skallen har rosa sløyfe. */
@Composable
fun PyntFigur(figur: Figur, storrelse: Dp, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    val beskrivelse = when (figur) { Figur.VAMPYR -> "Chibi-vampyr"; Figur.CHIBI_FLAGGERMUS -> "Chibi-flaggermus"; else -> null }
    val sem = if (beskrivelse != null) Modifier.semantics { contentDescription = beskrivelse } else Modifier
    Canvas(modifier.size(storrelse).then(sem)) {
        val c = Offset(size.width / 2, size.height / 2); val r = size.minDimension / 2
        when (figur) {
            Figur.SKALLE -> skalle(c, r, p.tekst, p.bakgrunn, p.aksent)
            Figur.FLAGGERMUS -> flaggermus(c, r, p.aksent2)
            Figur.SPOKELSE -> spokelse(c, r, p.tekst, p.bakgrunn)
            Figur.HJERTE -> hjerte(c, r, p.aksent)
            Figur.VAMPYR -> chibiVampyr(c, r)
            Figur.CHIBI_FLAGGERMUS -> chibiFlaggermus(c, r)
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

// ---------- Creepy-cute: bakgrunn og chibi-figurer ----------

/** Stjernehimmel, fullmåne og silhuett av mørk granskog. Tegnet i kode, rolig nok til at kort og tekst er lesbare. */
@Composable
fun SkogBakgrunn(modifier: Modifier = Modifier) {
    Canvas(modifier.semantics { contentDescription = "Bakgrunn: silhuett av mørk skog, stjernehimmel og fullmåne" }) {
        val b = size.width; val h = size.height
        drawRect(Brush.verticalGradient(listOf(Color(0xFF03040A), Color(0xFF0A1230), Color(0xFF16204A)), 0f, h))
        var s = 12345L
        fun tilfeldig(): Float { s = (s * 1103515245L + 12345L) and 0x7fffffffL; return (s % 10000L) / 10000f }
        repeat(70) {
            val x = tilfeldig() * b; val y = tilfeldig() * h * 0.7f; val st = 0.6f + tilfeldig() * 1.6f
            drawCircle(Color(0xFFF5EFD8).copy(alpha = 0.35f + tilfeldig() * 0.5f), st.dp.toPx() * 0.7f, Offset(x, y))
        }
        // Fullmåne med glød over skogen.
        val m = Offset(b * 0.68f, h * 0.60f); val mr = b * 0.15f
        drawCircle(Brush.radialGradient(listOf(Color(0x55F2E8C8), Color(0x00F2E8C8)), m, mr * 2.6f), mr * 2.6f, m)
        drawCircle(Color(0xFFF3ECCF), mr, m)
        drawCircle(Color(0xFFE0D6B4), mr * 0.2f, Offset(m.x - mr * 0.35f, m.y - mr * 0.25f))
        drawCircle(Color(0xFFE0D6B4), mr * 0.13f, Offset(m.x + mr * 0.3f, m.y + mr * 0.2f))
        drawCircle(Color(0xFFE0D6B4), mr * 0.1f, Offset(m.x + mr * 0.15f, m.y - mr * 0.5f))
        // To lag med graner (bakerste lysere, fremste nesten svart).
        fun lag(farge: Color, bunn: Float, hoyde: Float, bredde: Float, frø: Long) {
            var q = frø
            fun r(): Float { q = (q * 1103515245L + 12345L) and 0x7fffffffL; return (q % 1000L) / 1000f }
            drawRect(farge, Offset(0f, bunn - 6.dp.toPx()), Size(b, h - bunn + 6.dp.toPx()))
            var x = -bredde / 2
            while (x < b + bredde) {
                val th = hoyde * (0.6f + r() * 0.6f); val tb = bredde * (0.8f + r() * 0.4f)
                for (i in 0 until 4) {
                    val topp = bunn - th + th * 0.18f * i * 1.2f
                    val sb = tb * (0.45f + 0.18f * i)
                    drawPath(Path().apply {
                        moveTo(x, topp - th * 0.18f); lineTo(x - sb / 2, topp + th * 0.3f); lineTo(x + sb / 2, topp + th * 0.3f); close()
                    }, farge)
                }
                drawRect(farge, Offset(x - 2.dp.toPx(), bunn - 4.dp.toPx()), Size(4.dp.toPx(), 8.dp.toPx()))
                x += tb * 0.62f
            }
        }
        lag(Color(0xFF0B1126), h * 0.86f, h * 0.20f, 56.dp.toPx(), 7L)
        lag(Color(0xFF020308), h * 0.93f, h * 0.17f, 46.dp.toPx(), 99L)
    }
}

private val HudFarge = Color(0xFFF4DDE0)

/** Chibi-vampyr: stort hode, store øyne, runde kinn, små hoggtenner og rød kappe. */
fun DrawScope.chibiVampyr(c: Offset, r: Float) {
    // Kappe bak.
    drawPath(Path().apply {
        moveTo(c.x - r * 0.95f, c.y + r * 0.95f); lineTo(c.x - r * 0.5f, c.y + r * 0.1f)
        lineTo(c.x + r * 0.5f, c.y + r * 0.1f); lineTo(c.x + r * 0.95f, c.y + r * 0.95f); close()
    }, Color(0xFF8E1630))
    drawPath(Path().apply {
        moveTo(c.x - r * 0.55f, c.y + r * 0.95f); lineTo(c.x - r * 0.28f, c.y + r * 0.45f)
        lineTo(c.x + r * 0.28f, c.y + r * 0.45f); lineTo(c.x + r * 0.55f, c.y + r * 0.95f); close()
    }, Color(0xFF1B2240))
    // Hode.
    val hc = Offset(c.x, c.y - r * 0.12f); val hr = r * 0.66f
    drawCircle(HudFarge, hr, hc)
    // Svart hår med spiss lugg.
    drawArc(Color(0xFF0A0A14), 180f, 180f, true, Offset(hc.x - hr, hc.y - hr), Size(hr * 2, hr * 2))
    drawPath(Path().apply {
        moveTo(hc.x - hr, hc.y); lineTo(hc.x - hr * 0.55f, hc.y - hr * 0.1f); lineTo(hc.x - hr * 0.3f, hc.y - hr * 0.5f)
        lineTo(hc.x, hc.y - hr * 0.05f); lineTo(hc.x + hr * 0.3f, hc.y - hr * 0.5f); lineTo(hc.x + hr * 0.55f, hc.y - hr * 0.1f)
        lineTo(hc.x + hr, hc.y); lineTo(hc.x + hr, hc.y - hr * 0.2f); lineTo(hc.x - hr, hc.y - hr * 0.2f); close()
    }, Color(0xFF0A0A14))
    // Store øyne med glans.
    for (sx in listOf(-1f, 1f)) {
        val e = Offset(hc.x + sx * hr * 0.4f, hc.y + hr * 0.2f)
        drawCircle(Color(0xFF12101C), hr * 0.23f, e)
        drawCircle(Color(0xFFD62A4A), hr * 0.13f, Offset(e.x, e.y + hr * 0.05f))
        drawCircle(Color.White, hr * 0.08f, Offset(e.x - hr * 0.07f, e.y - hr * 0.08f))
        drawCircle(Color(0xFFFF8FA3).copy(alpha = 0.7f), hr * 0.14f, Offset(hc.x + sx * hr * 0.66f, hc.y + hr * 0.55f))
    }
    // Munn med to små hoggtenner.
    val mu = Offset(hc.x, hc.y + hr * 0.6f)
    drawArc(Color(0xFF5A1020), 0f, 180f, false, Offset(mu.x - hr * 0.16f, mu.y - hr * 0.1f), Size(hr * 0.32f, hr * 0.2f), style = Stroke(hr * 0.05f, cap = StrokeCap.Round))
    for (sx in listOf(-1f, 1f)) drawPath(Path().apply {
        moveTo(mu.x + sx * hr * 0.13f - hr * 0.05f, mu.y + hr * 0.04f); lineTo(mu.x + sx * hr * 0.13f + hr * 0.05f, mu.y + hr * 0.04f)
        lineTo(mu.x + sx * hr * 0.13f, mu.y + hr * 0.2f); close()
    }, Color.White)
    // Kappekrage.
    drawPath(Path().apply {
        moveTo(c.x - r * 0.5f, c.y + r * 0.1f); lineTo(c.x - r * 0.15f, c.y + r * 0.32f); lineTo(c.x - r * 0.4f, c.y + r * 0.5f); close()
    }, Color(0xFFC4263F))
    drawPath(Path().apply {
        moveTo(c.x + r * 0.5f, c.y + r * 0.1f); lineTo(c.x + r * 0.15f, c.y + r * 0.32f); lineTo(c.x + r * 0.4f, c.y + r * 0.5f); close()
    }, Color(0xFFC4263F))
}

/** Chibi-flaggermus: rund kropp, store øyne, små hoggtenner og vinger. */
fun DrawScope.chibiFlaggermus(c: Offset, r: Float) {
    val vinge = Color(0xFF3B4A8F); val kropp = Color(0xFF262B52)
    for (sx in listOf(-1f, 1f)) {
        drawPath(Path().apply {
            moveTo(c.x + sx * r * 0.3f, c.y - r * 0.1f)
            quadraticTo(c.x + sx * r * 0.75f, c.y - r * 0.85f, c.x + sx * r, c.y - r * 0.2f)
            quadraticTo(c.x + sx * r * 0.82f, c.y + r * 0.05f, c.x + sx * r * 0.7f, c.y + r * 0.35f)
            quadraticTo(c.x + sx * r * 0.55f, c.y + r * 0.1f, c.x + sx * r * 0.4f, c.y + r * 0.35f)
            quadraticTo(c.x + sx * r * 0.35f, c.y + r * 0.15f, c.x + sx * r * 0.25f, c.y + r * 0.3f)
            close()
        }, vinge)
        drawPath(Path().apply {
            moveTo(c.x + sx * r * 0.18f, c.y - r * 0.35f); lineTo(c.x + sx * r * 0.34f, c.y - r * 0.78f); lineTo(c.x + sx * r * 0.42f, c.y - r * 0.3f); close()
        }, kropp)
    }
    drawCircle(kropp, r * 0.46f, Offset(c.x, c.y + r * 0.02f))
    for (sx in listOf(-1f, 1f)) {
        val e = Offset(c.x + sx * r * 0.2f, c.y - r * 0.02f)
        drawCircle(Color.White, r * 0.13f, e)
        drawCircle(Color(0xFFC4263F), r * 0.08f, Offset(e.x, e.y + r * 0.01f))
        drawCircle(Color.White, r * 0.035f, Offset(e.x - r * 0.03f, e.y - r * 0.04f))
        drawCircle(Color(0xFFFF8FA3).copy(alpha = 0.6f), r * 0.07f, Offset(c.x + sx * r * 0.33f, c.y + r * 0.2f))
        drawPath(Path().apply {
            moveTo(c.x + sx * r * 0.09f - r * 0.035f, c.y + r * 0.22f); lineTo(c.x + sx * r * 0.09f + r * 0.035f, c.y + r * 0.22f)
            lineTo(c.x + sx * r * 0.09f, c.y + r * 0.34f); close()
        }, Color.White)
    }
}
