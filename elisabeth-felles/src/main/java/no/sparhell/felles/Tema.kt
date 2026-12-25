package no.sparhell.felles

import android.app.Activity
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.Alignment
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
import kotlinx.coroutines.launch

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

// Temaene fra Vaner (22.12.2026), med de samme fargene, så hun kan ha samme tema i alle appene.
val Kawaii = Palett(
    bakgrunn = Color(0xFF0C0810), kort = Color(0xFF1C1224), kort2 = Color(0xFF2A1A34),
    aksent = Color(0xFFFFA8D8), paAksent = Color(0xFF4A0A38), aksent2 = Color(0xFFD8B8F0),
    tekst = Color(0xFFF6E4F2), dempet = Color(0xFFDEC4DA), linje = Color(0xFF38224A),
)
val Halloween = Palett(
    bakgrunn = Color(0xFF0A0710), kort = Color(0xFF191122), kort2 = Color(0xFF261A32),
    aksent = Color(0xFFFFA64D), paAksent = Color(0xFF3C1C00), aksent2 = Color(0xFFB890F0),
    tekst = Color(0xFFF2E8F6), dempet = Color(0xFFD4C4DC), linje = Color(0xFF32224A),
)
val Stjernehimmel = Palett(
    bakgrunn = Color(0xFF0A0E24), kort = Color(0xFF161C3E), kort2 = Color(0xFF202748),
    aksent = Color(0xFFB8C4FF), paAksent = Color(0xFF0F1A5C), aksent2 = Color(0xFFD8B8F8),
    tekst = Color(0xFFE4E6F8), dempet = Color(0xFFC4C8E0), linje = Color(0xFF2A3256),
)
val MorkLilla = Palett(
    bakgrunn = Color(0xFF130F18), kort = Color(0xFF1F1A26), kort2 = Color(0xFF2A2433),
    aksent = Color(0xFFD0B8F0), paAksent = Color(0xFF2F1458), aksent2 = Color(0xFFE8B8D0),
    tekst = Color(0xFFE8E0EC), dempet = Color(0xFFCBC3D0), linje = Color(0xFF352E40),
)
val Gronn = Palett(
    bakgrunn = Color(0xFFF7FBF1), kort = Color(0xFFEBEFE6), kort2 = Color(0xFFE0E4DA),
    aksent = Color(0xFF3B6939), paAksent = Color(0xFFFFFFFF), aksent2 = Color(0xFF39656B),
    tekst = Color(0xFF181D17), dempet = Color(0xFF424940), linje = Color(0xFFC2C9BD), mork = false,
)

/** Temaene under Profil › Tema. Søt goth er standard første gang appen åpnes (Tor 14.12.2026). */
enum class Tema(val tekst: String, val beskrivelse: String, val palett: Palett) {
    CREEPY_CUTE("Creepy-cute", "Svart, mørk rød og mørk blå med skog, stjerner og fullmåne.", CreepyCute),
    SOT_GOTH("Søt goth", "Nesten svart med rosa og lilla.", SotGoth),
    MORK_LIME("Mørk lime", "Mørk bakgrunn med lime aksent.", MorkLime),
    LYST("Lyst", "Lys bakgrunn med grønn aksent.", Lyst),
    // Navnene er de samme som i Vaner, så «Samme tema i alle appene» kan bruke dem på tvers.
    KAWAII("Kawaii", "Rosa og lilla på svart.", Kawaii),
    HALLOWEEN("Halloween", "Svart, lilla og oransje.", Halloween),
    STJERNE("Stjernehimmel", "Mørk blå og lilla.", Stjernehimmel),
    LILLA("Mørk lilla", "Mørk med lilla aksent.", MorkLilla),
    GROENN("Grønn", "Lys og grønn, som i Vaner.", Gronn),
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
        // Løft og Vaner ([AppInfo.beholdTema]) beholder det hun hadde valgt.
        if (!prefs(ctx).getBoolean("creepy_satt", false)) prefs(ctx).edit().apply {
            if (!AppInfo.beholdTema || !prefs(ctx).contains("tema")) putString("tema", AppInfo.standardTema.name)
        }.putBoolean("creepy_satt", true).commit()
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: AppInfo.standardTema
        _valgt.value = t
        _pynt.value = prefs(ctx).getBoolean("pynt", true)
        return t
    }

    fun sett(ctx: Context, t: Tema) { settLokalt(ctx, t, _pynt.value); FellesTema.valgt(ctx) }
    fun settPynt(ctx: Context, pa: Boolean) { settLokalt(ctx, _valgt.value, pa); FellesTema.valgt(ctx) }

    /** Bare på denne telefonen, i denne appen. */
    internal fun settLokalt(ctx: Context, t: Tema, pynt: Boolean) {
        // creepy_satt: valget er hennes, så «standard første gang» i [last] ikke bytter det tilbake.
        prefs(ctx).edit().putString("tema", t.name).putBoolean("pynt", pynt).putBoolean("creepy_satt", true).apply()
        _valgt.value = t; _pynt.value = pynt
    }
}

