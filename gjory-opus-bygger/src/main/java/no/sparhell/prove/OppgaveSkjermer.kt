package no.sparhell.prove

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.util.UUID

/** En oppgave som kan endres. Hver endring lagres med en gang. */
@Composable
fun OppgaveSkjerm(o: Oppgave, lager: Lager, iDag: LocalDate, gjort: List<Gjort>, onTilbake: () -> Unit, onEndre: (Map<String, Any?>) -> Unit) {
    var navn by remember(o.id) { mutableStateOf(o.navn) }
    var dager by remember(o.id) { mutableStateOf(o.intervallDager.toString()) }

    // Endrer den andre telefonen oppgaven, skal feltene følge med. Lageret leses på nytt, for o kan være ett tastetrykk gammel.
    LaunchedEffect(o.navn, o.intervallDager) {
        val naa = lager.innhold.value.oppgaver.find { it.id == o.id } ?: return@LaunchedEffect
        if (navn.isNotBlank() && navn.trim() != naa.navn) navn = naa.navn
        val skrevet = lesDager(dager)
        if (skrevet != null && skrevet != naa.intervallDager) dager = naa.intervallDager.toString()
    }

    Column(Modifier.fillMaxSize().imePadding()) {
        Topp("Oppgave", onTilbake)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Surface(shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surface, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(Regler.statusTekst(o, iDag), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                    Maaler(andelIgjen(o, iDag))
                    Text(sistGjortTekst(o, gjort), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Oppgavefelter(
                navn = navn,
                onNavn = {
                    navn = it
                    if (it.isNotBlank()) onEndre(mapOf("navn" to it.trim()))
                },
                dager = dager,
                onDager = {
                    dager = it
                    lesDager(it)?.let { antall -> onEndre(mapOf("intervallDager" to antall)) }
                },
                innsats = o.innsats,
                onInnsats = { onEndre(mapOf("innsats" to it)) },
                hvem = o.hvem,
                onHvem = { onEndre(mapOf("hvem" to it)) },
                visNavnefeil = navn.isBlank(),
            )
            Pausevalg(o.pauset) { onEndre(mapOf("pauset" to it)) }
        }
    }
}

@Composable
private fun Pausevalg(pauset: Boolean, onEndre: (Boolean) -> Unit) {
    val farger = MaterialTheme.colorScheme
    Surface(shape = RoundedCornerShape(18.dp), color = farger.surface, modifier = Modifier.fillMaxWidth()) {
        Row(
            Modifier
                .toggleable(value = pauset, role = Role.Switch, onValueChange = onEndre)
                .heightIn(min = 56.dp)
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("Pause", Modifier.weight(1f), style = MaterialTheme.typography.titleMedium)
            Switch(
                checked = pauset,
                onCheckedChange = null,
                colors = SwitchDefaults.colors(uncheckedTrackColor = farger.surfaceVariant),
            )
        }
    }
}

@Composable
fun NyOppgaveSkjerm(rom: Rom, meg: Person, onTilbake: () -> Unit, onLagre: (Oppgave) -> Unit) {
    var navn by rememberSaveable { mutableStateOf("") }
    var dager by rememberSaveable { mutableStateOf("7") }
    var innsats by rememberSaveable { mutableStateOf(1) }
    var hvem by rememberSaveable { mutableStateOf(Hvem.BEGGE) }
    val antallDager = lesDager(dager)

    Column(Modifier.fillMaxSize().imePadding()) {
        Topp("Ny oppgave i ${rom.navn}", onTilbake)
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Oppgavefelter(
                navn = navn, onNavn = { navn = it },
                dager = dager, onDager = { dager = it },
                innsats = innsats, onInnsats = { innsats = it },
                hvem = hvem, onHvem = { hvem = it },
                visNavnefeil = false,
            )
            Button(
                onClick = {
                    if (antallDager != null) {
                        onLagre(Oppgave(UUID.randomUUID().toString(), rom.id, navn.trim(), antallDager, innsats, hvem, tur = meg))
                    }
                },
                enabled = navn.isNotBlank() && antallDager != null,
                modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
            ) { Text("Lagre") }
        }
    }
}

/** Feltene som er like når en oppgave lages og når den endres. */
@Composable
private fun Oppgavefelter(
    navn: String, onNavn: (String) -> Unit,
    dager: String, onDager: (String) -> Unit,
    innsats: Int, onInnsats: (Int) -> Unit,
    hvem: Hvem, onHvem: (Hvem) -> Unit,
    visNavnefeil: Boolean,
) {
    val dagerFeil = lesDager(dager) == null
    OutlinedTextField(
        value = navn,
        onValueChange = onNavn,
        label = { Text("Navn") },
        singleLine = true,
        isError = visNavnefeil,
        supportingText = if (visNavnefeil) ({ Text("Oppgaven må ha et navn") }) else null,
        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
        modifier = Modifier.fillMaxWidth(),
    )
    OutlinedTextField(
        value = dager,
        onValueChange = { ny -> onDager(ny.filter { it in '0'..'9' }.take(4)) },
        label = { Text("Dager mellom hver gang") },
        singleLine = true,
        isError = dagerFeil,
        supportingText = if (dagerFeil) ({ Text("Skriv et tall fra 1 til 3650") }) else null,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
        modifier = Modifier.fillMaxWidth(),
    )
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("Innsats", style = MaterialTheme.typography.titleSmall)
        Valgrad(listOf(1, 2, 3), innsats, ::innsatsTekst, onInnsats)
    }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("Hvem", style = MaterialTheme.typography.titleSmall)
        Valgrad(Hvem.entries, hvem, { it.tekst() }, onHvem)
    }
}
