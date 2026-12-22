@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.mat

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.RamenDining
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.Norsk
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter

private val MaanedFormat = DateTimeFormatter.ofPattern("MMMM yyyy", Norsk)
private val DagFormat = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)
fun dagTekst(d: LocalDate) = d.format(DagFormat).replaceFirstChar { it.uppercase() }

/** Kalender: en bolle på dager med logg, og måltidene den dagen under. */
@Composable
fun KalenderSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier, onTolk: () -> Unit, onSkann: (LocalDate) -> Unit, onMaltid: (String) -> Unit) {
    var maaned by rememberSaveable { mutableStateOf(YearMonth.from(idag).toString()) }
    val ym = YearMonth.parse(maaned)
    var valgt by rememberSaveable { mutableStateOf(idag.toString()) }
    val dagen = LocalDate.parse(valgt)
    val p = LocalPalett.current
    val medLogg = remember(d.maltider) { d.logget.map { it.tid.dato() }.toSet() }
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(ym.format(MaanedFormat).replaceFirstChar { it.uppercase() }, style = MaterialTheme.typography.headlineMedium, modifier = Modifier.weight(1f))
            IconButton(onClick = { maaned = ym.minusMonths(1).toString() }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, "Forrige måned") }
            IconButton(onClick = { maaned = ym.plusMonths(1).toString() }, enabled = ym.isBefore(YearMonth.from(idag))) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, "Neste måned") }
        }
        Gruppe(Modifier.padding(top = 8.dp)) {
            Column(Modifier.padding(10.dp)) {
                Row { listOf("ma", "ti", "on", "to", "fr", "lø", "sø").forEach { Text(it, Modifier.weight(1f), textAlign = TextAlign.Center, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) } }
                val celler = List<LocalDate?>(ym.atDay(1).dayOfWeek.value - 1) { null } + (1..ym.lengthOfMonth()).map { ym.atDay(it) }
                celler.chunked(7).forEach { uke ->
                    Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                        (0 until 7).forEach { i ->
                            val dag = uke.getOrNull(i)
                            Box(Modifier.weight(1f).height(44.dp)) {
                                if (dag != null) Column(
                                    Modifier.fillMaxSize().clip(RoundedCornerShape(10.dp)).background(if (dag in medLogg) MaterialTheme.colorScheme.surfaceContainerHigh else MaterialTheme.colorScheme.surfaceContainerLow)
                                        .then(if (dag == dagen) Modifier.border(1.5.dp, p.aksent2, RoundedCornerShape(10.dp)) else Modifier)
                                        .clickable(enabled = !dag.isAfter(idag)) { valgt = dag.toString() }
                                        .semantics(mergeDescendants = true) { contentDescription = dagTekst(dag) + if (dag in medLogg) ", logget" else "" },
                                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                                ) {
                                    Text("${dag.dayOfMonth}", style = MaterialTheme.typography.labelMedium, color = if (dag.isAfter(idag)) MaterialTheme.colorScheme.outline else MaterialTheme.colorScheme.onSurface)
                                    if (dag in medLogg) Icon(Icons.Outlined.RamenDining, null, Modifier.size(15.dp), tint = p.aksent2)
                                }
                            }
                        }
                    }
                }
            }
        }
        Overskrift(dagTekst(dagen))
        MaltidListe(d, dagen, "Ingenting logget denne dagen.", onMaltid)
        if (d.paDag(dagen).isNotEmpty() && d.inn.vises().isNotEmpty()) Gruppe(Modifier.padding(top = 10.dp)) { NaeringRad(d.inn.vises(), { d.sum(dagen, it) }, strek = true, modifier = Modifier.padding(14.dp)) }
        Overskrift(if (dagen == idag) "Logg noe i dag" else "Logg noe på denne dagen")
        LoggKnapper(dagen, onTolk) { onSkann(dagen) }
    }
}

/** Mønstre: snitt, det hun spiser oftest, og (bare når hun har koblet dem sammen) mat og plager fra Symptomer. */
@Composable
fun MonstreSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier) {
    var dager by rememberSaveable { mutableStateOf(7) }
    val plager by Kilder.plager.collectAsStateWithLifecycle()
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
        Text("Mønstre", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(top = 16.dp, bottom = 10.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) { listOf(7, 30).forEach { n -> FilterChip(selected = dager == n, onClick = { dager = n }, label = { Text("$n dager") }) } }
        val medLogg = remember(d.maltider, dager, idag) { Analyse.dagerMedLogg(d, idag, dager) }
        Overskrift("Snitt per dag")
        Gruppe {
            if (medLogg.isEmpty()) Text("Her kommer snittet når du har logget noe.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            else Column(Modifier.padding(14.dp)) {
                NaeringRad(d.inn.vises(), { Analyse.snitt(d, it, idag, dager) ?: 0.0 }, strek = true)
                Text("Bygger på ${medLogg.size} ${if (medLogg.size == 1) "dag" else "dager"} med logg. Dager uten logg teller ikke.", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 10.dp))
            }
        }
        val oftest = remember(d.maltider, idag) { Analyse.oftest(d, idag) }
        if (oftest.isNotEmpty()) {
            Overskrift("Spiser du oftest · 30 dager")
            Gruppe { Column(Modifier.padding(vertical = 6.dp)) { oftest.forEach { (navn, n) -> Row(Modifier.padding(horizontal = 16.dp, vertical = 7.dp)) { Text(navn, Modifier.weight(1f)); Text(if (n == 1) "1 gang" else "$n ganger", color = MaterialTheme.colorScheme.onSurfaceVariant) } } } }
        }
        if (d.inn.symptomerPa) SammenMedSymptomer(d, plager, idag)
    }
}

@Composable
private fun SammenMedSymptomer(d: Data, plager: List<Plage>?, idag: LocalDate) {
    Overskrift("Mat og plager fra Symptomer · 90 dager")
    Gruppe { Column(Modifier.padding(16.dp)) {
        val med = plager?.filter { it.dager.isNotEmpty() }.orEmpty()
        if (plager == null) { Text("Symptomer er ikke hentet ennå. Den hentes når du er på nett."); return@Column }
        if (med.isEmpty()) { Text("Ingen plager er logget i Symptomer."); return@Column }
        var valgt by rememberSaveable { mutableStateOf(med.maxBy { it.dager.size }.navn) }
        val p = med.firstOrNull { it.navn == valgt } ?: med.first()
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { med.forEach { x -> FilterChip(selected = x.navn == p.navn, onClick = { valgt = x.navn }, label = { Text(x.navn) }) } }
        val s = remember(d.maltider, p, idag) { Analyse.sammen(d, p, idag) }
        if (s.isNullOrEmpty()) { Text("For tidlig å si noe. Det trengs minst ${Analyse.MIN_DAGER} dager med mat, og minst ${Analyse.MIN_MED} dager både med og uten en matvare.", modifier = Modifier.padding(top = 8.dp)); return@Column }
        Text("Dager med ${p.navn.lowercase()} logget", style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(top = 10.dp))
        s.forEach { x -> Column(Modifier.padding(top = 10.dp)) {
            Text(x.mat, style = MaterialTheme.typography.titleSmall)
            Text("${x.medPlage} av ${x.med} dager med · ${x.utenPlage} av ${x.uten} dager uten", color = MaterialTheme.colorScheme.onSurfaceVariant)
        } }
        Text("Tallene viser bare hva som skjedde samme dag. De sier ikke hva som er grunnen. Lurer du på noe, ta det med til legen.", style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 14.dp))
    } }
}
