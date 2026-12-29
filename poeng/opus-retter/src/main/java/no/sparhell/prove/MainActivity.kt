package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth
import java.util.UUID
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent { App(lager, LocalDate.now(), Person.ANNA) }
    }

    private companion object {
        /** Lever så lenge appen lever, så ingenting mistes når skjermen roteres. */
        val lager by lazy { Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))) }
    }
}

private val fargerLyst = androidx.compose.material3.lightColorScheme(
    primary = Color(0xFF00695C),
    onPrimary = Color(0xFFFFFFFF),
    secondary = Color(0xFF5C6BC0),
    onSecondary = Color(0xFFFFFFFF),
    tertiary = Color(0xFF00838F),
    background = Color(0xFFF6FAF8),
    surface = Color(0xFFFFFFFF),
    primaryContainer = Color(0xFFB2DFDB),
    onPrimaryContainer = Color(0xFF00201C),
)

private val fargerMorkt = androidx.compose.material3.darkColorScheme(
    primary = Color(0xFF4DB6AC),
    onPrimary = Color(0xFF00382F),
    secondary = Color(0xFF9FA8DA),
    onSecondary = Color(0xFF1A1C33),
    tertiary = Color(0xFF4DD0E1),
    background = Color(0xFF101514),
    surface = Color(0xFF181E1D),
    primaryContainer = Color(0xFF00514A),
    onPrimaryContainer = Color(0xFFB2DFDB),
)

private val fargeAnna = Color(0xFF26A69A)
private val fargeBjorn = Color(0xFF7E57C2)
private val fargeMaal = Color(0xFF66BB6A)
private val fargeMaalTom = Color(0xFFCFD8DC)

private val maanederNavn = listOf(
    "januar", "februar", "mars", "april", "mai", "juni",
    "juli", "august", "september", "oktober", "november", "desember",
)

/** Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. */
@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) {
    val innhold by lager.innhold.collectAsState()
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    val sider = rememberSaveableStateHolder()
    var fane by rememberSaveable { mutableStateOf(0) }
    var aapentRomId by rememberSaveable { mutableStateOf<String?>(null) }
    var aapenOppgaveId by rememberSaveable { mutableStateOf<String?>(null) }

    // Regel 13: synk naar appen aapnes og etter hver endring, aldri paa hovedtraaden.
    LaunchedEffect(lager) {
        lager.endringer.collectLatest {
            // Er nettet borte, prøves det igjen hvert halve minutt.
            while (!withContext(Dispatchers.IO) { lager.synk() }) delay(30_000)
        }
    }

    val ferier: List<Ferie> = emptyList()
    val aapentRom = innhold.rom.firstOrNull { it.id == aapentRomId }
    val aapenOppgave = innhold.oppgaver.firstOrNull { it.id == aapenOppgaveId }

    val paamyld: (Gjort, String) -> Unit = { g, navn ->
        scope.launch {
            snackbar.currentSnackbarData?.dismiss()
            val svar = snackbar.showSnackbar("$navn er gjort i dag", actionLabel = "Angre", duration = SnackbarDuration.Long)
            if (svar == SnackbarResult.ActionPerformed) lager.angre(g.id)
        }
    }

    MaterialTheme(colorScheme = if (isSystemInDarkTheme()) fargerMorkt else fargerLyst) {
        Surface(modifier = Modifier.fillMaxSize(), color = MaterialTheme.colorScheme.background) {
            Scaffold(
                snackbarHost = { SnackbarHost(snackbar, modifier = Modifier.padding(12.dp)) },
                bottomBar = {
                    NavigationBar {
                        NavigationBarItem(
                            selected = fane == 0,
                            onClick = { fane = 0; aapentRomId = null; aapenOppgaveId = null },
                            icon = { Text("Rom") },
                            label = { Text("Rom") },
                        )
                        NavigationBarItem(
                            selected = fane == 1,
                            onClick = { fane = 1; aapentRomId = null; aapenOppgaveId = null },
                            icon = { Text("AA") },
                            label = { Text("Å gjøre") },
                        )
                        NavigationBarItem(
                            selected = fane == 2,
                            onClick = { fane = 2; aapentRomId = null; aapenOppgaveId = null },
                            icon = { Text("GF") },
                            label = { Text("Grafer") },
                        )
                    }
                },
            ) { padding ->
                Box(modifier = Modifier.fillMaxSize().padding(padding)) {
                    val rom = aapentRom
                    // Bare én side om gangen; sidene husker hvor de var.
                    val side = when {
                        aapenOppgave != null -> "oppgave-" + aapenOppgave.id
                        rom != null -> "rom-" + rom.id
                        else -> "fane-$fane"
                    }
                    sider.SaveableStateProvider(side) {
                        when {
                            aapenOppgave != null -> OppgaveDetaljer(aapenOppgave, innhold, iDag, lager) { aapenOppgaveId = null }

                            rom != null -> RomDetaljer(
                                rom = rom,
                                innhold = innhold,
                                iDag = iDag,
                                meg = meg,
                                lager = lager,
                                ferier = ferier,
                                paamyld = paamyld,
                                lukk = { aapentRomId = null },
                                aapneOppgave = { aapenOppgaveId = it },
                            )

                            fane == 0 -> RomListe(innhold, iDag, ferier) { aapentRomId = it }
                            fane == 1 -> AgjoereSkjerm(innhold, iDag, meg, lager, ferier, paamyld) { aapenOppgaveId = it }
                            else -> GraferSkjerm(innhold, iDag)
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RomListe(innhold: Innhold, iDag: LocalDate, ferier: List<Ferie>, aapne: (String) -> Unit) {
    val aGjore = Regler.aaGjore(innhold.oppgaver, iDag, ferier = ferier)
    Column(modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(8.dp)) {
        Text("Rom", style = MaterialTheme.typography.headlineSmall, modifier = Modifier.padding(12.dp))
        if (innhold.rom.isEmpty()) {
            Text("Ingen rom ennå.", modifier = Modifier.padding(12.dp))
        }
        for (r in innhold.rom) {
            val antall = aGjore.count { it.romId == r.id }
            Card(modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp).clickable { aapne(r.id) }) {
                Row(modifier = Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(r.navn, fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.titleMedium)
                        val tekst = if (antall == 1) "1 oppgave bør gjøres" else "$antall oppgaver bør gjøres"
                        Text(tekst, style = MaterialTheme.typography.bodyMedium)
                    }
                    Surface(
                        shape = CircleShape,
                        color = MaterialTheme.colorScheme.primaryContainer,
                        modifier = Modifier.size(40.dp),
                    ) {
                        Box(contentAlignment = Alignment.Center) { Text("$antall") }
                    }
                }
            }
        }
    }
}

@Composable
private fun RomDetaljer(
    rom: Rom,
    innhold: Innhold,
    iDag: LocalDate,
    meg: Person,
    lager: Lager,
    ferier: List<Ferie>,
    paamyld: (Gjort, String) -> Unit,
    lukk: () -> Unit,
    aapneOppgave: (String) -> Unit,
) {
    BackHandler { lukk() }
    var nyVises by remember(rom.id) { mutableStateOf(false) }
    val oppgaver = innhold.oppgaver.filter { it.romId == rom.id && !it.slettet }
    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier.fillMaxWidth().padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            OutlinedButton(
                onClick = lukk,
                modifier = Modifier.semantics { contentDescription = "Tilbake" },
            ) { Text("Tilbake") }
            Spacer(Modifier.width(12.dp))
            Text(rom.navn, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
            OutlinedButton(
                onClick = { nyVises = true },
                modifier = Modifier.semantics { contentDescription = "Ny oppgave" },
            ) { Text("+") }
        }
        LazyColumn(modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp)) {
            items(oppgaver) { o ->
                OppgaveRad(o, iDag, ferier, meg, lager, paamyld) { aapneOppgave(o.id) }
            }
            item { Spacer(Modifier.height(12.dp)) }
        }
    }
    if (nyVises) {
        NyOppgaveDialog(
            rom = rom,
            lukk = { nyVises = false },
            lagre = { navn ->
                val ny = Oppgave(
                    id = UUID.randomUUID().toString(),
                    romId = rom.id,
                    navn = navn,
                    intervallDager = 7,
                    innsats = 1,
                    hvem = Hvem.BEGGE,
                )
                lager.nyOppgave(ny)
                nyVises = false
            },
        )
    }
}

@Composable
private fun NyOppgaveDialog(rom: Rom, lukk: () -> Unit, lagre: (String) -> Unit) {
    var navn by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = lukk,
        title = { Text("Ny oppgave i " + rom.navn) },
        text = {
            OutlinedTextField(
                value = navn,
                onValueChange = { navn = it },
                label = { Text("Navn") },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        },
        confirmButton = {
            TextButton(onClick = { if (navn.isNotBlank()) lagre(navn.trim()) }) { Text("Lagre") }
        },
        dismissButton = { TextButton(onClick = lukk) { Text("Avbryt") } },
    )
}

@Composable
private fun OppgaveRad(
    o: Oppgave,
    iDag: LocalDate,
    ferier: List<Ferie>,
    meg: Person,
    lager: Lager,
    paamyld: (Gjort, String) -> Unit,
    aapne: () -> Unit,
) {
    val status = Regler.statusTekst(o, iDag, ferier)
    Card(modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        Column(modifier = Modifier.padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    o.navn,
                    style = MaterialTheme.typography.titleMedium,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f).clickable { aapne() },
                )
                Button(
                    onClick = {
                        val g = lager.gjort(o.id, meg, iDag)
                        paamyld(g, o.navn)
                    },
                    modifier = Modifier.semantics { contentDescription = "Gjort: ${o.navn}" },
                ) { Text("✓") }
            }
            Text(status, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.secondary)
            Spacer(Modifier.height(8.dp))
            Malar(o, iDag, ferier)
        }
    }
}

