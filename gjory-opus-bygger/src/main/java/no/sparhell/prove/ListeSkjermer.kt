package no.sparhell.prove

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.time.LocalDate

// Luft nederst, så den siste raden ikke havner under knappen eller snackbaren.
private val Listekant = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 96.dp)

@Composable
fun RomSkjerm(innhold: Innhold, iDag: LocalDate, onRom: (Rom) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        Topp("Huset vårt")
        LazyColumn(Modifier.weight(1f), contentPadding = Listekant, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (innhold.rom.isEmpty()) item { TomListe("Ingen rom ennå") }
            items(innhold.rom, key = { it.id }) { rom ->
                val antall = Regler.aaGjore(innhold.oppgaver.filter { it.romId == rom.id }, iDag).size
                Romrad(rom, antall) { onRom(rom) }
            }
        }
    }
}

@Composable
private fun Romrad(rom: Rom, antall: Int, onClick: () -> Unit) {
    val farger = MaterialTheme.colorScheme
    Surface(onClick = onClick, shape = RoundedCornerShape(18.dp), color = farger.surface, modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 18.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(rom.navn, style = MaterialTheme.typography.titleLarge)
                Text(
                    if (antall == 0) "Ingenting å gjøre" else "$antall å gjøre",
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = if (antall == 0) FontWeight.Normal else FontWeight.Medium,
                    color = if (antall == 0) farger.onSurfaceVariant else farger.tertiary,
                )
            }
            Ikon(Tegn.FREM, farge = farger.onSurfaceVariant)
        }
    }
}

@Composable
fun EtRomSkjerm(
    rom: Rom, innhold: Innhold, iDag: LocalDate,
    onTilbake: () -> Unit, onOppgave: (Oppgave) -> Unit, onGjort: (Oppgave) -> Unit,
) {
    // Det som haster mest først, det som er på pause sist.
    val oppgaver = innhold.oppgaver
        .filter { it.romId == rom.id && !it.slettet }
        .sortedWith(compareBy({ Regler.dagerIgjen(it, iDag) ?: Int.MAX_VALUE }, { Regler.sorteringsnokkel(it.navn) }))
    Column(Modifier.fillMaxSize()) {
        Topp(rom.navn, onTilbake)
        LazyColumn(Modifier.weight(1f), contentPadding = Listekant, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (oppgaver.isEmpty()) item { TomListe("Ingen oppgaver her ennå") }
            items(oppgaver, key = { it.id }) { o -> Oppgaverad(o, iDag, null, { onOppgave(o) }, { onGjort(o) }) }
        }
    }
}

@Composable
fun AaGjoreSkjerm(innhold: Innhold, iDag: LocalDate, onOppgave: (Oppgave) -> Unit, onGjort: (Oppgave) -> Unit) {
    var bare by rememberSaveable { mutableStateOf<Person?>(null) }
    val oppgaver = Regler.aaGjore(innhold.oppgaver, iDag, bare)
    val romnavn = innhold.rom.associate { it.id to it.navn }
    Column(Modifier.fillMaxSize()) {
        Topp("Dette venter")
        Valgrad(
            valg = listOf(null, Person.ANNA, Person.BJORN),
            valgt = bare,
            tekst = { it?.navn ?: "Alle" },
            onValgt = { bare = it },
            modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 10.dp),
        )
        LazyColumn(Modifier.weight(1f), contentPadding = Listekant, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            if (oppgaver.isEmpty()) item { TomListe("Ingenting å gjøre nå") }
            items(oppgaver, key = { it.id }) { o -> Oppgaverad(o, iDag, romnavn[o.romId], { onOppgave(o) }, { onGjort(o) }) }
        }
    }
}
