package no.sparhell.e1

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import no.sparhell.felles.Norsk
import java.time.LocalDate
import java.time.temporal.ChronoUnit

fun manedNavn(m: LocalDate): String = java.time.format.DateTimeFormatter.ofPattern("LLLL yyyy", Norsk).format(m).replaceFirstChar { it.uppercase() }

@Composable
fun ManedVelger(m: LocalDate, idag: LocalDate, forste: LocalDate, onValgt: (LocalDate) -> Unit) {
    val k = LocalDrakt.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        val bak = m > forste.withDayOfMonth(1); val fram = m < idag.withDayOfMonth(1)
        IconButton(onClick = { onValgt(m.minusMonths(1)) }, enabled = bak) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, "Forrige måned", tint = if (bak) k.plomme else k.linje) }
        Text(manedNavn(m), Modifier.weight(1f), color = k.blekk, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center)
        IconButton(onClick = { onValgt(m.plusMonths(1)) }, enabled = fram) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, "Neste måned", tint = if (fram) k.plomme else k.linje) }
    }
}

/** Innsatsen per person og dag i måneden: verdier[person][dag - 1]. */
fun perDag(d: Data, m: LocalDate, personer: List<Person>): List<IntArray> = personer.map { p ->
    IntArray(m.lengthOfMonth()).also { a -> d.historikk.forEach { g -> val t = g.tid.dato(); if (g.person == p.id && t.year == m.year && t.month == m.month) a[t.dayOfMonth - 1] += d.vekt(g.innsats) } }
}

/** Et rundt tall over det høyeste, så linjene får pene verdier. */
fun rundtOpp(n: Int): Int = listOf(4, 8, 12, 20, 40, 60, 80, 100, 160, 200, 300, 400, 600, 800, 1000).firstOrNull { it >= n } ?: ((n / 500 + 1) * 500)

private fun DrawScope.skrift(t: TextMeasurer, s: String, x: Float, y: Float, farge: Color, juster: Float = 0f) {
    val r = t.measure(s, TextStyle(color = farge, fontSize = 11.sp)); drawText(r, topLeft = Offset((x - r.size.width * juster).coerceIn(0f, (size.width - r.size.width).coerceAtLeast(0f)), y))
}

/** Hver dag: søylene ligger oppå hverandre, den første personen nederst. */
@Composable
fun DagGraf(verdier: List<IntArray>, farger: List<Color>, modifier: Modifier = Modifier) {
    val k = LocalDrakt.current; val t = rememberTextMeasurer()
    val dager = verdier.firstOrNull()?.size ?: return
    val topp = rundtOpp((0 until dager).maxOf { i -> verdier.sumOf { it[i] } })
    Canvas(modifier.fillMaxWidth().height(170.dp).semantics { contentDescription = "Innsats hver dag" }) {
        val bunn = size.height - 18.dp.toPx(); val venstre = 2.dp.toPx(); val b = (size.width - 26.dp.toPx() - venstre) / dager; val h = bunn - 6.dp.toPx()
        for (i in 1..4) { val y = bunn - h * i / 4; drawLine(k.linje, Offset(0f, y), Offset(size.width, y)); skrift(t, "${topp * i / 4}", size.width, y + 1.dp.toPx(), k.dus, 1f) }
        for (i in 0 until dager) {
            var y = bunn
            verdier.forEachIndexed { p, v -> val s = h * v[i] / topp; if (s > 0) { drawRect(farger[p], Offset(venstre + i * b + b * 0.14f, y - s), Size(b * 0.72f, s)); y -= s } }
        }
        drawLine(k.blekk, Offset(0f, bunn), Offset(size.width, bunn), 1.5.dp.toPx())
        dagTall(dager).forEach { skrift(t, "$it", venstre + (it - 0.5f) * b, bunn + 3.dp.toPx(), k.dus, 0.5f) }
    }
}

private fun dagTall(dager: Int) = listOf(1, 7, 14, 21, 28).filter { it <= dager }

