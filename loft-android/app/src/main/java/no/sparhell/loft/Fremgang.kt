@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.loft

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.LocalFireDepartment
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.MilitaryTech
import androidx.compose.material.icons.outlined.Pets
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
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

/** Spillkortet øverst i Økt: ukesmål-ring, ukerekke, nivå og «elefanten». Hver del kan slås av i Innstillinger. */
@Composable
fun SpillKort(d: Data) {
    val f = d.innst.feiring
    if (!f.ring && !f.rekke && !f.xp && !f.elefant) return
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                if (f.ring) {
                    val antall = okterDenneUka(d)
                    Ring(antall.toFloat() / d.innst.ukesmaal.coerceAtLeast(1), Modifier.size(48.dp))
                    Text("$antall av ${d.innst.ukesmaal} økter denne uka", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                }
                if (f.rekke) {
                    val rekke = ukerekke(d)
                    if (rekke > 0) Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Outlined.LocalFireDepartment, null, tint = MaterialTheme.colorScheme.tertiary)
                        Text(if (rekke == 1) "1 uke" else "$rekke uker", style = MaterialTheme.typography.titleSmall)
                    }
                }
            }
            if (f.xp) {
                val x = xp(d)
                val (n, inne, krav) = nivaa(x)
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row { Text("Nivå $n", style = MaterialTheme.typography.titleSmall); Spacer(Modifier.weight(1f)); Text("$inne av $krav XP", style = MaterialTheme.typography.bodySmall) }
                    LinearProgressIndicator(progress = { inne.toFloat() / krav }, modifier = Modifier.fillMaxWidth())
                }
            }
            if (f.elefant) {
                val mnd = LocalDate.now().withDayOfMonth(1)
                elefantTekst(totaltKg(d.ferdigeOkter.filter { !it.dato.isBefore(mnd) }))?.let { t ->
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(Icons.Outlined.Pets, null, tint = MaterialTheme.colorScheme.primary)
                        Text(t, style = MaterialTheme.typography.bodyMedium)
                    }
                }
            }
        }
    }
}

@Composable
fun Ring(andel: Float, modifier: Modifier = Modifier) {
    val bakgrunn = MaterialTheme.colorScheme.surfaceVariant
    val farge = MaterialTheme.colorScheme.primary
    Canvas(modifier) {
        val b = size.minDimension * 0.14f
        val s = Size(size.minDimension - b, size.minDimension - b)
        val o = Offset(b / 2, b / 2)
        drawArc(bakgrunn, 0f, 360f, false, o, s, style = Stroke(b))
        drawArc(farge, -90f, 360f * andel.coerceIn(0f, 1f), false, o, s, style = Stroke(b, cap = StrokeCap.Round))
    }
}

