package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.collect
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Home
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale

private val datoFormat = DateTimeFormatter.ofPattern("d. MMMM yyyy", Locale.forLanguageTag("nb-NO"))

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { App(Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))), LocalDate.now(), Person.ANNA) }
    }
}

private val lyst = lightColorScheme(
    primary = Color(0xFF00695C), onPrimary = Color.White,
    secondary = Color(0xFF1565C0), onSecondary = Color.White,
    tertiary = Color(0xFF7B1FA2), onTertiary = Color.White,
    background = Color(0xFFF7F5F0), surface = Color(0xFFFFFFFF),
    onBackground = Color(0xFF1A1A1A), onSurface = Color(0xFF1A1A1A)
)
private val mork = darkColorScheme(
    primary = Color(0xFF80CBC4), onPrimary = Color(0xFF00332E),
    secondary = Color(0xFF90CAF9), onSecondary = Color(0xFF001E39),
    tertiary = Color(0xFFCE93D8), onTertiary = Color(0xFF2D0033),
    background = Color(0xFF121212), surface = Color(0xFF1E1E1E),
    onBackground = Color(0xFFE8E8E8), onSurface = Color(0xFFE8E8E8)
)

private fun maanedNavn(ym: YearMonth): String {
    val navn = listOf("januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember")
    return "${navn[ym.monthValue - 1]} ${ym.year}"
}