/**
 * «Samme tema i alle appene» (22.12.2026). Valget ligger i kontoen hennes (trening_data, app = felles) som
 * {"paa","tema","pynt","tid"}; den nyeste vinner. AV til hun selv slår det på, og da endrer ingen app seg.
 * Hver app på denne modulen spør når den åpnes, og følger etter når det er på. En app som ikke kjenner temaet, beholder sitt.
 */
object FellesTema {
    private val _paa = MutableStateFlow(false)
    val paa: StateFlow<Boolean> = _paa
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("felles_tema", Context.MODE_PRIVATE)
    fun last(ctx: Context) { _paa.value = prefs(ctx).getBoolean("paa", false) }

    fun sett(ctx: Context, pa: Boolean) { lagre(ctx, pa, System.currentTimeMillis(), true); send(ctx) }

    /** Hun byttet tema eller pynt i denne appen. */
    internal fun valgt(ctx: Context) { if (prefs(ctx).getBoolean("paa", false)) { lagre(ctx, true, System.currentTimeMillis(), true); send(ctx) } }

    /** Ny konto på telefonen: valget følger kontoen, ikke telefonen. */
    fun glem(ctx: Context) { prefs(ctx).edit().clear().apply(); _paa.value = false }

    private fun lagre(ctx: Context, pa: Boolean, tid: Long, usendt: Boolean) {
        prefs(ctx).edit().putBoolean("paa", pa).putLong("tid", tid).putBoolean("usendt", usendt).apply(); _paa.value = pa
    }

    private fun send(ctx: Context) { val c = ctx.applicationContext; Konto.scope.launch { synk(c) } }

    /** Henter fra kontoen og følger den nyeste; er valget her nyest, sendes det. Uten nett skjer ingenting før neste gang. */
    suspend fun synk(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        val s = nettKall(ctx, "GET", "/rest/v1/trening_data?select=data&app=eq.felles") ?: return
        if (!s.ok || Konto.id(ctx) != id) return
        val rader = runCatching { org.json.JSONArray(s.tekst) }.getOrNull() ?: return
        val fjern = rader.optJSONObject(0)?.optJSONObject("data")
        val p = prefs(ctx)
        val fjernTid = fjern?.optLong("tid") ?: 0L
        if (fjern != null && fjernTid > p.getLong("tid", 0)) {
            lagre(ctx, fjern.optBoolean("paa"), fjernTid, false)
            if (fjern.optBoolean("paa")) Tema.entries.firstOrNull { it.name == fjern.optString("tema") }?.let { Fargetema.settLokalt(ctx, it, fjern.optBoolean("pynt", true)) }
        } else if (p.getBoolean("usendt", false)) {
            val tid = p.getLong("tid", 0)
            val data = org.json.JSONObject().put("paa", p.getBoolean("paa", false)).put("tema", Fargetema.valgt.value.name).put("pynt", Fargetema.pynt.value).put("tid", tid)
            val body = org.json.JSONObject().put("user_id", id).put("app", "felles").put("data", data).put("oppdatert", java.time.Instant.now().toString())
            val r = nettKall(ctx, "POST", "/rest/v1/trening_data?on_conflict=user_id,app", body.toString(), mapOf("Prefer" to "resolution=merge-duplicates,return=minimal"))
            if (r?.ok == true && p.getLong("tid", 0) == tid) p.edit().putBoolean("usendt", false).apply()
        }
    }
}

