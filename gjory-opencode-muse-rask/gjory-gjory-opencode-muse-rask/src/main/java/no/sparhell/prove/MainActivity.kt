package no.sparhell.prove

import android.content.res.Configuration
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.RadioButton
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
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { App(Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))), LocalDate.now(), Person.ANNA) }
    }
}

private val maanederNavn = listOf("januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember")

private fun datoTekst(d: LocalDate): String = "${d.dayOfMonth}. ${maanederNavn[d.monthValue - 1]} ${d.year}"

private fun hvemTekst(h: Hvem): String = when (h) {
    Hvem.BEGGE -> "Begge"
    Hvem.ANNENHVER -> "Annenhver"
    Hvem.ANNA -> "Anna"
    Hvem.BJORN -> "Bjørn"
}

@Composable
private fun Maaler(dager: Int?, intervall: Int) {
    val farge = MaterialTheme.colorScheme.primary
    Canvas(modifier = Modifier.fillMaxWidth().height(10.dp)) {
        drawRect(Color(0xFFBDBDBD), size = size)
        val brøk = if (intervall > 0 && dager != null) (dager.toFloat() / intervall).coerceIn(0f, 1f) else 0f
        if (brøk > 0f) drawRect(farge, size = Size(size.width * brøk, size.height))
    }
}

@Composable
private fun BarGraf(data: List<Dag>) {
    val annaFarge = MaterialTheme.colorScheme.primary
    val bjornFarge = MaterialTheme.colorScheme.secondary
    Canvas(modifier = Modifier.fillMaxWidth().height(220.dp)) {
        val max = data.maxOfOrNull { it.anna + it.bjorn } ?: 1
        val maxV = if (max <= 0) 1 else max
        if (data.isNotEmpty()) {
            val slot = size.width / data.size
            val bredde = slot * 0.65f
            for (d in data) {
                val x = slot * (d.dag - 1) + (slot - bredde) / 2
                val annaH = size.height * (d.anna.toFloat() / maxV)
                val bjornH = size.height * (d.bjorn.toFloat() / maxV)
                drawRect(annaFarge, topLeft = Offset(x, size.height - annaH), size = Size(bredde, annaH))
                drawRect(bjornFarge, topLeft = Offset(x, size.height - annaH - bjornH), size = Size(bredde, bjornH))
            }
        }
    }
    Row(modifier = Modifier.fillMaxWidth()) {
        data.forEach { d -> Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.TopCenter) { Text(d.dag.toString()) } }
    }
}

@Composable
private fun OppgaveRad(o: Oppgave, iDag: LocalDate, onOpen: () -> Unit, onGjort: () -> Unit) {
    Card(modifier = Modifier.fillMaxWidth().padding(4.dp)) {
        Row(modifier = Modifier.padding(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(o.navn, modifier = Modifier.clickable { onOpen() })
                Text(Regler.statusTekst(o, iDag))
                Maaler(Regler.dagerIgjen(o, iDag), o.intervallDager)
            }
            Button(onClick = onGjort, modifier = Modifier.semantics { contentDescription = "Gjort: ${o.navn}" }) { Text("Gjort") }
        }
    }
}

