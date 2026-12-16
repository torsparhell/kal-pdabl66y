package no.sparhell.vaner

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import android.app.Activity
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.unit.dp
import androidx.core.view.WindowCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector

private val Lyst = lightColorScheme(
    primary = Color(0xFF3B6939), onPrimary = Color.White,
    primaryContainer = Color(0xFFBCF0B4), onPrimaryContainer = Color(0xFF002204),
    secondary = Color(0xFF53634F), onSecondary = Color.White,
    secondaryContainer = Color(0xFFD3E8CF), onSecondaryContainer = Color(0xFF0F1F0F),
    tertiary = Color(0xFF39656B), onTertiary = Color.White,
    tertiaryContainer = Color(0xFFBCEBF1), onTertiaryContainer = Color(0xFF001F23),
    background = Color(0xFFF7FBF1), onBackground = Color(0xFF181D17),
    surface = Color(0xFFF7FBF1), onSurface = Color(0xFF181D17),
    surfaceVariant = Color(0xFFDEE5D8), onSurfaceVariant = Color(0xFF424940),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFF1F5EB),
    surfaceContainer = Color(0xFFEBEFE6),
    surfaceContainerHigh = Color(0xFFE5EADF),
    surfaceContainerHighest = Color(0xFFE0E4DA),
    outline = Color(0xFF72796F), outlineVariant = Color(0xFFC2C9BD),
)

private val Morkt = darkColorScheme(
    primary = Color(0xFFA1D39A), onPrimary = Color(0xFF0A390F),
    primaryContainer = Color(0xFF235023), onPrimaryContainer = Color(0xFFBCF0B4),
    secondary = Color(0xFFB9CCB4), onSecondary = Color(0xFF253423),
    secondaryContainer = Color(0xFF3B4B39), onSecondaryContainer = Color(0xFFD3E8CF),
    tertiary = Color(0xFFA1CED5), onTertiary = Color(0xFF00363C),
    tertiaryContainer = Color(0xFF1F4D53), onTertiaryContainer = Color(0xFFBCEBF1),
    background = Color(0xFF10140F), onBackground = Color(0xFFE0E4DA),
    surface = Color(0xFF10140F), onSurface = Color(0xFFE0E4DA),
    surfaceVariant = Color(0xFF424940), onSurfaceVariant = Color(0xFFC2C9BD),
    surfaceContainerLowest = Color(0xFF0B0F0A),
    surfaceContainerLow = Color(0xFF181D17),
    surfaceContainer = Color(0xFF1C211B),
    surfaceContainerHigh = Color(0xFF272B25),
    surfaceContainerHighest = Color(0xFF313630),
    outline = Color(0xFF8C9388), outlineVariant = Color(0xFF424940),
)

/** Fargetemaene hun kan velge under Innstillinger. Alle unntatt Grønn er alltid mørke. */
enum class Tema(val tekst: String, val beskrivelse: String) {
    GROENN("Grønn", "Som før. Følger lys/mørk i telefonen."),
    LILLA("Mørk lilla", "Mørk, men lilla i stedet for grønn."),
    STJERNE("Stjernehimmel", "Mørk blå og lilla med stjerner og måner."),
    KAWAII("Kawaii", "Lilla, rosa og svart med hjerter, stjerner og små skaller."),
    HALLOWEEN("Halloween", "Svart, lilla og oransje med gresskar, flaggermus og spøkelser."),
    CREEPY_CUTE("Creepy-cute", "Svart, mørk rød og mørk blå med skog, stjerner, fullmåne og søte flaggermus."),
}

object Fargetema {
    private val _valgt = MutableStateFlow(Tema.GROENN)
    val valgt: StateFlow<Tema> = _valgt

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)

    /** Leser det lagrede valget (Grønn hvis hun aldri har valgt eller navnet er ukjent). */
    fun last(ctx: Context): Tema {
        val t = Tema.entries.firstOrNull { it.name == prefs(ctx).getString("tema", null) } ?: Tema.GROENN
        _valgt.value = t
        return t
    }

    fun sett(ctx: Context, t: Tema) {
        prefs(ctx).edit().putString("tema", t.name).apply()
        _valgt.value = t
    }
}