/** Samlet i måneden: flatene bygger oppå hverandre, så toppen er summen av alle. [til] er siste dag som tegnes. */
@Composable
fun SamletGraf(verdier: List<IntArray>, farger: List<Color>, til: Int, modifier: Modifier = Modifier) {
    val k = LocalDrakt.current; val t = rememberTextMeasurer()
    val dager = verdier.firstOrNull()?.size ?: return
    val sum = verdier.sumOf { it.take(til).sum() }; val topp = rundtOpp(sum)
    Canvas(modifier.fillMaxWidth().height(190.dp).semantics { contentDescription = "Samlet innsats, $sum i alt" }) {
        val bunn = size.height - 18.dp.toPx(); val venstre = 2.dp.toPx(); val b = (size.width - 26.dp.toPx() - venstre) / dager; val h = bunn - 6.dp.toPx()
        for (i in 1..4) { val y = bunn - h * i / 4; drawLine(k.linje, Offset(0f, y), Offset(size.width, y)); skrift(t, "${topp * i / 4}", size.width, y + 1.dp.toPx(), k.dus, 1f) }
        // Bakerst tegnes summen av alle, så én person mindre for hver flate foran.
        for (p in verdier.indices.reversed()) {
            var n = 0; val vei = Path().apply { moveTo(venstre, bunn) }
            for (i in 0 until til.coerceAtMost(dager)) { for (q in 0..p) n += verdier[q][i]; val y = bunn - h * n / topp; vei.lineTo(venstre + i * b, y); vei.lineTo(venstre + (i + 1) * b, y) }
            vei.lineTo(venstre + til.coerceAtMost(dager) * b, bunn); vei.close(); drawPath(vei, farger[p])
        }
        drawLine(k.blekk, Offset(0f, bunn), Offset(size.width, bunn), 1.5.dp.toPx())
        dagTall(dager).forEach { skrift(t, "$it", venstre + (it - 0.5f) * b, bunn + 3.dp.toPx(), k.dus, 0.5f) }
    }
}

/** Dager siden sist, dag for dag: stiger til oppgaven blir gjort, og faller da til null. */
fun dagerSiden(gjort: List<LocalDate>, fra: LocalDate, til: LocalDate): List<Pair<Int?, Boolean>> {
    val sett = gjort.toSet(); var sist = gjort.filter { it < fra }.maxOrNull()
    return (0..ChronoUnit.DAYS.between(fra, til).toInt()).map { i ->
        val dag = fra.plusDays(i.toLong()); val n = sist?.let { ChronoUnit.DAYS.between(it, dag).toInt() }
        if (dag in sett) { sist = dag; n to true } else n to false
    }
}

/** To måneder som slutter i måneden til [til]. Den stiplede streken er målet. */
@Composable
fun DagerSidenGraf(d: Data, o: Oppgave, til: LocalDate, idag: LocalDate) {
    val k = LocalDrakt.current; val t = rememberTextMeasurer()
    val fra = til.withDayOfMonth(1).minusMonths(1); val slutt = til.withDayOfMonth(til.lengthOfMonth())
    val punkter = remember(d.historikk, o.id, fra, til) { dagerSiden(d.gjort(o.id).map { it.tid.dato() }, fra, minOf(til, idag)) }
    val mal = d.intervall(o); val topp = rundtOpp(maxOf(punkter.maxOfOrNull { it.first ?: 0 } ?: 0, mal + 1)); val alle = ChronoUnit.DAYS.between(fra, slutt).toInt() + 1
    Canvas(Modifier.fillMaxWidth().height(165.dp).semantics { contentDescription = "Dager siden sist" }) {
        val bunn = size.height - 20.dp.toPx(); val h = bunn - 8.dp.toPx(); val b = size.width / alle
        fun y(n: Int) = bunn - h * n / topp
        for (i in 1..2) { val v = topp * i / 2; drawLine(k.linje, Offset(0f, y(v)), Offset(size.width, y(v))) }
        val flate = Path(); val gjort = ArrayList<Float>(); var apen = false; var x = 0f
        punkter.forEachIndexed { i, (n, g) ->
            x = (i + 0.5f) * b
            if (n != null) { if (!apen) { flate.moveTo(x, bunn); apen = true }; flate.lineTo(x, y(n)) }
            if (g) { if (!apen) { flate.moveTo(x, bunn); apen = true } else flate.lineTo(x, bunn); gjort += x }
        }
        if (apen) { flate.lineTo(x, bunn); flate.close(); drawPath(flate, k.rose.copy(alpha = 0.32f)); drawPath(flate, k.rose, style = Stroke(1.8.dp.toPx())) }
        drawLine(k.blekk, Offset(0f, y(mal)), Offset(size.width, y(mal)), 1.2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 8f)))
        drawLine(k.blekk, Offset(0f, bunn), Offset(size.width, bunn), 1.5.dp.toPx())
        gjort.forEach { flaggermus(it - 7.dp.toPx(), bunn - 5.dp.toPx(), 14.dp.toPx(), k.plomme) }
        for (i in 1..2) skrift(t, "${topp * i / 2} dager", size.width, y(topp * i / 2) + 1.dp.toPx(), k.dus, 1f)
        skrift(t, "Mål $mal", 0f, y(mal) - 15.dp.toPx(), k.blekk)
        listOf(fra, til.withDayOfMonth(1)).forEach { m -> skrift(t, manedNavn(m).substringBefore(' '), (ChronoUnit.DAYS.between(fra, m) + m.lengthOfMonth() / 2f) * b, bunn + 4.dp.toPx(), k.dus, 0.5f) }
    }
}
