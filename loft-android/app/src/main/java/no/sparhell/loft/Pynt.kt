package no.sparhell.loft

import no.sparhell.felles.*
import androidx.compose.foundation.Canvas
import androidx.compose.ui.graphics.Brush
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/*
 * Pynt i søt goth (Tor 15.12.2026): egne, originale tegninger – små søte hodeskaller med rosa sløyfe, flaggermus,
 * hjerter og spøkelser. Ingen kjente figurer. Tegnes med Canvas, så de følger temaets farger.
 */

/** Sann når pynten skal vises: et goth-tema er valgt og «Pynt» er på. */
@Composable
fun visPynt(): Boolean {
    val paa by Fargetema.pynt.collectAsStateWithLifecycle()
    return paa && LocalPalett.current.let { it.goth || it.tegning }
}

/** En søt hodeskalle: rund topp, smal kjeve, store øyne, liten nese og tenner. Med sløyfe når [slofye] ikke er null. */
fun DrawScope.skalle(c: Offset, r: Float, ben: Color, mork: Color, slofye: Color?) {
    drawCircle(ben, r, c)
    drawRoundRect(ben, Offset(c.x - r * 0.62f, c.y + r * 0.35f), Size(r * 1.24f, r * 0.85f), CornerRadius(r * 0.3f))
    drawCircle(mork, r * 0.3f, Offset(c.x - r * 0.38f, c.y + r * 0.08f))
    drawCircle(mork, r * 0.3f, Offset(c.x + r * 0.38f, c.y + r * 0.08f))
    drawCircle(ben, r * 0.09f, Offset(c.x - r * 0.3f, c.y))
    drawCircle(ben, r * 0.09f, Offset(c.x + r * 0.46f, c.y))
    val nese = Path().apply { moveTo(c.x, c.y + r * 0.32f); lineTo(c.x - r * 0.1f, c.y + r * 0.48f); lineTo(c.x + r * 0.1f, c.y + r * 0.48f); close() }
    drawPath(nese, mork)
    for (i in -1..1) drawLine(mork, Offset(c.x + i * r * 0.22f, c.y + r * 0.82f), Offset(c.x + i * r * 0.22f, c.y + r * 1.12f), r * 0.07f, StrokeCap.Round)
    if (slofye != null) {
        val s = Offset(c.x + r * 0.55f, c.y - r * 0.78f)
        val v = Path().apply { moveTo(s.x, s.y); lineTo(s.x - r * 0.55f, s.y - r * 0.32f); lineTo(s.x - r * 0.55f, s.y + r * 0.32f); close() }
        val h = Path().apply { moveTo(s.x, s.y); lineTo(s.x + r * 0.55f, s.y - r * 0.32f); lineTo(s.x + r * 0.55f, s.y + r * 0.32f); close() }
        drawPath(v, slofye); drawPath(h, slofye); drawCircle(slofye, r * 0.16f, s)
    }
}

fun DrawScope.flaggermus(c: Offset, r: Float, farge: Color) {
    drawOval(farge, Offset(c.x - r * 0.28f, c.y - r * 0.35f), Size(r * 0.56f, r * 0.8f))
    val vinge = { retning: Float ->
        Path().apply {
            moveTo(c.x, c.y - r * 0.15f)
            quadraticTo(c.x + retning * r * 0.7f, c.y - r * 0.75f, c.x + retning * r * 1.4f, c.y - r * 0.25f)
            quadraticTo(c.x + retning * r * 1.0f, c.y - r * 0.05f, c.x + retning * r * 0.95f, c.y + r * 0.25f)
            quadraticTo(c.x + retning * r * 0.6f, c.y, c.x + retning * r * 0.45f, c.y + r * 0.3f)
            close()
        }
    }
    drawPath(vinge(1f), farge); drawPath(vinge(-1f), farge)
    drawCircle(farge, r * 0.08f, Offset(c.x - r * 0.15f, c.y - r * 0.45f))
    drawCircle(farge, r * 0.08f, Offset(c.x + r * 0.15f, c.y - r * 0.45f))
}

