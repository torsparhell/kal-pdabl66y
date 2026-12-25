package no.sparhell.loft

import no.sparhell.felles.*
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.LocalFireDepartment
import androidx.compose.material.icons.outlined.Replay
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.time.LocalDate
import java.time.format.DateTimeFormatter

private val HjemDato = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)

/** Navnet i «Hei, …» – bare på telefonen, kan endres under Profil. */
object Navn {
    fun hent(ctx: Context): String = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("navn", "Elisabeth") ?: "Elisabeth"
    fun sett(ctx: Context, navn: String) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().putString("navn", navn).apply()
}

/** Hjem: dato og hilsen, ukeskortet, muskelkartet, «Dine økter» og den store «Start økt»-knappen nederst. */
@Composable
fun HjemFane() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val p = LocalPalett.current
    val aktiv = d.aktivOkt
    val idag by Idag.dato.collectAsStateWithLifecycle()

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 96.dp)) {
            Topp("Hei, ${Navn.hent(ctx)}", idag.format(HjemDato).replaceFirstChar { it.uppercase() }, skjerm = "Hjem", pynt = true)
            Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                UkeKort(d, idag)
                Muskelkart(d, idag)
                val tidligere = d.ferdigeOkter.reversed().distinctBy { it.visningsnavn + it.ovelser.map { o -> o.ovelseId } }.take(6)
                if (tidligere.isNotEmpty()) {
                    Text("Dine økter", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(top = 8.dp))
                    tidligere.forEach { k -> OktKort(d, k) }
                } else Text(
                    "Trykk «Start økt» og legg til øvelsene du gjør. Øktene dine samles her, så du kan gjenta dem.",
                    style = MaterialTheme.typography.bodyLarge, color = p.dempet, modifier = Modifier.padding(vertical = 12.dp),
                )
            }
        }
        LimeKnapp(
            if (aktiv != null) "Fortsett økt" else "Start økt",
            Modifier.align(Alignment.BottomCenter).padding(16.dp), ikon = Icons.Filled.PlayArrow,
        ) { Lager.startOkt(ctx); nav.til(Side.AktivOkt) }
    }
}

/** Ukeskortet: ring med økter denne uka, ukerekke og nivå. Hver del kan slås av under Profil › Feiring. */
@Composable
fun UkeKort(d: Data, idag: LocalDate = LocalDate.now()) {
    val f = d.innst.feiring
    val p = LocalPalett.current
    if (!f.ring && !f.rekke && !f.xp) return
    Kort(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (f.ring) {
                val antall = okterDenneUka(d, idag)
                Box(contentAlignment = Alignment.Center) {
                    Ring(antall.toFloat() / d.innst.ukesmaal.coerceAtLeast(1), Modifier.size(64.dp))
                    Text("$antall/${d.innst.ukesmaal}", style = MaterialTheme.typography.titleMedium)
                }
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text("Denne uka", style = MaterialTheme.typography.labelMedium, color = p.dempet)
                    Text("$antall av ${d.innst.ukesmaal} økter denne uka", style = MaterialTheme.typography.titleMedium)
                }
            } else Spacer(Modifier.weight(1f))
            if (f.rekke) {
                val rekke = ukerekke(d, idag)
                if (rekke > 0) Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    // Søt goth: hjerte i stedet for flamme.
                    Icon(if (p.goth) Icons.Filled.Favorite else Icons.Outlined.LocalFireDepartment, "Ukerekke", tint = p.aksent)
                    Text(if (rekke == 1) "1 uke" else "$rekke uker", style = MaterialTheme.typography.labelLarge)
                }
            }
        }
        if (f.xp) {
            val (n, inne, krav) = nivaa(xp(d))
            Spacer(Modifier.height(12.dp))
            Row { Text("Nivå $n", style = MaterialTheme.typography.titleSmall); Spacer(Modifier.weight(1f)); Text("$inne av $krav XP", style = MaterialTheme.typography.labelMedium, color = p.dempet) }
            Spacer(Modifier.height(6.dp))
            LinearProgressIndicator(
                progress = { inne.toFloat() / krav }, modifier = Modifier.fillMaxWidth().height(8.dp),
                color = p.aksent, trackColor = p.kort2, strokeCap = StrokeCap.Round, gapSize = 0.dp, drawStopIndicator = {},
            )
        }
    }
}

@Composable
fun Ring(andel: Float, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier) {
        val b = size.minDimension * 0.12f
        val s = Size(size.minDimension - b, size.minDimension - b)
        val o = Offset(b / 2, b / 2)
        drawArc(p.kort2, 0f, 360f, false, o, s, style = Stroke(b))
        drawArc(p.aksent, -90f, 360f * andel.coerceIn(0f, 1f), false, o, s, style = Stroke(b, cap = StrokeCap.Round))
    }
}

