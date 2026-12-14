package no.sparhell.loft

import androidx.compose.foundation.Canvas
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

/** Sann når pynten skal vises: søt goth er valgt og «Pynt» er på. */
@Composable
fun visPynt(): Boolean {
    val paa by Fargetema.pynt.collectAsStateWithLifecycle()
    return paa && LocalPalett.current.goth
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