/** Tegnet maal som krymper mot forfall. */
@Composable
private fun Malar(o: Oppgave, iDag: LocalDate, ferier: List<Ferie>) {
    val f = Regler.forfall(o, iDag, ferier)
    val fraksjon: Float = if (f == null) {
        0f
    } else if (o.sistGjort == null) {
        if (f.isAfter(iDag)) 0f else 1f
    } else {
        val total = java.time.temporal.ChronoUnit.DAYS.between(o.sistGjort, f).toInt().coerceAtLeast(1)
        val gjaaar = java.time.temporal.ChronoUnit.DAYS.between(o.sistGjort, iDag).toInt()
        (gjaaar.toFloat() / total).coerceIn(0f, 1f)
    }
    Canvas(modifier = Modifier.fillMaxWidth().height(10.dp)) {
        val h = size.height
        drawRoundRect(color = fargeMaalTom, size = Size(size.width, h))
        val fyll = (size.width * (1f - fraksjon)).coerceAtLeast(0f)
        if (fyll > 0f) {
            drawRoundRect(color = fargeMaal, size = Size(fyll, h), cornerRadius = CornerRadius(h / 2, h / 2))
        }
    }
}

@Composable
private fun OppgaveDetaljer(o: Oppgave, innhold: Innhold, iDag: LocalDate, lager: Lager, lukk: () -> Unit) {
    BackHandler { lukk() }
    var navn by remember(o.id) { mutableStateOf(o.navn) }
    val sist = innhold.gjort.filter { it.oppgaveId == o.id }.sortedBy { it.dato }.lastOrNull()
    val sistTekst = when {
        sist != null && (o.sistGjort == null || !o.sistGjort.isAfter(sist.dato)) -> "Sist gjort " + sist.dato + " av " + sist.person.navn
        o.sistGjort != null -> "Sist gjort " + o.sistGjort
        else -> "Aldri gjort"
    }
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(
                onClick = lukk,
                modifier = Modifier.semantics { contentDescription = "Tilbake" },
            ) { Text("Tilbake") }
            Spacer(Modifier.width(12.dp))
            Text(o.navn, style = MaterialTheme.typography.titleLarge)
        }
        OutlinedTextField(
            value = navn,
            onValueChange = {
                navn = it
                if (it.isNotBlank()) {
                    lager.endreOppgave(o.id, mapOf<String, Any?>("navn" to it))
                }
            },
            label = { Text("Navn") },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
        )
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Intervall", modifier = Modifier.weight(1f))
            OutlinedButton(onClick = {
                lager.endreOppgave(o.id, mapOf<String, Any?>("intervallDager" to (o.intervallDager - 1).coerceAtLeast(1)))
            }) { Text("−") }
            Text(" ${o.intervallDager} dager ", modifier = Modifier.padding(horizontal = 8.dp))
            OutlinedButton(onClick = {
                lager.endreOppgave(o.id, mapOf<String, Any?>("intervallDager" to (o.intervallDager + 1)))
            }) { Text("+") }
        }
        Text("Innsats")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            val innslag = listOf(Pair(1, "Lett"), Pair(2, "Middels"), Pair(3, "Tung"))
            for ((n, t) in innslag) {
                if (o.innsats == n) {
                    Button(onClick = { lager.endreOppgave(o.id, mapOf<String, Any?>("innsats" to n)) }) { Text(t) }
                } else {
                    OutlinedButton(onClick = { lager.endreOppgave(o.id, mapOf<String, Any?>("innsats" to n)) }) { Text(t) }
                }
            }
        }
        Text("Hvem")
        val alternativer = listOf(
            Pair(Hvem.BEGGE, "Begge"),
            Pair(Hvem.ANNENHVER, "Omgang"),
            Pair(Hvem.ANNA, "Anna"),
            Pair(Hvem.BJORN, "Bjørn"),
        )
        // To og to, så alle får plass på en smal skjerm.
        for (rad in alternativer.chunked(2)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                for ((h, t) in rad) {
                    if (o.hvem == h) {
                        Button(onClick = { lager.endreOppgave(o.id, mapOf<String, Any?>("hvem" to h)) }) { Text(t) }
                    } else {
                        OutlinedButton(onClick = { lager.endreOppgave(o.id, mapOf<String, Any?>("hvem" to h)) }) { Text(t) }
                    }
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Pause", modifier = Modifier.weight(1f))
            Switch(checked = o.pauset, onCheckedChange = { lager.endreOppgave(o.id, mapOf<String, Any?>("pauset" to it)) })
        }
        Text(sistTekst, style = MaterialTheme.typography.bodyMedium)
        Text(Regler.statusTekst(o, iDag), style = MaterialTheme.typography.bodyMedium)
    }
}