/** Muskelkartet: forfra og bakfra. Trent denne uka = lime, delvis = mørk lime, ellers grått. */
@Composable
fun Muskelkart(d: Data, idag: LocalDate = LocalDate.now()) {
    val p = LocalPalett.current
    val sett = settPerGruppe(d, idag)
    fun farge(g: String): Color { val n = sett[g] ?: 0; return when { n >= TRENT_SETT -> p.aksent; n > 0 -> p.delvis; else -> p.kort2 } }
    val trent = sett.filter { it.value > 0 }.keys.sortedBy { Muskelgrupper.indexOf(it) }
    Kort(Modifier.fillMaxWidth()) {
        Text("Muskler denne uka", style = MaterialTheme.typography.titleMedium)
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
            Figur(forfra = true, farge = ::farge, hode = p.kort2, modifier = Modifier.size(110.dp, 190.dp).semantics { contentDescription = "Muskelkart forfra" })
            Figur(forfra = false, farge = ::farge, hode = p.kort2, modifier = Modifier.size(110.dp, 190.dp).semantics { contentDescription = "Muskelkart bakfra" })
        }
        Text(
            if (trent.isEmpty()) "Ingen muskler trent ennå denne uka" else trent.joinToString(", "),
            style = MaterialTheme.typography.bodyMedium, color = p.dempet, modifier = Modifier.padding(top = 8.dp),
        )
    }
}

@Composable
private fun Figur(forfra: Boolean, farge: (String) -> Color, hode: Color, modifier: Modifier) {
    Canvas(modifier) {
        val w = size.width; val h = size.height
        fun boks(g: String, x: Float, y: Float, bw: Float, bh: Float) =
            drawRoundRect(farge(g), Offset(x * w, y * h), Size(bw * w, bh * h), CornerRadius(w * 0.06f))
        drawCircle(hode, w * 0.11f, Offset(w * 0.5f, h * 0.07f))
        boks("Skuldre", 0.18f, 0.15f, 0.17f, 0.08f); boks("Skuldre", 0.65f, 0.15f, 0.17f, 0.08f)
        boks("Armer", 0.08f, 0.24f, 0.12f, 0.26f); boks("Armer", 0.80f, 0.24f, 0.12f, 0.26f)
        if (forfra) {
            boks("Bryst", 0.30f, 0.16f, 0.40f, 0.13f)
            boks("Mage", 0.34f, 0.30f, 0.32f, 0.18f)
            boks("Bein", 0.30f, 0.52f, 0.18f, 0.30f); boks("Bein", 0.52f, 0.52f, 0.18f, 0.30f)
        } else {
            boks("Rygg", 0.30f, 0.16f, 0.40f, 0.30f)
            boks("Sete", 0.30f, 0.47f, 0.40f, 0.10f)
            boks("Bein", 0.30f, 0.58f, 0.18f, 0.24f); boks("Bein", 0.52f, 0.58f, 0.18f, 0.24f)
        }
        legger(this, w, h, hode)
    }
}

/** Leggene (ikke en muskelgruppe i kartet), i nøytral farge. */
private fun legger(s: DrawScope, w: Float, h: Float, c: Color) {
    s.drawRoundRect(c, Offset(0.31f * w, 0.84f * h), Size(0.16f * w, 0.15f * h), CornerRadius(w * 0.05f))
    s.drawRoundRect(c, Offset(0.53f * w, 0.84f * h), Size(0.16f * w, 0.15f * h), CornerRadius(w * 0.05f))
}

/** En tidligere økt under «Dine økter»: navn, øvelsene, og «Gjenta» som starter en ny økt med de samme øvelsene. */
@Composable
fun OktKort(d: Data, k: Okt) {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    Kort(Modifier.fillMaxWidth(), onClick = { nav.til(Side.VisOkt(k.id)) }) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(k.visningsnavn, style = MaterialTheme.typography.titleMedium)
                Text(k.dato.format(DateTimeFormatter.ofPattern("d. MMM", Norsk)) + " · ${varighet(k)} · ${tonnTekst(totaltKg(listOf(k)))}",
                    style = MaterialTheme.typography.labelMedium, color = p.dempet)
            }
            FilledTonalButton(
                onClick = { Lager.startOkt(ctx, k); nav.til(Side.AktivOkt) },
                colors = ButtonDefaults.filledTonalButtonColors(containerColor = p.kort2, contentColor = p.tekst),
            ) { Icon(Icons.Outlined.Replay, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Gjenta") }
        }
        Spacer(Modifier.height(6.dp))
        Text(k.ovelser.joinToString(", ") { d.ovelse(it.ovelseId)?.navn ?: "Øvelse" }, style = MaterialTheme.typography.bodyMedium, color = p.dempet)
    }
}