private fun mork(
    p: Long, pc: Long, s: Long, sc: Long, t: Long, tc: Long,
    bg: Long, lav: Long, mid: Long, hoy: Long, hoyest: Long, lavest: Long,
    tekst: Long, tekst2: Long, linje: Long, onP: Long, onPc: Long,
) = darkColorScheme(
    primary = Color(p), onPrimary = Color(onP),
    primaryContainer = Color(pc), onPrimaryContainer = Color(onPc),
    secondary = Color(s), onSecondary = Color(onP),
    secondaryContainer = Color(sc), onSecondaryContainer = Color(tekst),
    tertiary = Color(t), onTertiary = Color(onP),
    tertiaryContainer = Color(tc), onTertiaryContainer = Color(tekst),
    background = Color(bg), onBackground = Color(tekst),
    surface = Color(bg), onSurface = Color(tekst),
    surfaceVariant = Color(hoy), onSurfaceVariant = Color(tekst2),
    surfaceContainerLowest = Color(lavest), surfaceContainerLow = Color(lav),
    surfaceContainer = Color(mid), surfaceContainerHigh = Color(hoy), surfaceContainerHighest = Color(hoyest),
    outline = Color(linje), outlineVariant = Color(hoy),
)

private val MorkLilla = mork(
    p = 0xFFD0B8F0, pc = 0xFF4A2A78, s = 0xFFCDC0DC, sc = 0xFF463C58, t = 0xFFE8B8D0, tc = 0xFF5A2E48,
    bg = 0xFF130F18, lav = 0xFF1B1622, mid = 0xFF1F1A26, hoy = 0xFF2A2433, hoyest = 0xFF352E40, lavest = 0xFF0E0B12,
    tekst = 0xFFE8E0EC, tekst2 = 0xFFCBC3D0, linje = 0xFF938B99, onP = 0xFF2F1458, onPc = 0xFFEBDDFF,
)
private val StjerneFarger = mork(
    p = 0xFFB8C4FF, pc = 0xFF2E3A8C, s = 0xFFC4C8E8, sc = 0xFF3A3F66, t = 0xFFD8B8F8, tc = 0xFF4A2E78,
    bg = 0xFF0A0E24, lav = 0xFF111634, mid = 0xFF161C3E, hoy = 0xFF202748, hoyest = 0xFF2A3256, lavest = 0xFF070A1A,
    tekst = 0xFFE4E6F8, tekst2 = 0xFFC4C8E0, linje = 0xFF8A90B4, onP = 0xFF0F1A5C, onPc = 0xFFDDE1FF,
)
private val KawaiiFarger = mork(
    p = 0xFFFFA8D8, pc = 0xFF7A2A68, s = 0xFFD8B8F0, sc = 0xFF4A2E66, t = 0xFFC8A0FF, tc = 0xFF4A2A80,
    bg = 0xFF0C0810, lav = 0xFF160E1C, mid = 0xFF1C1224, hoy = 0xFF2A1A34, hoyest = 0xFF38224A, lavest = 0xFF060308,
    tekst = 0xFFF6E4F2, tekst2 = 0xFFDEC4DA, linje = 0xFFA888A8, onP = 0xFF4A0A38, onPc = 0xFFFFD8F0,
)
private val HalloweenFarger = mork(
    p = 0xFFFFA64D, pc = 0xFF7A3A00, s = 0xFFD0B8F0, sc = 0xFF402A60, t = 0xFFB890F0, tc = 0xFF3C2470,
    bg = 0xFF0A0710, lav = 0xFF130D1A, mid = 0xFF191122, hoy = 0xFF261A32, hoyest = 0xFF32224A, lavest = 0xFF050308,
    tekst = 0xFFF2E8F6, tekst2 = 0xFFD4C4DC, linje = 0xFF9A88A8, onP = 0xFF3C1C00, onPc = 0xFFFFDCB8,
)