@Composable
private fun AgjoereSkjerm(
    innhold: Innhold,
    iDag: LocalDate,
    meg: Person,
    lager: Lager,
    ferier: List<Ferie>,
    paamyld: (Gjort, String) -> Unit,
    aapne: (String) -> Unit,
) {
    var filterPerson by rememberSaveable { mutableStateOf<Person?>(null) }
    val list = Regler.aaGjore(innhold.oppgaver, iDag, filterPerson, ferier)
    Column(modifier = Modifier.fillMaxSize().padding(horizontal = 8.dp)) {
        Text("Å gjøre", style = MaterialTheme.typography.headlineSmall, modifier = Modifier.padding(12.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 8.dp)) {
            val alternativer: List<Pair<Person?, String>> = listOf(
                Pair<Person?, String>(null, "Alle"),
                Pair<Person?, String>(Person.ANNA, "Anna"),
                Pair<Person?, String>(Person.BJORN, "Bjørn"),
            )
            for ((p, t) in alternativer) {
                if (filterPerson == p) {
                    Button(onClick = { filterPerson = p }) { Text(t) }
                } else {
                    OutlinedButton(onClick = { filterPerson = p }) { Text(t) }
                }
            }
        }
        if (list.isEmpty()) {
            Text("Ingenting å gjøre. Nyt dagen!", modifier = Modifier.padding(12.dp))
        }
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            items(list) { o ->
                OppgaveRad(o, iDag, ferier, meg, lager, paamyld) { aapne(o.id) }
            }
        }
    }
}

@Composable
private fun GraferSkjerm(innhold: Innhold, iDag: LocalDate) {
    var maaned by rememberSaveable { mutableStateOf(YearMonth.from(iDag)) }
    val per = Regler.perDag(innhold.gjort, maaned)
    val samlet = Regler.samlet(innhold.gjort, maaned)
    val aTotal = per.sumOf { it.anna }
    val bTotal = per.sumOf { it.bjorn }
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedButton(
                onClick = { maaned = maaned.minusMonths(1) },
                modifier = Modifier.semantics { contentDescription = "Forrige måned" },
            ) { Text("‹") }
            Text(
                maanederNavn[maaned.monthValue - 1] + " " + maaned.year,
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.weight(1f),
                fontWeight = FontWeight.SemiBold,
            )
            OutlinedButton(
                onClick = { maaned = maaned.plusMonths(1) },
                modifier = Modifier.semantics { contentDescription = "Neste måned" },
            ) { Text("›") }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Text("Anna $aTotal", color = fargeAnna, fontWeight = FontWeight.SemiBold)
            Text("Bjørn $bTotal", color = fargeBjorn, fontWeight = FontWeight.SemiBold)
        }
        Text("Per dag", style = MaterialTheme.typography.titleSmall)
        StapletGraf(per)
        Text("Samlet i måneden", style = MaterialTheme.typography.titleSmall)
        StapletGraf(samlet)
    }
}

/** Anna nederst, Bjorn stablet oppaa, sa toppen viser summen. */
@Composable
private fun StapletGraf(dager: List<Dag>) {
    val maks = maxOf(1, dager.maxOfOrNull { it.anna + it.bjorn } ?: 1)
    Canvas(modifier = Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(8.dp))) {
        val antall = maxOf(1, dager.size)
        val bredde = size.width / antall
        for ((i, d) in dager.withIndex()) {
            val x = i * bredde
            val vb = (bredde * 0.7f).coerceAtLeast(1f)
            val ha = d.anna.toFloat() / maks * size.height
            val hb = d.bjorn.toFloat() / maks * size.height
            if (ha > 0f) {
                drawRect(color = fargeAnna, topLeft = Offset(x, size.height - ha), size = Size(vb, ha))
            }
            if (hb > 0f) {
                drawRect(color = fargeBjorn, topLeft = Offset(x, size.height - ha - hb), size = Size(vb, hb))
            }
        }
    }
}
