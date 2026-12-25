@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.Canvas
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.outlined.Lock
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Schedule
import androidx.compose.foundation.clickable
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter

@Composable
private fun Overskrift(tekst: String) {
    Text(tekst, style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(start = 20.dp, top = 32.dp, bottom = 12.dp))
}

@Composable
fun VanerSkjerm(
    d: Data, idag: LocalDate, modifier: Modifier, onApne: (String) -> Unit, onNy: () -> Unit,
    onRutine: (String?) -> Unit = {}, onMaal: () -> Unit = {},
) {
    Box(modifier.fillMaxSize()) {
        LazyColumn(contentPadding = PaddingValues(bottom = 96.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            item { Overskrift("Vaner") }
            // Rutiner står alltid øverst, også før hun har laget vaner (03.12.2026: de var skjult når listen var tom).
            run {
                item(key = "rutiner-tittel") {
                    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("Rutiner", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
                        TextButton(onClick = { onRutine(null) }) {
                            Icon(Icons.Filled.Add, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Ny rutine")
                        }
                    }
                }
                if (d.rutiner.isEmpty()) item(key = "rutiner-tom") {
                    Text(
                        "Samle vaner du gjør på samme tid, f.eks. en morgenrutine, og få én påminnelse for hele rutinen.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(horizontal = 20.dp),
                    )
                }
                items(d.rutinerSortert, key = { "rutine-${it.id}" }) { r ->
                    Surface(
                        onClick = { onRutine(r.id) }, shape = RoundedCornerShape(16.dp),
                        color = MaterialTheme.colorScheme.surfaceContainerLowest, modifier = Modifier.padding(horizontal = 16.dp),
                    ) {
                        Row(Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                Modifier.size(40.dp).clip(RoundedCornerShape(12.dp)).background(MaterialTheme.colorScheme.secondaryContainer),
                                contentAlignment = Alignment.Center,
                            ) { Icon(Icons.Filled.Schedule, null, tint = MaterialTheme.colorScheme.onSecondaryContainer) }
                            Spacer(Modifier.width(14.dp))
                            Column(Modifier.weight(1f)) {
                                Text(r.navn, style = MaterialTheme.typography.bodyLarge)
                                val antall = d.vanerI(r).size
                                Text(
                                    "kl. ${r.tid.format(DateTimeFormatter.ofPattern("HH:mm"))} · $antall ${if (antall == 1) "vane" else "vaner"}" +
                                        d.vanerI(r).sumMinutter().let { if (it > 0) " · ${varighetTekst(it)}" else "" } +
                                        if (r.paminnelse) "" else " · uten påminnelse",
                                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            Icon(Icons.Filled.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
                // Mål: lag nye, velg dagens tre og kom til endre/slett (19.12.2026: hun fant ikke stedet å lage mål).
                item(key = "maal-tittel") {
                    Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("Mål", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
                        if (d.maal.isNotEmpty()) TextButton(onClick = onMaal) { Text("Endre og slett ›") }
                    }
                }
                item(key = "maal-velger") { MaalVelger(d, idag, Modifier.padding(horizontal = 20.dp)) }
                item(key = "vaner-tittel") {
                    Text(
                        "Alle vaner", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.padding(start = 20.dp, top = 16.dp, bottom = 2.dp),
                    )
                }
            }
            if (d.vaner.isEmpty()) item(key = "tomt-forslag") { Box(Modifier.padding(horizontal = 16.dp)) { TomtForslag(onNy) } }
            items(d.vaner, key = { it.id }) { v ->
                Surface(
                    onClick = { onApne(v.id) }, shape = RoundedCornerShape(16.dp),
                    color = MaterialTheme.colorScheme.surfaceContainerLowest, modifier = Modifier.padding(horizontal = 16.dp),
                ) {
                    Row(Modifier.fillMaxWidth().padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
                        IkonFlis(v)
                        Spacer(Modifier.width(14.dp))
                        Column(Modifier.weight(1f)) {
                            val rekke = d.rekke(v, idag)
                            Text(v.navn + rekkeMerke(rekke).let { if (it.isEmpty()) "" else " $it" }, style = MaterialTheme.typography.bodyLarge)
                            Text(
                                "${frekvensTekst(v)} · ${v.tid.tekst.lowercase()}" + if (rekke >= 2) " · $rekke på rad" else "",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Icon(Icons.Filled.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        ExtendedFloatingActionButton(
            onClick = onNy, icon = { Icon(Icons.Filled.Add, null) }, text = { Text("Ny vane") },
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
        )
    }
}

private enum class Periode(val tekst: String) { UKE("Uke"), MAANED("Måned"), AAR("År") }

@Composable
fun StatistikkSkjerm(d: Data, idag: LocalDate, modifier: Modifier) {
    var periode by rememberSaveable { mutableStateOf(Periode.UKE) }
    val (fra, til) = when (periode) {
        Periode.UKE -> d.ukeStart(idag) to d.ukeStart(idag).plusDays(6)
        Periode.MAANED -> idag.withDayOfMonth(1) to YearMonth.from(idag).atEndOfMonth()
        Periode.AAR -> idag.withDayOfYear(1) to idag.withDayOfYear(idag.lengthOfYear())
    }
    // Stolper: dager (uke/måned) eller måneder (år). Verdi = snitt andel gjort.
    // Regnes bare ut på nytt når dataene, dagen eller perioden endres – ikke ved hver omtegning (gk 21.12.2026, funn vaner-9).
    val stolper: List<Pair<String, Float?>> = remember(d, idag, periode) { when (periode) {
        Periode.UKE -> (0..6).map { i -> val dag = fra.plusDays(i.toLong()); Ukedager[i] to (if (dag.isAfter(idag)) null else d.andel(dag)) }
        Periode.MAANED -> (1..YearMonth.from(idag).lengthOfMonth()).map { n ->
            val dag = idag.withDayOfMonth(n)
            (if (n == 1 || n % 5 == 0) "$n" else "") to (if (dag.isAfter(idag)) null else d.andel(dag))
        }
        Periode.AAR -> (1..12).map { m ->
            val ym = YearMonth.of(idag.year, m)
            val dager = (1..ym.lengthOfMonth()).map { ym.atDay(it) }.filter { !it.isAfter(idag) }.mapNotNull { d.andel(it) }
            listOf("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")[m - 1] to (if (dager.isEmpty()) null else dager.average().toFloat())
        }
    } }
    val verdier = stolper.mapNotNull { it.second }
    val snitt = if (verdier.isEmpty()) null else verdier.average()

    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Overskrift("Statistikk")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                Periode.entries.forEachIndexed { i, p ->
                    SegmentedButton(selected = periode == p, onClick = { periode = p }, shape = SegmentedButtonDefaults.itemShape(i, Periode.entries.size)) { Text(p.tekst) }
                }
            }
            Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(
                            when (periode) { Periode.UKE -> "Fullført denne uka"; Periode.MAANED -> "Fullført denne måneden"; Periode.AAR -> "Fullført i år" },
                            Modifier.weight(1f), style = MaterialTheme.typography.titleMedium,
                        )
                        Text(snitt?.let { "${(it * 100).toInt()} %" } ?: "–", style = MaterialTheme.typography.headlineSmall, color = MaterialTheme.colorScheme.primary)
                    }
                    Stolper(stolper)
                }
            }

            val rapport = remember(d, fra, til, idag) { d.rapport(fra, til, idag) }
            if (d.vaner.any { !it.utenMaal }) RapportKort(rapport, periode)
            // Samlet graf for telte vaner, med én farge per vane.
            val telte = d.vaner.filter { it.type == Type.TELL }
            if (telte.isNotEmpty()) TelteGraf(d, telte, periode, fra, idag)

            if (d.maal.isNotEmpty()) MaalStatistikk(d, fra, til, idag, periode.tekst.lowercase())
            val besteNa = d.vaner.filterNot { it.utenMaal }.maxByOrNull { d.rekke(it, idag) }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Surface(Modifier.weight(1f), shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.secondaryContainer) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Lengste rekke nå", style = MaterialTheme.typography.bodySmall)
                        val n = besteNa?.let { d.rekke(it, idag) } ?: 0
                        Text(if (besteNa?.frekvens == Frekvens.PER_UKE) "$n uker" else "$n dager", style = MaterialTheme.typography.titleLarge)
                        Text(besteNa?.navn ?: "–", style = MaterialTheme.typography.bodySmall, maxLines = 2)
                    }
                }
                Surface(Modifier.weight(1f), shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text("Gjort totalt", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("${d.totaltGjort()}", style = MaterialTheme.typography.titleLarge)
                        val forste = d.vaner.minOfOrNull { it.opprettet }
                        Text(forste?.let { "siden ${it.format(DateTimeFormatter.ofPattern("d. MMMM", Norsk))}" } ?: "–",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }

            if (d.vaner.any { !it.utenMaal }) Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Per vane", style = MaterialTheme.typography.titleMedium)
                    d.vaner.filterNot { it.utenMaal }.map { it to d.andelPeriode(it, fra, til) }.sortedByDescending { it.second ?: -1f }.forEach { (v, a) ->
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row {
                                Text(v.navn, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                                Text(a?.let { "${(it * 100).toInt()} %" } ?: "–", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            LinearProgressIndicator(
                                progress = { a ?: 0f },
                                modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)),
                                trackColor = MaterialTheme.colorScheme.surfaceContainerHigh, gapSize = 0.dp, drawStopIndicator = {},
                            )
                        }
                    }
                }
            }
            // Teller-vaner uten mål: hvor mange ganger per dag, totalt og i snitt.
            d.vaner.filter { it.utenMaal }.forEach { v -> TellKort(d, v, periode, fra, til, idag) }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
private fun RapportKort(r: Rapport, periode: Periode) {
    val navn = when (periode) { Periode.UKE -> "uka"; Periode.MAANED -> "måneden"; Periode.AAR -> "året" }
    Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("Rapport for $navn", style = MaterialTheme.typography.titleMedium)
            Text(
                "Full pott: ${r.fullPott} ${if (r.fullPott == 1) "dag" else "dager"} av ${r.dager}",
                style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.primary,
            )
            r.vaner.sortedByDescending { it.gjortDager }.forEach { x ->
                Column {
                    Text(x.vane.navn + rekkeMerke(x.rekke).let { if (it.isEmpty()) "" else " $it" }, style = MaterialTheme.typography.bodyMedium)
                    val enhet = if (x.vane.frekvens == Frekvens.PER_UKE) "uker" else "dager"
                    Text(
                        "Gjort ${x.gjortDager} ${if (x.gjortDager == 1) "dag" else "dager"} · lengste rekke ${x.besteRekke} $enhet",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            val f = r.forsomte
            if (f.isNotEmpty()) {
                HorizontalDivider()
                Text("Forsømt $navn", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.error)
                f.forEach { x ->
                    Text("${x.vane.navn} · ${((x.andel ?: 0f) * 100).toInt()} %", style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
    }
}

/** Linjefarger for grafen over telte vaner: tydelige og ulike, så hver vane får sin egen farge. */
private val LinjeFarger = listOf(
    Color(0xFFE879A8), Color(0xFF5FB0E8), Color(0xFFF2A24B), Color(0xFFA78BFA),
    Color(0xFF5CC98C), Color(0xFFE8CF4F), Color(0xFF4FD1C5), Color(0xFFF0806B),
)

/** Verdiene for en telt vane i perioden: antall per dag (uke/måned) eller snitt per dag hver måned (år). Null = fremtid. */
private fun telteVerdier(d: Data, v: Vane, periode: Periode, fra: LocalDate, idag: LocalDate): List<Pair<String, Float?>> = when (periode) {
    Periode.UKE -> (0..6).map { i -> val dag = fra.plusDays(i.toLong()); Ukedager[i] to (if (dag.isAfter(idag)) null else d.antall(v, dag).toFloat()) }
    Periode.MAANED -> (1..YearMonth.from(idag).lengthOfMonth()).map { n ->
        val dag = idag.withDayOfMonth(n)
        (if (n == 1 || n % 5 == 0) "$n" else "") to (if (dag.isAfter(idag)) null else d.antall(v, dag).toFloat())
    }
    Periode.AAR -> (1..12).map { m ->
        val ym = YearMonth.of(idag.year, m)
        listOf("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D")[m - 1] to
            (if (ym.atDay(1).isAfter(idag)) null else d.snittPerDag(v, ym.atDay(1), ym.atEndOfMonth(), idag))
    }
}

/** Én graf for alle telte vaner, med én linje i egen farge per vane, så hun kan følge dem over tid. */
@Composable
private fun TelteGraf(d: Data, telte: List<Vane>, periode: Periode, fra: LocalDate, idag: LocalDate) {
    val serier = telte.mapIndexed { i, v -> Triple(v, LinjeFarger[i % LinjeFarger.size], telteVerdier(d, v, periode, fra, idag)) }
    val etiketter = serier.first().third.map { it.first }
    val maks = serier.flatMap { s -> s.third.mapNotNull { it.second } }.maxOrNull()?.takeIf { it > 0f } ?: 1f
    val rutenett = MaterialTheme.colorScheme.outlineVariant
    Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Telte vaner over tid", style = MaterialTheme.typography.titleMedium)
            Text(if (periode == Periode.AAR) "Snitt per dag, hver måned" else "Antall per dag",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Canvas(
                Modifier.fillMaxWidth().height(150.dp)
                    .semantics { contentDescription = "Graf over telte vaner: " + telte.joinToString(", ") { it.navn } },
            ) {
                val n = etiketter.size
                val dx = if (n > 1) size.width / (n - 1) else 0f
                fun y(v: Float) = size.height - (v / maks) * (size.height - 8f) - 4f
                for (k in 0..2) {
                    val yy = size.height * k / 2f
                    drawLine(rutenett, Offset(0f, yy.coerceIn(1f, size.height - 1f)), Offset(size.width, yy.coerceIn(1f, size.height - 1f)), strokeWidth = 1f)
                }
                serier.forEach { (_, farge, verdier) ->
                    val sti = Path()
                    var startet = false
                    verdier.forEachIndexed { i, (_, verdi) ->
                        if (verdi == null) return@forEachIndexed
                        val p = Offset(if (n > 1) i * dx else size.width / 2f, y(verdi))
                        if (!startet) { sti.moveTo(p.x, p.y); startet = true } else sti.lineTo(p.x, p.y)
                        drawCircle(farge, radius = 3.5f * density / 2.5f + 2f, center = p)
                    }
                    if (startet) drawPath(sti, farge, style = Stroke(width = 3f * density / 1.5f, cap = StrokeCap.Round, join = StrokeJoin.Round))
                }
            }
            Row(Modifier.fillMaxWidth()) {
                etiketter.forEach { e ->
                    Text(e, Modifier.weight(1f), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center, maxLines = 1, softWrap = false)
                }
            }
            // Fargeforklaring: én rad per vane med fargen og navnet.
            serier.forEach { (v, farge, verdier) ->
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Box(Modifier.size(12.dp).clip(CircleShape).background(farge))
                    Text(v.navn, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                    val sum = verdier.mapNotNull { it.second }.sum()
                    Text(if (periode == Periode.AAR) "" else "${sum.toInt()} ${v.enhet.ifBlank { "ganger" }}",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun TellKort(d: Data, v: Vane, periode: Periode, fra: LocalDate, til: LocalDate, idag: LocalDate) {
    val enhet = v.enhet.ifBlank { "ganger" }
    val stolper = telteVerdier(d, v, periode, fra, idag)
    val maks = stolper.mapNotNull { it.second }.maxOrNull()?.takeIf { it > 0f } ?: 1f
    val total = d.sumAntall(v, fra, til)
    val snitt = d.snittPerDag(v, fra, til, idag)
    Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                IkonFlis(v, 36)
                Column(Modifier.weight(1f)) {
                    Text(v.navn, style = MaterialTheme.typography.titleMedium)
                    Text(if (periode == Periode.AAR) "Snitt per dag, hver måned" else "Antall $enhet per dag",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Stolper(stolper.map { (e, x) -> e to x?.div(maks) })
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Surface(Modifier.weight(1f), shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.secondaryContainer) {
                    Column(Modifier.padding(12.dp)) {
                        Text("$total", style = MaterialTheme.typography.titleLarge)
                        Text("$enhet totalt", style = MaterialTheme.typography.bodySmall)
                    }
                }
                Surface(Modifier.weight(1f), shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh) {
                    Column(Modifier.padding(12.dp)) {
                        Text(snitt?.let { desimalTekst(it) } ?: "–", style = MaterialTheme.typography.titleLarge)
                        Text("snitt per dag", style = MaterialTheme.typography.bodySmall)
                    }
                }
            }
        }
    }
}

@Composable
private fun Stolper(stolper: List<Pair<String, Float?>>) {
    val hoyde = 120.dp
    Row(Modifier.fillMaxWidth().height(hoyde + 22.dp), horizontalArrangement = Arrangement.spacedBy(if (stolper.size > 12) 2.dp else 8.dp), verticalAlignment = Alignment.Bottom) {
        stolper.forEach { (etikett, verdi) ->
            Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.height(hoyde).fillMaxWidth(), contentAlignment = Alignment.BottomCenter) {
                    val v = verdi ?: 0f
                    Surface(
                        Modifier.fillMaxWidth().height((hoyde * v).coerceAtLeast(if (verdi == null) 0.dp else 3.dp)),
                        shape = RoundedCornerShape(topStart = 6.dp, topEnd = 6.dp, bottomStart = 2.dp, bottomEnd = 2.dp),
                        color = if (v >= 1f) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.primary.copy(alpha = 0.55f),
                    ) {}
                }
                Text(etikett, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center, maxLines = 1, softWrap = false)
            }
        }
    }
}

@Composable
fun InnstillingerSkjerm(modifier: Modifier) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val synk by Sky.status.collectAsStateWithLifecycle()
    var navn by remember { mutableStateOf(Innstillinger.navn(ctx)) }
    var varslerPa by remember { mutableStateOf(true) }
    var visPassord by remember { mutableStateOf(false) }
    var sporUtlogging by remember { mutableStateOf(false) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        varslerPa = Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
    }
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Overskrift("Innstillinger")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            // Kontoen: tydelig hvem som er logget inn.
            Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.primaryContainer) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                        Box(Modifier.size(48.dp).clip(CircleShape).background(MaterialTheme.colorScheme.primary), contentAlignment = Alignment.Center) {
                            Text((okt?.epost?.firstOrNull() ?: '?').uppercase(), color = MaterialTheme.colorScheme.onPrimary, style = MaterialTheme.typography.titleLarge)
                        }
                        Column(Modifier.weight(1f)) {
                            Text("Logget inn som", style = MaterialTheme.typography.labelMedium)
                            Text(okt?.epost ?: "", style = MaterialTheme.typography.titleMedium)
                        }
                        Icon(Icons.Outlined.Lock, contentDescription = "Låst til kontoen din")
                    }
                    Text(
                        "Vanene dine er låst til denne kontoen. De sendes kryptert og lagres slik at bare du, innlogget med passordet ditt, kan se dem i appen.",
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (synk.isNotBlank()) Text(synk, style = MaterialTheme.typography.bodySmall)
                    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = { visPassord = true }) { Text("Bytt passord") }
                        OutlinedButton(onClick = { sporUtlogging = true }) { Text("Logg ut") }
                    }
                    Text("Glemt passordet? Nytt passord kan bestilles via Claude.", style = MaterialTheme.typography.bodySmall)
                }
            }

            OutlinedTextField(
                value = navn, onValueChange = { navn = it; Innstillinger.settNavn(ctx, it.trim()) },
                label = { Text("Navnet ditt (brukes i hilsenen)") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
            )
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest, onClick = {
                ctx.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName))
            }) {
                Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Varsler", style = MaterialTheme.typography.bodyLarge)
                        Text(if (varslerPa) "På – påminnelser (bare når vanen ikke er gjort), svar fra Claude og ny versjon" else "Av – trykk for å slå på i Android-innstillingene",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Icon(Icons.Filled.ChevronRight, null)
                }
            }

            val valgtTema by Fargetema.valgt.collectAsStateWithLifecycle()
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
                    Text("Fargetema", Modifier.padding(horizontal = 16.dp, vertical = 8.dp), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary)
                    val likt by FellesTema.paa.collectAsStateWithLifecycle()
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Samme tema i alle appene", style = MaterialTheme.typography.bodyLarge)
                            Text("Bytter du her, følger de andre etter", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(checked = likt, onCheckedChange = { FellesTema.sett(ctx, it) })
                    }
                    Tema.entries.forEach { t ->
                        Row(
                            Modifier.fillMaxWidth().clickable { Fargetema.sett(ctx, t) }.padding(horizontal = 16.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            RadioButton(selected = t == valgtTema, onClick = null)
                            Column(Modifier.weight(1f).padding(start = 14.dp)) {
                                Text(t.tekst, style = MaterialTheme.typography.bodyLarge)
                                Text(t.iVaner, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }

            val apneClaude = LocalClaude.current
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest, onClick = { apneClaude("Innstillinger") }) {
                Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Icon(Icons.Filled.AutoAwesome, null, tint = MaterialTheme.colorScheme.primary)
                    Column(Modifier.weight(1f)) {
                        Text("Claude", style = MaterialTheme.typography.bodyLarge)
                        Text("Si hva du vil endre i appen, så lager Claude en ny versjon. Svarene kommer i chatten.",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Icon(Icons.Filled.ChevronRight, null)
                }
            }

            var visNytt by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
            var visAlleNotater by remember { mutableStateOf(false) }
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Column {
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Vis hva som er nytt", style = MaterialTheme.typography.bodyLarge)
                            Text("En liten boble etter hver oppdatering", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(checked = visNytt, onCheckedChange = { visNytt = it; Oppdatering.settVisHvaErNytt(ctx, it) })
                    }
                    HorizontalDivider(Modifier.padding(start = 16.dp))
                    Surface(onClick = { visAlleNotater = true }, color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                        Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("Hva er nytt i Vaner", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                            Icon(Icons.Filled.ChevronRight, null)
                        }
                    }
                }
            }
            if (visAlleNotater) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { visAlleNotater = false }

            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Om Vaner", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary)
                    Text(
                        "Telefonen har en kopi av vanene, så appen virker også uten nett. Endringer lagres i kontoen din når du er på nett igjen.",
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    val versjon = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: ""
                    Text("Versjon $versjon", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (visPassord) ByttPassordDialog { visPassord = false }
    if (sporUtlogging) AlertDialog(
        onDismissRequest = { sporUtlogging = false },
        title = { Text("Logge ut?") },
        text = { Text("Vanene fjernes fra telefonen, men ligger trygt i kontoen din. Du får dem tilbake når du logger inn igjen.") },
        confirmButton = { TextButton(onClick = {
            sporUtlogging = false
            // Send det som venter først; det som ikke kommer fram, blir liggende på telefonen (gk 21.12.2026).
            val app = ctx.applicationContext
            Sky.scope.launch { Sky.push(app); withContext(Dispatchers.Main) { Konto.loggUt(app) } }
        }) { Text("Logg ut") } },
        dismissButton = { TextButton(onClick = { sporUtlogging = false }) { Text("Avbryt") } },
    )
}

@Composable
private fun ByttPassordDialog(onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var p1 by remember { mutableStateOf("") }
    var p2 by remember { mutableStateOf("") }
    var feil by remember { mutableStateOf<String?>(null) }
    var ferdig by remember { mutableStateOf(false) }
    var jobber by remember { mutableStateOf(false) }
    AlertDialog(
        onDismissRequest = onLukk,
        title = { Text(if (ferdig) "Passordet er byttet" else "Bytt passord") },
        text = {
            if (ferdig) Text("Bruk det nye passordet neste gang du logger inn.")
            else Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                PassordFelt(p1, { p1 = it }, "Nytt passord")
                PassordFelt(p2, { p2 = it }, "Skriv det en gang til")
                val hint = when {
                    p1.isNotEmpty() && p1.length < 8 -> "Minst 8 tegn."
                    p2.isNotEmpty() && p1 != p2 -> "Passordene er ikke like."
                    else -> feil
                }
                hint?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall) }
            }
        },
        confirmButton = {
            if (ferdig) TextButton(onClick = onLukk) { Text("OK") }
            else TextButton(enabled = !jobber && p1.length >= 8 && p1 == p2, onClick = {
                jobber = true
                scope.launch { feil = Konto.byttPassord(ctx, p1); jobber = false; if (feil == null) ferdig = true }
            }) { Text("Bytt") }
        },
        dismissButton = { if (!ferdig) TextButton(onClick = onLukk) { Text("Avbryt") } },
    )
}

/** Statistikk over målene hennes i perioden: dager gjort, dager de lå på toppen, og rekke. */
@Composable
private fun MaalStatistikk(d: Data, fra: LocalDate, til: LocalDate, idag: LocalDate, periode: String) {
    Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("Mål", style = MaterialTheme.typography.titleMedium)
            d.maal.map { d.maalStat(it, fra, til, idag) }.sortedByDescending { it.gjortDager }.forEach { s ->
                Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Row {
                        Text(s.maal.navn, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                        Text("Gjort ${s.gjortDager} ${if (s.gjortDager == 1) "dag" else "dager"}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Text(
                        "Valgt ${s.valgtDager} ${if (s.valgtDager == 1) "dag" else "dager"} · ${s.rekke} på rad · ${s.totalt} totalt",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }
    }
}