@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) {
    val config = LocalConfiguration.current
    val dark = (config.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) == android.content.res.Configuration.UI_MODE_NIGHT_YES
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }
    var innhold by remember { mutableStateOf(Innhold()) }
    var fanen by remember { mutableStateOf(0) } // 0 Rom, 1 Å gjøre, 2 Grafer
    var valgtRomId by remember { mutableStateOf<String?>(null) }
    var valgtOppgaveId by remember { mutableStateOf<String?>(null) }
    var nyOppgaveModus by remember { mutableStateOf(false) }
    var filter by remember { mutableStateOf<Person?>(null) }
    var valgtMaaned by remember { mutableStateOf(YearMonth.of(iDag.year, iDag.monthValue)) }

    fun synkIO() {
        scope.launch { withContext(Dispatchers.IO) { lager.synk() } }
    }
    LaunchedEffect(Unit) {
        withContext(Dispatchers.IO) { lager.synk() }
        innhold = lager.innhold.value
    }
    // Hold lokal tilstand synket med lageret
    LaunchedEffect(Unit) {
        lager.innhold.collect { innhold = it }
    }

    fun gjortOppgave(id: String) {
        val g = lager.gjort(id, meg, iDag)
        synkIO()
        scope.launch {
            val result = snackbarHostState.showSnackbar("Gjort", actionLabel = "Angre", withDismissAction = true)
            if (result == SnackbarResult.ActionPerformed) {
                lager.angre(g.id)
                synkIO()
            }
        }
    }
    fun endre(id: String, felt: Map<String, Any?>) {
        lager.endreOppgave(id, felt)
        synkIO()
    }

    BackHandler {
        if (nyOppgaveModus) nyOppgaveModus = false
        else if (valgtOppgaveId != null) valgtOppgaveId = null
        else if (valgtRomId != null) valgtRomId = null
    }

    val alleAaGjore = Regler.aaGjore(innhold.oppgaver, iDag)
    val aaGjoreListe = Regler.aaGjore(innhold.oppgaver, iDag, filter)
    val romListe = innhold.rom
    val valgtRom = romListe.firstOrNull { it.id == valgtRomId }
    val valgtOppgave = innhold.oppgaver.firstOrNull { it.id == valgtOppgaveId }

    androidx.compose.material3.MaterialTheme(colorScheme = if (dark) mork else lyst) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            bottomBar = {
                NavigationBar {
                    NavigationBarItem(selected = fanen == 0, onClick = { fanen = 0; valgtRomId = null; valgtOppgaveId = null; nyOppgaveModus = false }, icon = { Icon(Icons.Filled.Home, contentDescription = "Rom") }, label = { Text("Rom") })
                    NavigationBarItem(selected = fanen == 1, onClick = { fanen = 1; valgtRomId = null; valgtOppgaveId = null; nyOppgaveModus = false }, icon = { Icon(Icons.Filled.Check, contentDescription = "Å gjøre") }, label = { Text("Å gjøre") })
                    NavigationBarItem(selected = fanen == 2, onClick = { fanen = 2; valgtRomId = null; valgtOppgaveId = null; nyOppgaveModus = false }, icon = { Icon(Icons.Filled.BarChart, contentDescription = "Grafer") }, label = { Text("Grafer") })
                }
            }
        ) { padding ->
            Column(Modifier.fillMaxSize().padding(padding).padding(16.dp)) {
                if (valgtOppgave != null) {
                    OppgaveDetalj(valgtOppgave, innhold.gjort, onBack = { valgtOppgaveId = null }, onEndre = { endre(valgtOppgave.id, it) }, onGjort = { gjortOppgave(valgtOppgave.id) })
                } else when (fanen) {
                    0 -> if (nyOppgaveModus) {
                        NyOppgaveSkjema(valgtRomId) { navn ->
                            val ny = Oppgave(java.util.UUID.randomUUID().toString(), valgtRomId ?: "", navn, 7, 1, Hvem.BEGGE)
                            lager.nyOppgave(ny); synkIO(); nyOppgaveModus = false
                        }
                    } else if (valgtRom != null) {
                        val oppgaverIRom = Regler.sortertRom(innhold.oppgaver.filter { it.romId == valgtRom.id }, iDag)
                        Column {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                IconButton(onClick = { valgtRomId = null }, modifier = Modifier.semantics { contentDescription = "Tilbake" }) {
                                    Icon(Icons.Filled.ArrowBack, contentDescription = "Tilbake")
                                }
                                Text(valgtRom.navn, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                                Spacer(Modifier.weight(1f))
                                Button(onClick = { nyOppgaveModus = true }, modifier = Modifier.semantics { contentDescription = "Ny oppgave" }) { Text("Ny oppgave") }
                            }
                            Spacer(Modifier.height(12.dp))
                            LazyColumn {
                                items(oppgaverIRom) { o ->
                                    OppgaveRad(o, iDag, onGjort = { gjortOppgave(o.id) }, onClickNavn = { valgtOppgaveId = o.id })
                                }
                            }
                        }
                    } else {
                        Text("Rom", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(12.dp))
                        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            items(romListe) { rom ->
                                val antall = alleAaGjore.count { it.romId == rom.id }
                                Card(onClick = { valgtRomId = rom.id }, modifier = Modifier.fillMaxWidth()) {
                                    Column(Modifier.padding(16.dp)) {
                                        Text(rom.navn, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                                        Text(if (antall == 1) "1 oppgave bør gjøres" else "$antall oppgaver bør gjøres")
                                    }
                                }
                            }
                        }
                    }
                    1 -> {
                        Text("Å gjøre", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedButton(onClick = { filter = null }) { Text("Alle") }
                            OutlinedButton(onClick = { filter = Person.ANNA }) { Text("Anna") }
                            OutlinedButton(onClick = { filter = Person.BJORN }) { Text("Bjørn") }
                        }
                        Spacer(Modifier.height(12.dp))
                        LazyColumn {
                            items(aaGjoreListe) { o ->
                                OppgaveRad(o, iDag, onGjort = { gjortOppgave(o.id) }, onClickNavn = { valgtOppgaveId = o.id })
                            }
                        }
                    }
                    2 -> {
                        Text("Grafer", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            OutlinedButton(onClick = { valgtMaaned = valgtMaaned.minusMonths(1) }, modifier = Modifier.semantics { contentDescription = "Forrige måned" }) { Text("Forrige måned") }
                            Spacer(Modifier.weight(1f))
                            Text(maanedNavn(valgtMaaned), style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            Spacer(Modifier.weight(1f))
                            OutlinedButton(onClick = { valgtMaaned = valgtMaaned.plusMonths(1) }, modifier = Modifier.semantics { contentDescription = "Neste måned" }) { Text("Neste måned") }
                        }
                        val iMaaned = innhold.gjort.filter { it.dato.year == valgtMaaned.year && it.dato.monthValue == valgtMaaned.monthValue }
                        val annaTot = iMaaned.count { it.person == Person.ANNA }
                        val bjornTot = iMaaned.count { it.person == Person.BJORN }
                        Text("Anna $annaTot", Modifier.padding(top = 8.dp))
                        Text("Bjørn $bjornTot")
                        Spacer(Modifier.height(8.dp))
                        Text("Per dag", fontWeight = FontWeight.Bold)
                        Graf(Regler.perDag(innhold.gjort, valgtMaaned))
                        Spacer(Modifier.height(16.dp))
                        Text("Samlet i måneden", fontWeight = FontWeight.Bold)
                        Graf(Regler.samlet(innhold.gjort, valgtMaaned))
                    }
                }
            }
        }
    }
}

@Composable
fun OppgaveRad(o: Oppgave, iDag: LocalDate, onGjort: () -> Unit, onClickNavn: () -> Unit) {
    Card(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
        Row(Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                androidx.compose.material3.Surface(modifier = Modifier.clickable(onClick = onClickNavn)) {
                    Text(o.navn, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                }
                Text(Regler.statusTekst(o, iDag))
                Maaler(Regler.dagerIgjen(o, iDag))
            }
            Button(onClick = onGjort, modifier = Modifier.semantics { contentDescription = "Gjort: ${o.navn}" }) {
                Icon(Icons.Filled.Check, contentDescription = null)
                Text("Gjort")
            }
        }
    }
}

@Composable
fun Maaler(dager: Int?) {
    if (dager == null) return
    val bane = MaterialTheme.colorScheme.surfaceVariant
    val fylt = MaterialTheme.colorScheme.primary
    val fraksjon = if (dager <= 0) 0.15f else (0.15f + (dager.toFloat() / 14f).coerceIn(0f, 0.85f))
    Canvas(Modifier.fillMaxWidth().height(12.dp).padding(top = 6.dp)) {
        val w = size.width; val h = size.height
        drawRoundRect(bane, topLeft = Offset(0f, 0f), size = Size(w, h), cornerRadius = CornerRadius(h / 2f, h / 2f))
        drawRoundRect(fylt, topLeft = Offset(0f, 0f), size = Size(w * fraksjon, h), cornerRadius = CornerRadius(h / 2f, h / 2f))
    }
}