private val CreepyFarger = mork(
    p = 0xFFE0566B, pc = 0xFF5A0F1E, s = 0xFF9FB2F0, sc = 0xFF1B2240, t = 0xFF7C95E8, tc = 0xFF16204A,
    bg = 0xFF05070F, lav = 0xFF0F1426, mid = 0xFF121832, hoy = 0xFF1B2240, hoyest = 0xFF252E52, lavest = 0xFF020308,
    tekst = 0xFFF5ECF0, tekst2 = 0xFFD0CCE0, linje = 0xFF8E8AB0, onP = 0xFF2E0610, onPc = 0xFFFFDADF,
)

/** True når skjermen er mørk (temaet eller telefonen), brukes til fargene på ikonflisene. */
val LocalMorkt = compositionLocalOf { false }

@Composable
fun VanerTema(innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current
    remember { Fargetema.last(ctx) }
    val tema by Fargetema.valgt.collectAsState()
    val system = isSystemInDarkTheme()
    val mork = tema != Tema.GROENN || system
    val farger = when (tema) {
        Tema.GROENN -> if (system) Morkt else Lyst
        Tema.LILLA -> MorkLilla
        Tema.STJERNE -> StjerneFarger
        Tema.KAWAII -> KawaiiFarger
        Tema.HALLOWEEN -> HalloweenFarger
        // Gjennomsiktig bakgrunn slik at skogen og månen bak innholdet synes; kort og felt beholder egne mørke farger.
        Tema.CREEPY_CUTE -> CreepyFarger.copy(background = Color.Transparent)
    }
    val view = LocalView.current
    if (!view.isInEditMode) SideEffect {
        (view.context as? Activity)?.window?.let { WindowCompat.getInsetsController(it, view).isAppearanceLightStatusBars = !mork }
    }
    CompositionLocalProvider(LocalMorkt provides mork) {
        MaterialTheme(colorScheme = farger) {
            Box(Modifier.fillMaxSize()) {
                // Skogen med stjerner og måne ligger bak innholdet.
                if (tema == Tema.CREEPY_CUTE) SkogBakgrunn(Modifier.fillMaxSize())
                CompositionLocalProvider(androidx.compose.material3.LocalContentColor provides farger.onBackground) { innhold() }
                // Dekorasjonene ligger over innholdet, er svake og tar aldri imot trykk.
                if (tema != Tema.GROENN && tema != Tema.LILLA && tema != Tema.CREEPY_CUTE) Dekor(tema, farger.background)
            }
        }
    }
}

private fun DrawScope.stjerne(c: Offset, r: Float, farge: Color) {
    val p = Path()
    for (i in 0 until 10) {
        val rr = if (i % 2 == 0) r else r * 0.42f
        val v = -Math.PI / 2 + i * Math.PI / 5
        val x = c.x + (rr * Math.cos(v)).toFloat(); val y = c.y + (rr * Math.sin(v)).toFloat()
        if (i == 0) p.moveTo(x, y) else p.lineTo(x, y)
    }
    p.close(); drawPath(p, farge)
}

private fun DrawScope.maane(c: Offset, r: Float, farge: Color, bg: Color) {
    drawCircle(farge, r, c)
    drawCircle(bg, r * 0.85f, Offset(c.x + r * 0.45f, c.y - r * 0.2f))
}

private fun DrawScope.hjerte(c: Offset, r: Float, farge: Color) {
    val p = Path()
    p.moveTo(c.x, c.y + r)
    p.cubicTo(c.x - r * 1.6f, c.y - r * 0.2f, c.x - r * 0.7f, c.y - r * 1.3f, c.x, c.y - r * 0.4f)
    p.cubicTo(c.x + r * 0.7f, c.y - r * 1.3f, c.x + r * 1.6f, c.y - r * 0.2f, c.x, c.y + r)
    p.close(); drawPath(p, farge)
}

private fun DrawScope.skalle(c: Offset, r: Float, farge: Color, bg: Color) {
    drawCircle(farge, r, Offset(c.x, c.y - r * 0.2f))
    drawRoundRect(farge, Offset(c.x - r * 0.55f, c.y + r * 0.3f), Size(r * 1.1f, r * 0.7f), CornerRadius(r * 0.2f))
    drawCircle(bg, r * 0.25f, Offset(c.x - r * 0.38f, c.y - r * 0.2f))
    drawCircle(bg, r * 0.25f, Offset(c.x + r * 0.38f, c.y - r * 0.2f))
}

