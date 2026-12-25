@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.loft

import no.sparhell.felles.*
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.MilitaryTech
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.time.LocalDate
import java.time.format.DateTimeFormatter

private val KortDato = DateTimeFormatter.ofPattern("d. MMM", Norsk)

enum class Periode(val tekst: String, val maaneder: Long?) { M1("1 mnd", 1), M3("3 mnd", 3), AAR("1 år", 12), ALT("Alt", null) }

/** Fanen Fremgang: øvelse og periode, «Beste løft» med endring, arealgraf, små kort, rekorder og merker. */
@Composable
fun FremgangFane() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val idag by Idag.dato.collectAsStateWithLifecycle()
    val brukte = d.synligeOvelser.filter { o -> d.ferdigeOkter.any { k -> k.ovelser.any { it.ovelseId == o.id } } }
    var valgtId by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf<String?>(null) }
    val valgt = brukte.firstOrNull { it.id == valgtId } ?: brukte.firstOrNull()
    var graf by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(Graf.KG) }
    var periode by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(Periode.M3) }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
        Topp("Fremgang")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (valgt == null) {
                Text("Når du har fullført en økt, ser du fremgangen din her.", style = MaterialTheme.typography.bodyLarge, color = p.dempet)
            } else {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    var meny by remember { mutableStateOf(false) }
                    Box(Modifier.weight(1f)) {
                        Row(
                            Modifier.clip(RoundedCornerShape(14.dp)).background(p.kort2).clickable { meny = true }.padding(start = 10.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            OvelseBilde(valgt, Modifier.size(32.dp)); Spacer(Modifier.width(8.dp))
                            Text(valgt.navn, style = MaterialTheme.typography.titleMedium); Icon(Icons.Filled.ArrowDropDown, null)
                        }
                        DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
                            brukte.forEach { o -> DropdownMenuItem(text = { Text(o.navn) }, onClick = { valgtId = o.id; meny = false }) }
                        }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Periode.entries.forEach { pe -> Brikke(pe.tekst, periode == pe) { periode = pe } }
                }
                val fra = periode.maaneder?.let { idag.minusMonths(it) }
                val punkter = grafPunkter(d, valgt.id, graf).filter { fra == null || !it.first.isBefore(fra) }
                val alleKg = grafPunkter(d, valgt.id, Graf.KG).filter { fra == null || !it.first.isBefore(fra) }

                Kort(Modifier.fillMaxWidth()) {
                    Text("Beste løft", style = MaterialTheme.typography.labelLarge, color = p.dempet)
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(alleKg.maxOfOrNull { it.second }?.let { "${kgTekst(it)} kg" } ?: "–", style = MaterialTheme.typography.displayMedium)
                        Spacer(Modifier.width(10.dp))
                        val endring = if (alleKg.size >= 2) alleKg.maxOf { it.second } - alleKg.first().second else 0.0
                        if (endring > 0) Text(
                            "+${kgTekst(endring)} kg", style = MaterialTheme.typography.labelLarge, color = p.paAksent,
                            modifier = Modifier.padding(bottom = 10.dp).clip(RoundedCornerShape(10.dp)).background(p.aksent).padding(horizontal = 8.dp, vertical = 3.dp),
                        )
                    }
                    Spacer(Modifier.height(10.dp))
                    Arealgraf(punkter, Modifier.fillMaxWidth().height(170.dp).semantics { contentDescription = "Graf: ${graf.tekst} for ${valgt.navn}" })
                    if (punkter.isNotEmpty()) Row(Modifier.padding(top = 4.dp)) {
                        Text(punkter.first().first.format(KortDato), style = MaterialTheme.typography.labelSmall, color = p.dempet)
                        Spacer(Modifier.weight(1f))
                        Text(punkter.last().first.format(KortDato), style = MaterialTheme.typography.labelSmall, color = p.dempet)
                    }
                    Spacer(Modifier.height(10.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        Graf.entries.forEach { g -> Brikke(g.tekst, graf == g) { graf = g } }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    val rm = grafPunkter(d, valgt.id, Graf.RM).filter { fra == null || !it.first.isBefore(fra) }.maxOfOrNull { it.second }
                    Kort(Modifier.weight(1f)) { Tall("Est. 1RM", rm?.let { "${kgTekst(Math.round(it * 10) / 10.0)} kg" } ?: "–") }
                    Kort(Modifier.weight(1f)) { Tall("Økter", "${punkter.size}") }
                }
            }

            Kort(Modifier.fillMaxWidth(), onClick = { nav.til(Side.Rekorder) }) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Outlined.EmojiEvents, null, tint = p.aksent)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text("Rekorder", style = MaterialTheme.typography.titleMedium)
                        Text("${beste(d.ferdigeOkter).size} rekorder fordelt på øvelsene", style = MaterialTheme.typography.bodySmall, color = p.dempet)
                    }
                    Icon(Icons.Outlined.ChevronRight, null, tint = p.dempet)
                }
            }

            if (d.innst.feiring.merker) {
                Text("Merker", style = MaterialTheme.typography.titleLarge, modifier = Modifier.padding(top = 4.dp))
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    merker(d, idag).forEach { m ->
                        Row(
                            Modifier.clip(RoundedCornerShape(14.dp)).background(if (m.oppnaadd) p.ferdigRad else p.kort)
                                .clickable { Bobler.vis(Boble(m.navn, if (m.oppnaadd) "Oppnådd: ${m.tekst.lowercase(Norsk)}" else m.tekst)) }
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Icon(if (m.oppnaadd) Icons.Outlined.MilitaryTech else Icons.Outlined.Lock, null, tint = if (m.oppnaadd) p.aksent else p.dempet, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text(m.navn, style = MaterialTheme.typography.labelLarge, color = if (m.oppnaadd) p.tekst else p.dempet)
                        }
                    }
                }
            }
        }
    }
}