/** Material-fargene for et tema. Vaner bruker den for temaene den ikke har egne farger til. */
fun fargeskjema(p: Palett) = (if (p.mork) darkColorScheme() else lightColorScheme()).copy(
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

/** Leser temaet når appen åpnes, og følger «Samme tema i alle appene» hver gang hun kommer tilbake. For apper med egen temaflate. */
@Composable
fun FolgTema() {
    val ctx = LocalContext.current
    remember { FellesTema.last(ctx); Fargetema.last(ctx) }
    androidx.lifecycle.compose.LifecycleEventEffect(androidx.lifecycle.Lifecycle.Event.ON_RESUME) { val c = ctx.applicationContext; Konto.scope.launch { FellesTema.synk(c) } }
}

@Composable
fun ElisabethTema(innhold: @Composable () -> Unit) {
    FolgTema()
    val tema by Fargetema.valgt.collectAsState()
    val pynt by Fargetema.pynt.collectAsState()
    val p = tema.palett
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = !p.mork }
    }
    CompositionLocalProvider(LocalPalett provides p, LocalPynt provides pynt) {
        MaterialTheme(colorScheme = fargeskjema(p), typography = Typo) {
            // Samme struktur for alle temaer, ellers nullstilles fane og sider når temaet byttes.
            // Overskrifter utenfor kort og Surface skal være lyse på de mørke temaene (ikke svarte).
            CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides p.tekst) {
                Box(Modifier.fillMaxSize().background(p.bakgrunn)) {
                    if (p.tegning) SkogBakgrunn(Modifier.fillMaxSize())
                    innhold()
                }
            }
        }
    }
}

// ---------- Pynt: egne, originale figurer tegnet i Canvas (ingen kjente figurer) ----------

enum class Figur { SKALLE, FLAGGERMUS, SPOKELSE, HJERTE, CHIBI_FLAGGERMUS }

/** En liten søt figur. Skallen har rosa sløyfe. */
@Composable
fun PyntFigur(figur: Figur, storrelse: Dp, modifier: Modifier = Modifier, tone: Int = 0) {
    val p = LocalPalett.current
    val beskrivelse = when (figur) { Figur.CHIBI_FLAGGERMUS -> "Chibi-flaggermus"; else -> null }
    val sem = if (beskrivelse != null) Modifier.semantics { contentDescription = beskrivelse } else Modifier
    Canvas(modifier.size(storrelse).then(sem)) {
        val c = Offset(size.width / 2, size.height / 2); val r = size.minDimension / 2
        when (figur) {
            Figur.SKALLE -> skalle(c, r, p.tekst, p.bakgrunn, p.aksent)
            Figur.FLAGGERMUS -> flaggermus(c, r, p.aksent2)
            Figur.SPOKELSE -> spokelse(c, r, p.tekst, p.bakgrunn)
            Figur.HJERTE -> hjerte(c, r, p.aksent)
            Figur.CHIBI_FLAGGERMUS -> chibiFlaggermus(c, r, tone)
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


/** Chibi-flaggermus: rund kropp, store øyne, små hoggtenner og vinger. */
fun DrawScope.chibiFlaggermus(c: Offset, r: Float, tone: Int = 0) {
    // Tre blåtoner: lysere, middels og mørkere.
    val (vinge, kropp) = when (tone % 3) {
        1 -> Color(0xFF5A6CB8) to Color(0xFF34407A)
        2 -> Color(0xFF28356E) to Color(0xFF181C3C)
        else -> Color(0xFF3B4A8F) to Color(0xFF262B52)
    }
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

/** Flere søte chibi-flaggermus i ulik størrelse og blåtone, på rad. */
@Composable
fun FlaggermusFlokk(storrelser: List<Int>, modifier: Modifier = Modifier) {
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
        storrelser.forEachIndexed { i, s -> PyntFigur(Figur.CHIBI_FLAGGERMUS, s.dp, tone = i) }
    }
}