private fun DrawScope.gresskar(c: Offset, r: Float, bg: Color) {
    drawOval(Color(0xFFFF8A1F), Offset(c.x - r, c.y - r * 0.8f), Size(r * 2f, r * 1.6f))
    drawRoundRect(Color(0xFF4CAF50), Offset(c.x - r * 0.12f, c.y - r * 1.15f), Size(r * 0.24f, r * 0.4f), CornerRadius(4f))
    drawCircle(bg, r * 0.18f, Offset(c.x - r * 0.4f, c.y - r * 0.1f))
    drawCircle(bg, r * 0.18f, Offset(c.x + r * 0.4f, c.y - r * 0.1f))
    drawRoundRect(bg, Offset(c.x - r * 0.35f, c.y + r * 0.3f), Size(r * 0.7f, r * 0.2f), CornerRadius(4f))
}

private fun DrawScope.flaggermus(c: Offset, r: Float, farge: Color) {
    val p = Path()
    p.moveTo(c.x, c.y - r * 0.3f)
    p.quadraticBezierTo(c.x - r * 0.6f, c.y - r * 1.0f, c.x - r * 1.6f, c.y - r * 0.4f)
    p.quadraticBezierTo(c.x - r * 1.1f, c.y, c.x - r * 1.2f, c.y + r * 0.5f)
    p.quadraticBezierTo(c.x - r * 0.6f, c.y + r * 0.1f, c.x, c.y + r * 0.6f)
    p.quadraticBezierTo(c.x + r * 0.6f, c.y + r * 0.1f, c.x + r * 1.2f, c.y + r * 0.5f)
    p.quadraticBezierTo(c.x + r * 1.1f, c.y, c.x + r * 1.6f, c.y - r * 0.4f)
    p.quadraticBezierTo(c.x + r * 0.6f, c.y - r * 1.0f, c.x, c.y - r * 0.3f)
    p.close(); drawPath(p, farge)
}

private fun DrawScope.spokelse(c: Offset, r: Float, farge: Color, bg: Color) {
    drawCircle(farge, r, Offset(c.x, c.y - r * 0.2f))
    drawRect(farge, Offset(c.x - r, c.y - r * 0.2f), Size(r * 2f, r * 1.1f))
    for (i in 0 until 3) drawCircle(farge, r * 0.33f, Offset(c.x - r * 0.67f + i * r * 0.67f, c.y + r * 0.9f))
    drawCircle(bg, r * 0.17f, Offset(c.x - r * 0.35f, c.y - r * 0.3f))
    drawCircle(bg, r * 0.17f, Offset(c.x + r * 0.35f, c.y - r * 0.3f))
}

/** Stjernehimmel, fullmåne og silhuett av mørk granskog. Tegnet i kode, rolig nok til at kort og tekst er lesbare. */
@Composable
private fun SkogBakgrunn(modifier: Modifier = Modifier) {
    Canvas(modifier) {
        val b = size.width; val h = size.height
        drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(listOf(Color(0xFF03040A), Color(0xFF0A1230), Color(0xFF16204A)), 0f, h))
        var s = 12345L
        fun tilfeldig(): Float { s = (s * 1103515245L + 12345L) and 0x7fffffffL; return (s % 10000L) / 10000f }
        repeat(70) {
            val x = tilfeldig() * b; val y = tilfeldig() * h * 0.7f; val st = 0.6f + tilfeldig() * 1.6f
            drawCircle(Color(0xFFF5EFD8).copy(alpha = 0.35f + tilfeldig() * 0.5f), st.dp.toPx() * 0.7f, Offset(x, y))
        }
        val m = Offset(b * 0.70f, h * 0.22f); val mr = b * 0.20f
        drawCircle(androidx.compose.ui.graphics.Brush.radialGradient(listOf(Color(0x55F2E8C8), Color(0x00F2E8C8)), m, mr * 2.6f), mr * 2.6f, m)
        drawCircle(Color(0xFFF3ECCF), mr, m)
        drawCircle(Color(0xFFE0D6B4), mr * 0.2f, Offset(m.x - mr * 0.35f, m.y - mr * 0.25f))
        drawCircle(Color(0xFFE0D6B4), mr * 0.13f, Offset(m.x + mr * 0.3f, m.y + mr * 0.2f))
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
                    drawPath(Path().apply { moveTo(x, topp - th * 0.18f); lineTo(x - sb / 2, topp + th * 0.3f); lineTo(x + sb / 2, topp + th * 0.3f); close() }, farge)
                }
                x += tb * 0.62f
            }
        }
        // Små, dempede flaggermus høyt på himmelen, bak alt innhold.
        listOf(Triple(0.14f, 0.12f, 0), Triple(0.40f, 0.30f, 1), Triple(0.88f, 0.46f, 2)).forEach { (x, y, i) ->
            chibiFlaggermus(Offset(b * x, h * y), b * 0.028f, i)
        }
        lag(Color(0xFF0B1126), h * 0.86f, h * 0.20f, 56.dp.toPx(), 7L)
        lag(Color(0xFF020308), h * 0.93f, h * 0.17f, 46.dp.toPx(), 99L)
    }
}