/** Liten valgbrikke (periode, graftype). */
@Composable
fun Brikke(tekst: String, valgt: Boolean, onClick: () -> Unit) {
    val p = LocalPalett.current
    Text(
        tekst, style = MaterialTheme.typography.labelLarge, color = if (valgt) p.paAksent else p.tekst,
        modifier = Modifier.clip(RoundedCornerShape(12.dp)).background(if (valgt) p.aksent else p.kort2).clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp),
    )
}

/** Myk arealgraf i aksentfargen. Høyeste punkt markeres. */
@Composable
fun Arealgraf(punkter: List<Pair<LocalDate, Double>>, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier) {
        drawLine(p.linje, Offset(0f, size.height - 1), Offset(size.width, size.height - 1), 2f)
        if (punkter.isEmpty()) return@Canvas
        val maks = punkter.maxOf { it.second }.coerceAtLeast(1.0)
        val min = (punkter.minOf { it.second } * 0.85).coerceAtMost(maks * 0.99)
        val n = punkter.size
        fun x(i: Int) = if (n == 1) size.width / 2 else 8f + i * (size.width - 16f) / (n - 1)
        fun y(v: Double) = (size.height - 8f) - ((v - min) / (maks - min)).toFloat() * (size.height - 24f)
        val linje = Path().apply {
            moveTo(x(0), y(punkter[0].second))
            for (i in 1 until n) {
                val x0 = x(i - 1); val y0 = y(punkter[i - 1].second); val x1 = x(i); val y1 = y(punkter[i].second)
                val mx = (x0 + x1) / 2
                cubicTo(mx, y0, mx, y1, x1, y1)
            }
        }
        val areal = Path().apply {
            addPath(linje)
            lineTo(x(n - 1), size.height); lineTo(x(0), size.height); close()
        }
        drawPath(areal, p.aksent.copy(alpha = 0.18f))
        drawPath(linje, p.aksent, style = Stroke(5f, cap = StrokeCap.Round))
        val topp = punkter.indices.maxByOrNull { punkter[it].second } ?: 0
        drawCircle(p.bakgrunn, 12f, Offset(x(topp), y(punkter[topp].second)))
        drawCircle(p.aksent, 8f, Offset(x(topp), y(punkter[topp].second)))
    }
}

/** Alle rekordene, gruppert per øvelse. */
@Composable
fun RekorderSkjerm() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val alle = beste(d.ferdigeOkter).values.groupBy { it.ovelseId }
    LazyColumn(Modifier.fillMaxSize().background(p.flate).statusBarsPadding(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { nav.tilbake() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") }
                Text("Rekorder", style = MaterialTheme.typography.headlineMedium)
            }
        }
        if (alle.isEmpty()) item { Text("Ingen rekorder ennå.", color = p.dempet) }
        items(alle.entries.toList(), key = { it.key }) { (id, liste) ->
            Kort(Modifier.fillMaxWidth()) {
                Text(d.ovelse(id)?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium, color = p.aksent)
                Spacer(Modifier.height(6.dp))
                liste.sortedBy { it.type.ordinal }.forEach { r ->
                    Row(Modifier.padding(vertical = 2.dp)) {
                        Text(r.type.tekst, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.dempet)
                        Text(
                            when (r.type) {
                                RekordType.KG -> "${kgTekst(r.kg)} kg × ${r.reps}"
                                RekordType.RM -> "${kgTekst(Math.round(r.verdi * 10) / 10.0)} kg"
                                RekordType.REPS -> "${r.reps} reps på ${kgTekst(r.kg)} kg"
                                RekordType.VOLUM -> tonnTekst(r.verdi)
                            } + "  ·  ${r.dato.format(KortDato)}",
                            style = MaterialTheme.typography.bodyMedium,
                        )
                    }
                }
            }
        }
    }
}