/** Fanen Fremgang: graf per øvelse, tonn per uke, merker og lenke til rekordlista. */
@Composable
fun FremgangFane(onRekorder: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val brukte = d.synligeOvelser.filter { o -> d.ferdigeOkter.any { k -> k.ovelser.any { it.ovelseId == o.id } } }
    var valgtId by remember { mutableStateOf<String?>(null) }
    val valgt = brukte.firstOrNull { it.id == valgtId } ?: brukte.firstOrNull()
    var graf by remember { mutableStateOf(Graf.KG) }

    Scaffold(topBar = { Topp("Fremgang") }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (valgt == null) {
                Text("Når du har fullført en økt, ser du fremgangen din her.", style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
            } else {
                var meny by remember { mutableStateOf(false) }
                Box {
                    OutlinedButton(onClick = { meny = true }) { Text(valgt.navn); Icon(Icons.Filled.ArrowDropDown, null) }
                    DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
                        brukte.forEach { o -> DropdownMenuItem(text = { Text(o.navn) }, onClick = { valgtId = o.id; meny = false }) }
                    }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Graf.entries.forEach { g -> FilterChip(selected = graf == g, onClick = { graf = g }, label = { Text(g.tekst) }) }
                }
                val punkter = grafPunkter(d, valgt.id, graf)
                Linjegraf(punkter, Modifier.fillMaxWidth().height(180.dp).semantics { contentDescription = "Graf: ${graf.tekst} for ${valgt.navn}" })
                if (punkter.isNotEmpty()) Row {
                    Text(punkter.first().first.format(KortDato), style = MaterialTheme.typography.labelSmall)
                    Spacer(Modifier.weight(1f))
                    Text("Sist: ${kgTekst(Math.round(punkter.last().second * 10) / 10.0)} kg", style = MaterialTheme.typography.labelMedium)
                }
            }

            Card(Modifier.fillMaxWidth()) {
                Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    val uker = tonnPerUke(d)
                    Row { Text("Løftet per uke", style = MaterialTheme.typography.titleSmall); Spacer(Modifier.weight(1f)); Text(tonnTekst(uker.last().second), style = MaterialTheme.typography.titleSmall) }
                    Soylegraf(uker.map { it.second }, Modifier.fillMaxWidth().height(70.dp).semantics { contentDescription = "Søyler: løftet per uke de siste åtte ukene" })
                }
            }

            ListItem(
                headlineContent = { Text("Rekorder") },
                supportingContent = { Text("${beste(d.ferdigeOkter).size} rekorder fordelt på øvelsene") },
                leadingContent = { Icon(Icons.Outlined.EmojiEvents, null) },
                trailingContent = { Icon(Icons.Outlined.ChevronRight, null) },
                modifier = Modifier.fillMaxWidth().clickable(onClick = onRekorder),
            )

            if (d.innst.feiring.merker) {
                Text("Merker", style = MaterialTheme.typography.titleMedium)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    merker(d).forEach { m ->
                        AssistChip(
                            onClick = { Bobler.vis(Boble(m.navn, if (m.oppnaadd) "Oppnådd: ${m.tekst.lowercase(Norsk)}" else m.tekst)) },
                            label = { Text(m.navn) },
                            leadingIcon = { Icon(if (m.oppnaadd) Icons.Outlined.MilitaryTech else Icons.Outlined.Lock, null) },
                            enabled = true,
                        )
                    }
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

@Composable
fun Linjegraf(punkter: List<Pair<LocalDate, Double>>, modifier: Modifier = Modifier) {
    val linje = MaterialTheme.colorScheme.primary
    val rekord = MaterialTheme.colorScheme.tertiary
    val akse = MaterialTheme.colorScheme.outlineVariant
    Canvas(modifier) {
        drawLine(akse, Offset(0f, size.height - 1), Offset(size.width, size.height - 1), 2f)
        if (punkter.isEmpty()) return@Canvas
        val maks = punkter.maxOf { it.second }.coerceAtLeast(1.0)
        val min = (punkter.minOf { it.second } * 0.85).coerceAtMost(maks * 0.99)
        val n = punkter.size
        fun x(i: Int) = if (n == 1) size.width / 2 else 12f + i * (size.width - 24f) / (n - 1)
        fun y(v: Double) = (size.height - 12f) - ((v - min) / (maks - min)).toFloat() * (size.height - 28f)
        for (i in 1 until n) drawLine(linje, Offset(x(i - 1), y(punkter[i - 1].second)), Offset(x(i), y(punkter[i].second)), 6f, cap = StrokeCap.Round)
        punkter.forEachIndexed { i, p -> drawCircle(if (p.second >= maks) rekord else linje, if (p.second >= maks) 11f else 7f, Offset(x(i), y(p.second))) }
    }
}

@Composable
fun Soylegraf(verdier: List<Double>, modifier: Modifier = Modifier) {
    val farge = MaterialTheme.colorScheme.primary
    val svak = MaterialTheme.colorScheme.primaryContainer
    Canvas(modifier) {
        val maks = (verdier.maxOrNull() ?: 0.0).coerceAtLeast(1.0)
        val bredde = size.width / (verdier.size * 1.4f)
        verdier.forEachIndexed { i, v ->
            val h = (v / maks).toFloat() * size.height
            drawRect(if (i == verdier.lastIndex) farge else svak, Offset(i * bredde * 1.4f, size.height - h), Size(bredde, h.coerceAtLeast(2f)))
        }
    }
}

/** Alle rekordene, gruppert per øvelse. */
@Composable
fun RekorderSkjerm(onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val alle = beste(d.ferdigeOkter).values.groupBy { it.ovelseId }
    Scaffold(topBar = {
        TopAppBar(title = { Text("Rekorder") }, navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } })
    }) { innrykk ->
        LazyColumn(Modifier.padding(innrykk).fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (alle.isEmpty()) item { Text("Ingen rekorder ennå.", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            items(alle.entries.toList(), key = { it.key }) { (id, liste) ->
                Card(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(d.ovelse(id)?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium)
                        liste.sortedBy { it.type.ordinal }.forEach { r ->
                            Row {
                                Text(r.type.tekst, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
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
    }
}