/** Chibi-flaggermus: rund kropp, store øyne, små hoggtenner og vinger. */
private fun DrawScope.chibiFlaggermus(c: Offset, r: Float, tone: Int) {
    val (vinge, kropp) = when (tone % 3) {
        1 -> Color(0xFF5A6CB8) to Color(0xFF34407A)
        2 -> Color(0xFF28356E) to Color(0xFF181C3C)
        else -> Color(0xFF3B4A8F) to Color(0xFF262B52)
    }
    for (sx in listOf(-1f, 1f)) {
        drawPath(Path().apply {
            moveTo(c.x + sx * r * 0.3f, c.y - r * 0.1f)
            quadraticBezierTo(c.x + sx * r * 0.75f, c.y - r * 0.85f, c.x + sx * r, c.y - r * 0.2f)
            quadraticBezierTo(c.x + sx * r * 0.82f, c.y + r * 0.05f, c.x + sx * r * 0.7f, c.y + r * 0.35f)
            quadraticBezierTo(c.x + sx * r * 0.55f, c.y + r * 0.1f, c.x + sx * r * 0.4f, c.y + r * 0.35f)
            quadraticBezierTo(c.x + sx * r * 0.35f, c.y + r * 0.15f, c.x + sx * r * 0.25f, c.y + r * 0.3f)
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

/** Små motiver på faste steder (samme hver gang), svake nok til at teksten kan leses. */
@Composable
private fun Dekor(tema: Tema, bg: Color) {
    Canvas(Modifier.fillMaxSize()) {
        val w = size.width; val h = size.height
        fun o(x: Float, y: Float) = Offset(w * x, h * y)
        val u = w / 100f
        // (x, y, motiv-nr) i brøkdeler av skjermen
        val punkter = listOf(
            Triple(0.08f, 0.05f, 0), Triple(0.92f, 0.12f, 1), Triple(0.50f, 0.20f, 2), Triple(0.06f, 0.33f, 1),
            Triple(0.95f, 0.45f, 0), Triple(0.04f, 0.58f, 2), Triple(0.93f, 0.68f, 1), Triple(0.45f, 0.78f, 0),
            Triple(0.08f, 0.88f, 1), Triple(0.88f, 0.93f, 2), Triple(0.70f, 0.04f, 2), Triple(0.30f, 0.62f, 1),
        )
        punkter.forEachIndexed { i, (x, y, m) ->
            val c = o(x, y)
            val r = (4f + (i % 3) * 1.5f) * u
            when (tema) {
                Tema.STJERNE -> if (m == 1) maane(c, r, Color(0xFFFFF0B0).copy(alpha = 0.45f), bg) else stjerne(c, r * 0.7f, Color(0xFFFFF4C8).copy(alpha = 0.5f))
                Tema.KAWAII -> when (m) {
                    0 -> hjerte(c, r * 0.8f, Color(0xFFFF8CCB).copy(alpha = 0.4f))
                    1 -> stjerne(c, r * 0.8f, Color(0xFFC8A0FF).copy(alpha = 0.4f))
                    else -> skalle(c, r * 0.7f, Color(0xFFF6E4F2).copy(alpha = 0.3f), bg)
                }
                Tema.HALLOWEEN -> when (m) {
                    0 -> gresskar(c, r * 0.8f, bg)
                    1 -> flaggermus(c, r * 0.8f, Color(0xFFB890F0).copy(alpha = 0.4f))
                    else -> spokelse(c, r * 0.7f, Color(0xFFF2E8F6).copy(alpha = 0.3f), bg)
                }
                Tema.CREEPY_CUTE -> chibiFlaggermus(c, r * 0.9f, i)
                else -> {}
            }
        }
    }
}

/** Fargene på ikonflisene: lys og mørk variant. */
val Farger: List<Pair<Color, Color>> = listOf(
    Color(0xFFD3E8CF) to Color(0xFF2F4A2D), // grønn
    Color(0xFFCFE6F2) to Color(0xFF21404F), // blå
    Color(0xFFF6DFC9) to Color(0xFF4E3A26), // oransje
    Color(0xFFE3DFF4) to Color(0xFF3C3752), // lilla
    Color(0xFFF2DDE3) to Color(0xFF4F3540), // rosa
    Color(0xFFD7E3EC) to Color(0xFF2E3D49), // grå-blå
    Color(0xFFF1E7B8) to Color(0xFF4A4220), // gul
)

@Composable
fun flisFarge(indeks: Int): Color {
    val (lys, mork) = Farger[indeks.mod(Farger.size)]
    return if (LocalMorkt.current) mork else lys
}

val Ikoner: List<Pair<String, ImageVector>> = listOf(
    "spa" to Icons.Outlined.Spa,
    "vann" to Icons.Outlined.WaterDrop,
    "strekk" to Icons.Outlined.SelfImprovement,
    "piller" to Icons.Outlined.Medication,
    "gaa" to Icons.Outlined.DirectionsWalk,
    "lop" to Icons.Outlined.DirectionsRun,
    "trening" to Icons.Outlined.FitnessCenter,
    "bok" to Icons.Outlined.MenuBook,
    "maane" to Icons.Outlined.Bedtime,
    "sol" to Icons.Outlined.WbSunny,
    "hjerte" to Icons.Outlined.FavoriteBorder,
    "mat" to Icons.Outlined.Restaurant,
    "eple" to Icons.Outlined.Eco,
    "tann" to Icons.Outlined.CleanHands,
    "skrive" to Icons.Outlined.EditNote,
    "musikk" to Icons.Outlined.MusicNote,
    "telefon" to Icons.Outlined.PhonelinkErase,
    "hus" to Icons.Outlined.Home,
    "penger" to Icons.Outlined.Savings,
    "venner" to Icons.Outlined.People,
    "blomst" to Icons.Outlined.LocalFlorist,
    "kaffe" to Icons.Outlined.LocalCafe,
    "sykkel" to Icons.Outlined.DirectionsBike,
    "pust" to Icons.Outlined.Air,
)

/** Navn som leses opp for fargene og ikonene (TalkBack). */
val FargeNavn = listOf("Grønn", "Blå", "Oransje", "Lilla", "Rosa", "Grå-blå", "Gul")
private val IkonNavn = mapOf(
    "spa" to "Blad", "vann" to "Vann", "strekk" to "Tøying", "piller" to "Medisin", "gaa" to "Gå", "lop" to "Løp",
    "trening" to "Trening", "bok" to "Bok", "maane" to "Søvn", "sol" to "Sol", "hjerte" to "Hjerte", "mat" to "Mat",
    "eple" to "Sunt", "tann" to "Rene hender", "skrive" to "Skrive", "musikk" to "Musikk", "telefon" to "Mindre mobil",
    "hus" to "Hjem", "penger" to "Sparing", "venner" to "Venner", "blomst" to "Blomst", "kaffe" to "Kaffe",
    "sykkel" to "Sykkel", "pust" to "Pust",
)
fun ikonTekst(navn: String): String = IkonNavn[navn] ?: navn

fun ikon(navn: String): ImageVector = Ikoner.firstOrNull { it.first == navn }?.second ?: Icons.Outlined.Spa