fun DrawScope.hjerte(c: Offset, r: Float, farge: Color) {
    val p = Path().apply {
        moveTo(c.x, c.y + r * 0.9f)
        cubicTo(c.x - r * 1.3f, c.y + r * 0.1f, c.x - r * 0.7f, c.y - r * 0.9f, c.x, c.y - r * 0.3f)
        cubicTo(c.x + r * 0.7f, c.y - r * 0.9f, c.x + r * 1.3f, c.y + r * 0.1f, c.x, c.y + r * 0.9f)
        close()
    }
    drawPath(p, farge)
}

fun DrawScope.spokelse(c: Offset, r: Float, farge: Color, mork: Color) {
    val p = Path().apply {
        moveTo(c.x - r * 0.7f, c.y + r)
        lineTo(c.x - r * 0.7f, c.y)
        cubicTo(c.x - r * 0.7f, c.y - r * 1.1f, c.x + r * 0.7f, c.y - r * 1.1f, c.x + r * 0.7f, c.y)
        lineTo(c.x + r * 0.7f, c.y + r)
        quadraticTo(c.x + r * 0.47f, c.y + r * 0.7f, c.x + r * 0.23f, c.y + r)
        quadraticTo(c.x, c.y + r * 0.7f, c.x - r * 0.23f, c.y + r)
        quadraticTo(c.x - r * 0.47f, c.y + r * 0.7f, c.x - r * 0.7f, c.y + r)
        close()
    }
    drawPath(p, farge)
    drawCircle(mork, r * 0.12f, Offset(c.x - r * 0.25f, c.y - r * 0.1f))
    drawCircle(mork, r * 0.12f, Offset(c.x + r * 0.25f, c.y - r * 0.1f))
}

/** Liten klynge øverst til høyre på Hjem: sløyfeskalle, flaggermus, spøkelse og hjerter. */
@Composable
fun PyntKlynge(modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier.semantics { contentDescription = "Pynt" }) {
        val h = size.height
        if (p.tegning) {
            // Creepy-cute: tre søte chibi-flaggermus i ulik størrelse og blåtone.
            chibiFlaggermus(Offset(size.width * 0.2f, h * 0.55f), h * 0.42f, 0)
            chibiFlaggermus(Offset(size.width * 0.55f, h * 0.35f), h * 0.3f, 1)
            chibiFlaggermus(Offset(size.width * 0.85f, h * 0.65f), h * 0.34f, 2)
            return@Canvas
        }
        skalle(Offset(size.width * 0.3f, h * 0.48f), h * 0.3f, p.tekst, p.bakgrunn, p.aksent)
        flaggermus(Offset(size.width * 0.78f, h * 0.28f), h * 0.2f, p.aksent2)
        spokelse(Offset(size.width * 0.62f, h * 0.7f), h * 0.18f, p.tekst.copy(alpha = 0.85f), p.bakgrunn)
        hjerte(Offset(size.width * 0.9f, h * 0.72f), h * 0.1f, p.aksent)
        hjerte(Offset(size.width * 0.06f, h * 0.18f), h * 0.07f, p.aksent2)
    }
}

/** Sløyfeskallen på rekordkortet (i stedet for pokalen i søt goth). */
@Composable
fun SlofyeSkalle(modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier.semantics { contentDescription = "Sløyfeskalle" }) {
        skalle(Offset(size.width / 2, size.height * 0.48f), size.minDimension * 0.32f, p.aksent, p.paAksent, p.aksent2)
    }
}

/** Svake flaggermus og hjerter bak teksten på rekordkortet. */
@Composable
fun RekordPynt(modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier) {
        val f = p.paAksent.copy(alpha = 0.16f)
        flaggermus(Offset(size.width * 0.82f, size.height * 0.3f), size.height * 0.18f, f)
        hjerte(Offset(size.width * 0.93f, size.height * 0.75f), size.height * 0.1f, f)
        hjerte(Offset(size.width * 0.68f, size.height * 0.82f), size.height * 0.07f, f)
    }
}

/** Ett konfettistykke i søt goth: annenhver bit er et lite hjerte. */
fun DrawScope.gothBit(i: Int, c: Offset, farge: Color) {
    if (i % 2 == 0) hjerte(c, 9f, farge) else drawRoundRect(farge, c, Size(12f, 18f), CornerRadius(4f))
}

// ---------- Creepy-cute (15.12.2026, likt som i 75 Hard): bakgrunn og chibi-flaggermus ----------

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

