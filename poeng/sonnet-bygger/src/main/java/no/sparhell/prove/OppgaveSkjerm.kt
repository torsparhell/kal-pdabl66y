package no.sparhell.prove

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalDate

private val Maaneder = listOf(
    "januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember",
)

fun maanedsnavn(maaned: Int): String = Maaneder[maaned - 1]

private fun hvemTekst(h: Hvem): String = when (h) {
    Hvem.BEGGE -> "Begge"
    Hvem.ANNENHVER -> "Annenhver"
    Hvem.ANNA -> Person.ANNA.navn
    Hvem.BJORN -> Person.BJORN.navn
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OppgaveSkjerm(
    oppgave: Oppgave, gjort: List<Gjort>, lager: Lager, iDag: LocalDate,
    tilbake: () -> Unit, endre: (Map<String, Any?>) -> Unit,
) {
    var navn by remember(oppgave.id) { mutableStateOf(oppgave.navn) }
    var intervall by remember(oppgave.id) { mutableStateOf(oppgave.intervallDager.toString()) }

    // Tar inn endringer fra den andre telefonen uten å forstyrre det som skrives.
    LaunchedEffect(oppgave.navn, oppgave.intervallDager) {
        val siste = lager.innhold.value.oppgaver.find { it.id == oppgave.id } ?: return@LaunchedEffect
        if (navn.isNotBlank() && navn.trim() != siste.navn) navn = siste.navn
        val tall = intervall.toIntOrNull()
        if (tall != null && tall > 0 && tall != siste.intervallDager) intervall = siste.intervallDager.toString()
    }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Topp("Oppgave", tilbake)
        Column(Modifier.padding(horizontal = 16.dp, vertical = 8.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            val sist = oppgave.sistGjort
            val av = gjort.lastOrNull { it.oppgaveId == oppgave.id && it.dato == sist }
            Text(
                if (sist == null) "Aldri gjort"
                else "Sist gjort ${sist.dayOfMonth}. ${maanedsnavn(sist.monthValue)} ${sist.year}" +
                    (if (av != null) " av ${av.person.navn}" else ""),
            )
            Text(Regler.statusTekst(oppgave, iDag), color = MaterialTheme.colorScheme.primary)
            OutlinedTextField(
                value = navn,
                onValueChange = {
                    navn = it
                    if (it.isNotBlank()) endre(mapOf("navn" to it.trim()))
                },
                label = { Text("Navn") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            OutlinedTextField(
                value = intervall,
                onValueChange = { ny ->
                    intervall = ny.filter { it in '0'..'9' }.take(4)
                    val tall = intervall.toIntOrNull()
                    if (tall != null && tall > 0) endre(mapOf("intervallDager" to tall))
                },
                label = { Text("Intervall (dager)") },
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Text("Innsats", style = MaterialTheme.typography.titleSmall)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("Lett", "Middels", "Tung").forEachIndexed { i, tekst ->
                    FilterChip(selected = oppgave.innsats == i + 1, onClick = { endre(mapOf("innsats" to i + 1)) }, label = { Text(tekst) })
                }
            }
            Text("Hvem", style = MaterialTheme.typography.titleSmall)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Hvem.values().forEach { h ->
                    FilterChip(selected = oppgave.hvem == h, onClick = { endre(mapOf("hvem" to h)) }, label = { Text(hvemTekst(h)) })
                }
            }
            if (oppgave.hvem == Hvem.ANNENHVER) Text("Nå er det ${oppgave.tur.navn} sin tur")
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Pause", Modifier.weight(1f))
                Switch(checked = oppgave.pauset, onCheckedChange = { endre(mapOf("pauset" to it)) })
            }
        }
    }
}

@Composable
fun NyOppgaveSkjerm(tilbake: () -> Unit, lagre: (String) -> Unit) {
    var navn by rememberSaveable { mutableStateOf("") }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Topp("Ny oppgave", tilbake)
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            OutlinedTextField(
                value = navn,
                onValueChange = { navn = it },
                label = { Text("Navn") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
            Text("Gjentas hver uke. Det kan du endre etterpå.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            Button(onClick = { lagre(navn.trim()) }, enabled = navn.isNotBlank()) { Text("Lagre") }
        }
    }
}
