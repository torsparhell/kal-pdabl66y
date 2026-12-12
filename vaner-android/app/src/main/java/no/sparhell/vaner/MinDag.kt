@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.vaner

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.time.LocalDate

/** Knappen som flytter en vane eller oppgave til en annen blokk den dagen. */
@Composable
fun FlyttKnapp(navn: String, naa: Blokk, onVelg: (Blokk) -> Unit) {
    var meny by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { meny = true }, modifier = Modifier.size(48.dp)) {
            Icon(Icons.Filled.MoreVert, contentDescription = "Flytt $navn til en annen del av dagen")
        }
        DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
            Blokk.entries.filter { it != naa }.forEach { b ->
                DropdownMenuItem(text = { Text("Flytt til ${b.tekst.lowercase()}") }, onClick = { meny = false; onVelg(b) })
            }
        }
    }
}

/** Min dag: valgt dag delt i Morgen, Formiddag, Ettermiddag og Kveld, med dagens vaner og planlagte oppgaver og tidssummen i hver blokk. */
@Composable
fun MinDagSkjerm(d: Data, idag: LocalDate, modifier: Modifier, onApne: (String) -> Unit, onOppgave: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var valgt by remember(idag) { mutableStateOf(idag) }
    val vaner = d.dagensVaner(valgt)
    val oppgaver = d.oppgaverPaa(valgt)
    LazyColumn(
        modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        item {
            Column(Modifier.padding(top = 24.dp, start = 4.dp, bottom = 4.dp, end = 104.dp)) {
                Text(valgt.format(DagFormat).stor(), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("Min dag", style = MaterialTheme.typography.headlineMedium)
            }
        }
        item {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { valgt = valgt.minusDays(1) }) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = "Forrige dag") }
                Text(
                    if (valgt == idag) "I dag" else datoTekst(valgt, idag).stor(),
                    style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                )
                if (valgt != idag) TextButton(onClick = { valgt = idag }) { Text("Til i dag") }
                IconButton(onClick = { valgt = valgt.plusDays(1) }) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = "Neste dag") }
            }
        }
        Blokk.entries.forEach { b ->
            val v = vaner.filter { d.blokkVane(it, valgt) == b }
            val o = oppgaver.filter { d.blokkOppgave(it, valgt) == b }
            val sum = v.sumMinutter() + o.sumOf { it.estimat }
            item(key = "h-$b") {
                Row(Modifier.fillMaxWidth().padding(start = 4.dp, end = 4.dp, top = 12.dp, bottom = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("${b.tekst} · ${b.tidsrom}", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
                    Text("Sum: ${varighetTekst(sum)}", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (v.isEmpty() && o.isEmpty()) item(key = "t-$b") {
                Text("Ingenting her", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.outline, modifier = Modifier.padding(start = 4.dp, bottom = 4.dp))
            }
            items(v, key = { "v-$b-${it.id}" }) { vane ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { VaneRad(d, vane, valgt) { onApne(vane.id) } }
                    FlyttKnapp(vane.navn, b) { Lager.flyttTilBlokk(ctx, valgt, "v:${vane.id}", it) }
                }
            }
            items(o, key = { "o-$b-${it.id}" }) { opp ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { OppgaveRad(opp, onRediger = { onOppgave(opp.id) }) }
                    FlyttKnapp(opp.tittel, b) { Lager.flyttTilBlokk(ctx, valgt, "o:${opp.id}", it) }
                }
            }
        }
        if (vaner.isEmpty() && oppgaver.isEmpty()) item {
            Text(
                "Ingen vaner eller oppgaver denne dagen. Planlegg en oppgave på denne dagen under Oppgaver, så dukker den opp her.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 12.dp),
            )
        }
    }
}