@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) {
    val scope = rememberCoroutineScope()
    val snackbarHostState = remember { SnackbarHostState() }
    val innhold by lager.innhold.collectAsState()
    var tab by remember { mutableStateOf(0) }
    var romId by remember { mutableStateOf<String?>(null) }
    var oppgaveId by remember { mutableStateOf<String?>(null) }
    var nyOppgaveRom by remember { mutableStateOf<String?>(null) }
    var maaned by remember { mutableStateOf(YearMonth.of(iDag.year, iDag.monthValue)) }
    var bare by remember { mutableStateOf<Person?>(null) }

    fun synkBakgrunn() {
        scope.launch { withContext(Dispatchers.IO) { lager.synk() } }
    }
    LaunchedEffect(lager) { withContext(Dispatchers.IO) { lager.synk() } }

    fun gjortMedAngre(o: Oppgave) {
        val g = lager.gjort(o.id, meg, iDag)
        synkBakgrunn()
        scope.launch {
            val resultat = snackbarHostState.showSnackbar("Gjort: ${o.navn}", actionLabel = "Angre")
            if (resultat == SnackbarResult.ActionPerformed) {
                lager.angre(g.id)
                synkBakgrunn()
            }
        }
    }

    BackHandler {
        when {
            nyOppgaveRom != null -> nyOppgaveRom = null
            oppgaveId != null -> oppgaveId = null
            romId != null -> romId = null
        }
    }

    val lys = lightColorScheme(
        primary = Color(0xFF00695C), onPrimary = Color(0xFFFFFFFF), secondary = Color(0xFF6D4C9E),
        onSecondary = Color(0xFFFFFFFF), tertiary = Color(0xFF8D6E63), background = Color(0xFFFBF7F2),
        surface = Color(0xFFFBF7F2), onSurface = Color(0xFF212121)
    )
    val mork = darkColorScheme(
        primary = Color(0xFF80CBC4), onPrimary = Color(0xFF00332E), secondary = Color(0xFFB39DDB),
        onSecondary = Color(0xFF38186B), tertiary = Color(0xFFD7CCC8), background = Color(0xFF1E1E1E),
        surface = Color(0xFF1E1E1E), onSurface = Color(0xFFEDEDED)
    )

    val morkTema = (LocalConfiguration.current.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
    MaterialTheme(colorScheme = if (morkTema) mork else lys) {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbarHostState) },
            bottomBar = {
                NavigationBar {
                    NavigationBarItem(selected = tab == 0, onClick = { tab = 0; romId = null; oppgaveId = null }, icon = { Text("Rom") }, label = { Text("Rom") })
                    NavigationBarItem(selected = tab == 1, onClick = { tab = 1; romId = null; oppgaveId = null }, icon = { Text("Å gjøre") }, label = { Text("Å gjøre") })
                    NavigationBarItem(selected = tab == 2, onClick = { tab = 2; romId = null; oppgaveId = null }, icon = { Text("Grafer") }, label = { Text("Grafer") })
                }
            }
        ) { padding ->
            Column(modifier = Modifier.padding(padding).verticalScroll(rememberScrollState())) {
                when {
                    nyOppgaveRom != null -> {
                        val rom = innhold.rom.firstOrNull { it.id == nyOppgaveRom }
                        var nyNavn by remember(nyOppgaveRom) { mutableStateOf("") }
                        Button(onClick = { nyOppgaveRom = null }, modifier = Modifier.semantics { contentDescription = "Tilbake" }) { Text("Tilbake") }
                        Text(if (rom != null) rom.navn else "Ny oppgave")
                        TextField(value = nyNavn, onValueChange = { nyNavn = it }, label = { Text("Navn") })
                        Button(onClick = {
                            if (nyNavn.isNotBlank()) {
                                lager.nyOppgave(Oppgave(UUID.randomUUID().toString(), nyOppgaveRom!!, nyNavn, 7, 1, Hvem.BEGGE))
                                synkBakgrunn()
                                nyOppgaveRom = null
                            }
                        }) { Text("Lagre") }
                    }
                    oppgaveId != null -> {
                        val o = innhold.oppgaver.firstOrNull { it.id == oppgaveId }
                        if (o == null) {
                            Button(onClick = { oppgaveId = null }, modifier = Modifier.semantics { contentDescription = "Tilbake" }) { Text("Tilbake") }
                        } else {
                            var navn by remember(oppgaveId) { mutableStateOf(o.navn) }
                            var intervallTekst by remember(oppgaveId) { mutableStateOf(o.intervallDager.toString()) }
                            var innsats by remember(oppgaveId) { mutableStateOf(o.innsats) }
                            var hvem by remember(oppgaveId) { mutableStateOf(o.hvem) }
                            var pauset by remember(oppgaveId) { mutableStateOf(o.pauset) }
                            Button(onClick = { oppgaveId = null }, modifier = Modifier.semantics { contentDescription = "Tilbake" }) { Text("Tilbake") }
                            Text(o.navn)
                            TextField(value = navn, onValueChange = { navn = it; if (it != o.navn) { lager.endreOppgave(o.id, mapOf("navn" to it)); synkBakgrunn() } }, label = { Text("Navn") })
                            TextField(value = intervallTekst, onValueChange = {
                                intervallTekst = it
                                val v = it.toIntOrNull()
                                if (v != null && v != o.intervallDager) { lager.endreOppgave(o.id, mapOf("intervallDager" to v)); synkBakgrunn() }
                            }, label = { Text("Intervall") }, keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = KeyboardType.Number))
                            Text("Innsats")
                            listOf(1 to "Lett", 2 to "Middels", 3 to "Tung").forEach { (v, tekst) ->
                                Row(modifier = Modifier.clickable {
                                    innsats = v; if (v != o.innsats) { lager.endreOppgave(o.id, mapOf("innsats" to v)); synkBakgrunn() }
                                }, verticalAlignment = Alignment.CenterVertically) {
                                    RadioButton(selected = innsats == v, onClick = {
                                        innsats = v; if (v != o.innsats) { lager.endreOppgave(o.id, mapOf("innsats" to v)); synkBakgrunn() }
                                    })
                                    Text(tekst)
                                }
                            }
                            Text("Hvem")
                            listOf(Hvem.BEGGE, Hvem.ANNENHVER, Hvem.ANNA, Hvem.BJORN).forEach { h ->
                                Row(modifier = Modifier.clickable {
                                    hvem = h; if (h != o.hvem) { lager.endreOppgave(o.id, mapOf("hvem" to h)); synkBakgrunn() }
                                }, verticalAlignment = Alignment.CenterVertically) {
                                    RadioButton(selected = hvem == h, onClick = {
                                        hvem = h; if (h != o.hvem) { lager.endreOppgave(o.id, mapOf("hvem" to h)); synkBakgrunn() }
                                    })
                                    Text(hvemTekst(h))
                                }
                            }
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("Pause")
                                Switch(checked = pauset, onCheckedChange = { pauset = it; if (it != o.pauset) { lager.endreOppgave(o.id, mapOf("pauset" to it)); synkBakgrunn() } })
                            }
                            val siste = innhold.gjort.filter { it.oppgaveId == o.id }.maxByOrNull { it.dato }
                            if (siste != null) Text("Sist gjort: ${datoTekst(siste.dato)} av ${siste.person.navn}")
                            else if (o.sistGjort != null) Text("Sist gjort: ${datoTekst(o.sistGjort!!)}")
                            else Text("Aldri gjort")
                        }
                    }
                    romId != null -> {
                        val rom = innhold.rom.firstOrNull { it.id == romId }
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Button(onClick = { romId = null }, modifier = Modifier.semantics { contentDescription = "Tilbake" }) { Text("Tilbake") }
                            Text(if (rom != null) rom.navn else "")
                        }
                        Button(onClick = { nyOppgaveRom = romId }, modifier = Modifier.semantics { contentDescription = "Ny oppgave" }) { Text("Ny oppgave") }
                        val oppgaver = innhold.oppgaver.filter { it.romId == romId && !it.slettet }
                        oppgaver.forEach { o -> OppgaveRad(o, iDag, onOpen = { oppgaveId = o.id }, onGjort = { gjortMedAngre(o) }) }
                    }
                    tab == 0 -> {
                        val aa = Regler.aaGjore(innhold.oppgaver, iDag)
                        innhold.rom.forEach { rom ->
                            val antall = aa.count { it.romId == rom.id }
                            Card(modifier = Modifier.fillMaxWidth().padding(4.dp).clickable { romId = rom.id }) {
                                Row(modifier = Modifier.padding(12.dp)) {
                                    Text(rom.navn)
                                    Spacer(modifier = Modifier.width(16.dp))
                                    Text("$antall å gjøre")
                                }
                            }
                        }
                    }
                    tab == 1 -> {
                        Row {
                            Button(onClick = { bare = null }) { Text("Alle") }
                            Button(onClick = { bare = Person.ANNA }) { Text("Anna") }
                            Button(onClick = { bare = Person.BJORN }) { Text("Bjørn") }
                        }
                        val liste = Regler.aaGjore(innhold.oppgaver, iDag, bare)
                        if (liste.isEmpty()) Text("Ingen oppgaver å gjøre")
                        liste.forEach { o -> OppgaveRad(o, iDag, onOpen = { oppgaveId = o.id }, onGjort = { gjortMedAngre(o) }) }
                    }
                    else -> {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Button(onClick = { maaned = maaned.minusMonths(1) }, modifier = Modifier.semantics { contentDescription = "Forrige måned" }) { Text("Forrige måned") }
                            Text("${maanederNavn[maaned.monthValue - 1]} ${maaned.year}")
                            Button(onClick = { maaned = maaned.plusMonths(1) }, modifier = Modifier.semantics { contentDescription = "Neste måned" }) { Text("Neste måned") }
                        }
                        val per = Regler.perDag(innhold.gjort, maaned)
                        Text("Anna ${per.sumOf { it.anna }}")
                        Text("Bjørn ${per.sumOf { it.bjorn }}")
                        Text("Per dag")
                        BarGraf(per)
                        Text("Samlet i måneden")
                        BarGraf(Regler.samlet(innhold.gjort, maaned))
                    }
                }
            }
        }
    }
}