@Composable
fun Graf(dager: List<Dag>) {
    val max = (dager.maxByOrNull { it.anna + it.bjorn }?.let { it.anna + it.bjorn } ?: 1).coerceAtLeast(1)
    val fargeAnna = MaterialTheme.colorScheme.primary
    val fargeBjorn = MaterialTheme.colorScheme.secondary
    Canvas(Modifier.fillMaxWidth().height(220.dp).padding(top = 8.dp)) {
        if (dager.isEmpty()) return@Canvas
        val barW = size.width / dager.size * 0.7f
        val gap = size.width / dager.size
        val maxH = size.height
        dager.forEachIndexed { i, d ->
            val x = i * gap + (gap - barW) / 2
            val annaH = maxH * d.anna.toFloat() / max
            val bjornH = maxH * d.bjorn.toFloat() / max
            drawRect(fargeAnna, topLeft = Offset(x, maxH - annaH), size = Size(barW, annaH)) // Anna nederst
            if (bjornH > 0) drawRect(fargeBjorn, topLeft = Offset(x, maxH - annaH - bjornH), size = Size(barW, bjornH)) // Bjørn oppå
        }
    }
}

@Composable
fun NyOppgaveSkjema(romId: String?, onLagre: (String) -> Unit) {
    var navn by remember { mutableStateOf("") }
    Column {
        Text("Ny oppgave", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        Spacer(Modifier.height(12.dp))
        TextField(value = navn, onValueChange = { navn = it }, label = { Text("Navn") })
        Spacer(Modifier.height(12.dp))
        Button(onClick = { if (navn.isNotBlank()) onLagre(navn.trim()) }) { Text("Lagre") }
    }
}

@Composable
fun OppgaveDetalj(o: Oppgave, gjortListe: List<Gjort>, onBack: () -> Unit, onEndre: (Map<String, Any?>) -> Unit, onGjort: () -> Unit) {
    val siste = gjortListe.filter { it.oppgaveId == o.id }.maxByOrNull { it.dato }
    Column {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onBack, modifier = Modifier.semantics { contentDescription = "Tilbake" }) {
                Icon(Icons.Filled.ArrowBack, contentDescription = "Tilbake")
            }
            Text(o.navn, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        }
        Spacer(Modifier.height(12.dp))
        TextField(value = o.navn, onValueChange = { if (it != o.navn) onEndre(mapOf("navn" to it)) }, label = { Text("Navn") })
        Spacer(Modifier.height(8.dp))
        var intervallTekst by remember(o.id) { mutableStateOf(o.intervallDager.toString()) }
        LaunchedEffect(o.intervallDager) { intervallTekst = o.intervallDager.toString() }
        TextField(
            value = intervallTekst,
            onValueChange = {
                val renset = it.filter { c -> c.isDigit() }.take(4)
                intervallTekst = renset
                val v = renset.toIntOrNull()
                if (v != null && v > 0 && v != o.intervallDager) onEndre(mapOf("intervallDager" to v))
            },
            label = { Text("Intervall (dager)") }
        )
        Spacer(Modifier.height(8.dp))
        Text("Innsats")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            (1..3).forEach { v -> OutlinedButton(onClick = { if (v != o.innsats) onEndre(mapOf("innsats" to v)) }) { Text("$v") } }
        }
        Spacer(Modifier.height(8.dp))
        Text("Hvem")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = { if (o.hvem != Hvem.BEGGE) onEndre(mapOf("hvem" to Hvem.BEGGE)) }) { Text("Begge") }
            OutlinedButton(onClick = { if (o.hvem != Hvem.ANNENHVER) onEndre(mapOf("hvem" to Hvem.ANNENHVER)) }) { Text("Annen hver") }
            OutlinedButton(onClick = { if (o.hvem != Hvem.ANNA) onEndre(mapOf("hvem" to Hvem.ANNA)) }) { Text("Anna") }
            OutlinedButton(onClick = { if (o.hvem != Hvem.BJORN) onEndre(mapOf("hvem" to Hvem.BJORN)) }) { Text("Bjørn") }
        }
        Spacer(Modifier.height(8.dp))
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Pausert")
            Switch(checked = o.pauset, onCheckedChange = { onEndre(mapOf("pauset" to it)) })
        }
        Spacer(Modifier.height(12.dp))
        if (siste != null) {
            Text("Sist gjort: ${siste.dato.format(datoFormat)} av ${siste.person.navn}")
        } else {
            Text("Aldri gjort")
        }
        Spacer(Modifier.height(12.dp))
        Button(onClick = onGjort, modifier = Modifier.semantics { contentDescription = "Gjort: ${o.navn}" }) { Text("Gjort") }
    }
}
