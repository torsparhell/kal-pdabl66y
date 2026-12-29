package no.sparhell.prove

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import java.time.LocalDate

@Composable
fun Topp(tittel: String, tilbake: (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (tilbake != null) {
            IconButton(onClick = tilbake, modifier = Modifier.semantics { contentDescription = "Tilbake" }) { Pil() }
        }
        Text(tittel, style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(horizontal = 8.dp))
    }
}

private val ListeKant = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp)

@Composable
fun RomListe(rom: List<Rom>, oppgaver: List<Oppgave>, iDag: LocalDate, aapne: (Rom) -> Unit) {
    Column(Modifier.fillMaxSize()) {
        Topp("Rom")
        LazyColumn(contentPadding = ListeKant, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(rom, key = { it.id }) { r ->
                val antall = Regler.aaGjore(oppgaver.filter { it.romId == r.id }, iDag).size
                RomKort(r.navn, antall) { aapne(r) }
            }
        }
    }
}

@Composable
private fun RomKort(navn: String, antall: Int, aapne: () -> Unit) {
    Card(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().clickable(onClick = aapne).padding(20.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Column(Modifier.weight(1f)) {
                Text(navn, style = MaterialTheme.typography.titleLarge)
                Text(
                    if (antall == 0) "Ingenting å gjøre" else "$antall å gjøre",
                    color = if (antall == 0) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.primary,
                )
            }
            Pil(motHoyre = true)
        }
    }
}

@Composable
fun RomSkjerm(
    rom: Rom, oppgaver: List<Oppgave>, iDag: LocalDate, tilbake: () -> Unit, ny: () -> Unit,
    aapne: (Oppgave) -> Unit, kryssAv: (Oppgave) -> Unit,
) {
    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize()) {
            Topp(rom.navn, tilbake)
            if (oppgaver.isEmpty()) Text("Ingen oppgaver ennå.", Modifier.padding(16.dp))
            LazyColumn(contentPadding = ListeKant, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(oppgaver, key = { it.id }) { o -> Rad(o, iDag, null, { aapne(o) }, { kryssAv(o) }) }
            }
        }
        ExtendedFloatingActionButton(
            onClick = ny,
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp).semantics { contentDescription = "Ny oppgave" },
        ) {
            Text("+ Ny", Modifier.clearAndSetSemantics { })
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GjoreSkjerm(rom: List<Rom>, oppgaver: List<Oppgave>, iDag: LocalDate, aapne: (Oppgave) -> Unit, kryssAv: (Oppgave) -> Unit) {
    var bare by rememberSaveable { mutableStateOf<Person?>(null) }
    val liste = Regler.aaGjore(oppgaver, iDag, bare)
    Column(Modifier.fillMaxSize()) {
        Topp("Å gjøre")
        Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf<Person?>(null, Person.ANNA, Person.BJORN).forEach { p ->
                FilterChip(selected = bare == p, onClick = { bare = p }, label = { Text(p?.navn ?: "Alle") })
            }
        }
        if (liste.isEmpty()) Text("Alt er gjort. Fint!", Modifier.padding(16.dp))
        LazyColumn(contentPadding = ListeKant, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            items(liste, key = { it.id }) { o ->
                Rad(o, iDag, rom.find { it.id == o.romId }?.navn, { aapne(o) }, { kryssAv(o) })
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Rad(o: Oppgave, iDag: LocalDate, romNavn: String?, aapne: () -> Unit, kryssAv: () -> Unit) {
    val status = Regler.statusTekst(o, iDag)
    Card(Modifier.fillMaxWidth()) {
        Row(Modifier.padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    o.navn,
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.fillMaxWidth().clickable(onClick = aapne).padding(vertical = 4.dp),
                )
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(status, style = MaterialTheme.typography.bodyMedium)
                    if (romNavn != null) {
                        Text(romNavn, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                Maaler(o, iDag)
            }
            FilledTonalIconButton(
                onClick = kryssAv,
                modifier = Modifier.padding(start = 12.dp).semantics { contentDescription = "Gjort: ${o.navn}" },
            ) { Hake() }
        }
    }
}

/** Full rett etter at oppgaven er gjort, tom ved forfall. Over tiden får hele sporet gullfarge. */
@Composable
private fun Maaler(o: Oppgave, iDag: LocalDate) {
    val dager = Regler.dagerIgjen(o, iDag)
    val andel = if (dager == null) 0f else (dager.toFloat() / o.intervallDager.coerceAtLeast(1)).coerceIn(0f, 1f)
    val spor = if (dager != null && dager < 0) MaterialTheme.colorScheme.tertiary else MaterialTheme.colorScheme.outlineVariant
    val fyll = MaterialTheme.colorScheme.primary
    Canvas(Modifier.fillMaxWidth().padding(top = 6.dp, bottom = 4.dp).height(8.dp)) {
        val runding = CornerRadius(size.height / 2)
        drawRoundRect(spor, cornerRadius = runding)
        if (andel > 0f) drawRoundRect(fyll, size = Size(size.width * andel, size.height), cornerRadius = runding)
    }
}
