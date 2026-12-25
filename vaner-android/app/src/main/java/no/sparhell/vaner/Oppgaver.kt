@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Shuffle
import androidx.compose.material3.*
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.ZoneOffset

val ViktighetTekst = listOf("Lav", "Vanlig", "Høy")

fun datoTekst(dato: LocalDate, idag: LocalDate = LocalDate.now()): String = when (dato) {
    idag -> "i dag"
    idag.plusDays(1) -> "i morgen"
    idag.minusDays(1) -> "i går"
    else -> dato.format(java.time.format.DateTimeFormatter.ofPattern("d. MMM", Norsk))
}

/** Linjen under oppgavetittelen: «30 min · høy · frist i morgen · planlagt i dag». */
fun oppgaveMeta(o: Oppgave, idag: LocalDate = LocalDate.now()): String = buildList {
    if (o.gjort && o.faktisk != null) add("tok ${varighetTekst(o.faktisk)}" + if (o.estimat > 0) " (estimert ${varighetTekst(o.estimat)})" else "")
    else if (o.estimat > 0) add(varighetTekst(o.estimat))
    if (o.viktighet == 2) add("høy viktighet") else if (o.viktighet == 0) add("lav viktighet")
    o.frist?.let { add("frist ${datoTekst(it, idag)}") }
    o.planlagt?.let { add("planlagt ${datoTekst(it, idag)}") }
}.joinToString(" · ")

/** «2 av 5 underoppgaver» og hvor mange som skal til for neste poeng. */
fun delstegTekst(o: Oppgave): String {
    val t = "${o.delGjort} av ${o.delsteg.size} underoppgaver"
    if (o.delPoeng <= 0) return t
    val tilNeste = o.delPoeng - o.delGjort % o.delPoeng
    val igjen = o.delsteg.size - o.delGjort
    return "$t · ${o.delPoeng} poeng for hver ${o.delPoeng}." + when {
        o.gjort -> ""
        igjen >= tilNeste -> " ($tilNeste til neste)"
        o.delsteg.size % o.delPoeng > 0 -> " (resten når oppgaven er ferdig)"
        else -> ""
    }
}

/** Haken på en oppgave. Krysser hun av, spør vi hvor lang tid den tok (hun kan hoppe over). Brukes både i Oppgaver og Min dag. */
@Composable
fun OppgaveHake(o: Oppgave) {
    val ctx = LocalContext.current.applicationContext
    val view = LocalView.current
    var sporsmal by remember { mutableStateOf(false) }
    Box(
        Modifier.size(48.dp).clip(CircleShape)
            .clickable(onClickLabel = if (o.gjort) "Fjern avkryssing" else "Kryss av") {
                if (o.gjort) Lager.avkryssOppgave(ctx, o.id, false, null) else { bekreftHaptikk(view); sporsmal = true }
            }
            .semantics { contentDescription = if (o.gjort) "${o.tittel}, gjort" else "Kryss av ${o.tittel}" },
        contentAlignment = Alignment.Center,
    ) {
        val m = Modifier.size(32.dp).clip(CircleShape)
        if (o.gjort) Box(m.background(MaterialTheme.colorScheme.primary), contentAlignment = Alignment.Center) { Icon(Icons.Filled.Check, null, tint = MaterialTheme.colorScheme.onPrimary) }
        else Box(m.background(MaterialTheme.colorScheme.outlineVariant).padding(2.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceContainerLowest))
    }
    if (sporsmal) {
        var min by remember { mutableStateOf(if (o.estimat > 0) o.estimat else 15) }
        AlertDialog(
            onDismissRequest = { Lager.avkryssOppgave(ctx, o.id, true, null); sporsmal = false },
            title = { Text("Hvor lang tid tok den?") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(o.tittel, style = MaterialTheme.typography.bodyMedium)
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedIconButton(onClick = { min = (min - 5).coerceAtLeast(0) }, enabled = min > 0) { Icon(Icons.Filled.Remove, "Mindre tid") }
                        Text(varighetTekst(min), style = MaterialTheme.typography.titleLarge)
                        OutlinedIconButton(onClick = { min = (min + 5).coerceAtMost(1440) }) { Icon(Icons.Filled.Add, "Mer tid") }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { Lager.avkryssOppgave(ctx, o.id, true, min); sporsmal = false }) { Text("Lagre tiden") } },
            dismissButton = { TextButton(onClick = { Lager.avkryssOppgave(ctx, o.id, true, null); sporsmal = false }) { Text("Hopp over") } },
        )
    }
}

/** Raden for én oppgave. Samme rad i Oppgaver og i Min dag; «ekstra» er plass til en knapp til høyre (flytt i Min dag). */
@Composable
fun OppgaveRad(o: Oppgave, onRediger: () -> Unit, minDag: Boolean = false, ekstra: @Composable () -> Unit = {}) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
        Row(
            Modifier.fillMaxWidth().clickable(onClickLabel = "Rediger oppgaven", onClick = onRediger)
                .padding(start = 8.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            OppgaveHake(o)
            Spacer(Modifier.width(8.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    o.tittel, style = MaterialTheme.typography.bodyLarge, maxLines = 2, overflow = TextOverflow.Ellipsis,
                    textDecoration = if (o.gjort) TextDecoration.LineThrough else null,
                    color = if (o.gjort) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
                )
                val meta = oppgaveMeta(o)
                if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (o.delsteg.isNotEmpty()) {
                    val ctx = LocalContext.current.applicationContext
                    var foldet by remember(o.id) { mutableStateOf(o.id in Innstillinger.foldedeDelsteg(ctx, minDag)) }
                    // I Min dag vises bare det som gjenstår (Elisabeth 19.12.2026).
                    val synlige = if (minDag) o.delsteg.filterNot { it.gjort } else o.delsteg
                    Row(
                        Modifier.fillMaxWidth().clickable(onClickLabel = if (foldet) "Vis underoppgaver" else "Skjul underoppgaver") {
                            foldet = !foldet; Innstillinger.settFoldetDelsteg(ctx, minDag, o.id, foldet)
                        },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(delstegTekst(o), Modifier.weight(1f), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.primary)
                        Icon(
                            if (foldet) Icons.Filled.KeyboardArrowDown else Icons.Filled.KeyboardArrowUp,
                            if (foldet) "Underoppgaver foldet sammen, ${o.tittel}" else "Underoppgaver åpne, ${o.tittel}",
                            Modifier.size(32.dp).padding(4.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    if (!foldet) synlige.forEach { ds ->
                        Row(
                            Modifier.fillMaxWidth().clickable(onClickLabel = if (ds.gjort) "Fjern avkryssing på underoppgave" else "Kryss av underoppgave") { Lager.krysDelsteg(ctx, o.id, ds.id, !ds.gjort) },
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Checkbox(ds.gjort, { Lager.krysDelsteg(ctx, o.id, ds.id, it) }, Modifier.semantics { contentDescription = "Underoppgave ${ds.tittel}" + if (ds.gjort) ", gjort" else "" })
                            Text(ds.tittel, style = MaterialTheme.typography.bodyMedium, textDecoration = if (ds.gjort) TextDecoration.LineThrough else null,
                                color = if (ds.gjort) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface)
                        }
                    }
                }
            }
            ekstra()
        }
    }
}

/** Velger en dag eller ingen: «Ingen», «I dag», «I morgen» og «Velg dato …». */
@Composable
fun DatoValg(tittel: String, verdi: LocalDate?, onVelg: (LocalDate?) -> Unit) {
    val idag = LocalDate.now()
    var kalender by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(tittel + (verdi?.let { ": ${datoTekst(it, idag)}" } ?: ""), style = MaterialTheme.typography.labelLarge)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            FilterChip(verdi == null, { onVelg(null) }, label = { Text("Ingen") })
            FilterChip(verdi == idag, { onVelg(idag) }, label = { Text("I dag") })
            FilterChip(verdi == idag.plusDays(1), { onVelg(idag.plusDays(1)) }, label = { Text("I morgen") })
            AssistChip({ kalender = true }, label = { Text("Velg dato …") })
        }
    }
    if (kalender) {
        val st = rememberDatePickerState(initialSelectedDateMillis = (verdi ?: idag).atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
        DatePickerDialog(
            onDismissRequest = { kalender = false },
            confirmButton = {
                TextButton(onClick = {
                    st.selectedDateMillis?.let { onVelg(java.time.Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                    kalender = false
                }) { Text("Velg") }
            },
            dismissButton = { TextButton(onClick = { kalender = false }) { Text("Avbryt") } },
        ) { DatePicker(st) }
    }
}

/** Siden for ny eller redigert oppgave. Foreslår estimat ut fra lignende avkryssede oppgaver. */
/** Underoppgavene som tekst, så hele skjemaet tåler rotering og bytte av lyst/mørkt – ikke bare tittelen (22.12.2026). */
private val DelstegLagring = androidx.compose.runtime.saveable.listSaver<List<Delsteg>, String>(
    save = { l -> l.flatMap { listOf(it.id, it.tittel, it.gjort.toString()) } },
    restore = { l -> l.chunked(3).map { Delsteg(it[0], it[1], it[2].toBoolean()) } },
)

@Composable
fun OppgaveSide(d: Data, eksisterende: Oppgave?, onFerdig: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val nyId = rememberSaveable { java.util.UUID.randomUUID().toString() } // samme id ved dobbelttrykk på Lagre, ellers ble det to oppgaver
    // Halvferdig fra sist (Kladd.kt). Feltene starter der hun slapp.
    val kladdNokkel = "oppgave:${eksisterende?.id ?: ""}"
    val grunn = remember(eksisterende) { eksisterende?.let { Lager.tilJson(Data(oppgaver = listOf(it))).toString() } ?: "" }
    val les = remember { Kladd.les(ctx, kladdNokkel, grunn) }
    val fra = remember { Kladd.data(les)?.oppgaver?.firstOrNull() } ?: eksisterende
    var tittel by rememberSaveable { mutableStateOf(fra?.tittel ?: "") }
    var min by rememberSaveable { mutableStateOf(fra?.estimat?.takeIf { it > 0 }?.toString() ?: "") }
    var viktighet by rememberSaveable { mutableStateOf(fra?.viktighet ?: 1) }
    var frist by rememberSaveable { mutableStateOf(fra?.frist) }
    var planlagt by rememberSaveable { mutableStateOf(fra?.planlagt) }
    var delsteg by rememberSaveable(stateSaver = DelstegLagring) { mutableStateOf(fra?.delsteg ?: emptyList()) }
    var nyttSteg by rememberSaveable { mutableStateOf(les?.optString("ekstra") ?: "") }
    var delPoeng by rememberSaveable { mutableStateOf(fra?.takeIf { it.delsteg.isNotEmpty() }?.delPoeng ?: 3) } // nye oppgaver: hver 3. (hun kan velge «Ingen poeng»)
    fun skjema(steg: List<Delsteg>) = (eksisterende ?: Oppgave(id = nyId, tittel = "")).copy(
        delsteg = steg, delPoeng = if (steg.isEmpty()) 0 else delPoeng,
        tittel = tittel.trim(), estimat = min.toIntOrNull()?.coerceIn(0, 1440) ?: 0,
        viktighet = viktighet, frist = frist, planlagt = planlagt,
    )
    val naa = skjema(delsteg)
    var forkastet by remember { mutableStateOf(false) }
    val foerst = remember { naa to nyttSteg }
    LaunchedEffect(naa, nyttSteg) { if (!forkastet && (les != null || naa to nyttSteg != foerst)) Kladd.lagre(ctx, kladdNokkel, grunn, Data(oppgaver = listOf(naa)), nyttSteg) }
    val lukk = { forkastet = true; Kladd.kast(ctx, kladdNokkel); onFerdig() }
    val forslag = remember(tittel, d.oppgaver) { foreslaaEstimat(d.oppgaver, tittel, eksisterende?.id) }
    val navn = if (eksisterende == null) "Ny oppgave" else "Rediger oppgave"
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(navn) },
                navigationIcon = { IconButton(onClick = lukk) { Icon(Icons.Filled.Close, "Avbryt") } },
                actions = {
                    Button(
                        enabled = tittel.isNotBlank(),
                        onClick = {
                            val steg = if (nyttSteg.isNotBlank()) delsteg + Delsteg(tittel = nyttSteg.trim()) else delsteg
                            Lager.lagreOppgave(ctx, skjema(steg))
                            lukk()
                        },
                        modifier = Modifier.padding(end = 8.dp),
                    ) { Text("Lagre") }
                },
            )
        },
    ) { innrykk ->
        Column(
            Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            OutlinedTextField(
                tittel, { tittel = it }, label = { Text("Hva skal gjøres?") }, singleLine = true, modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
            OutlinedTextField(
                min, { min = it.filter(Char::isDigit).take(4) }, label = { Text("Estimert tid (minutter)") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth(),
            )
            if (forslag != null && min != forslag.first.toString()) {
                AssistChip(
                    { min = forslag.first.toString() },
                    label = { Text("Forslag: ${varighetTekst(forslag.first)} (${forslag.second} lignende)") },
                )
            }
            Text("Viktighet", style = MaterialTheme.typography.labelLarge)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ViktighetTekst.forEachIndexed { i, t -> FilterChip(viktighet == i, { viktighet = i }, label = { Text(t) }) }
            }
            Text("Underoppgaver", style = MaterialTheme.typography.labelLarge)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                delsteg.forEach { ds ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(ds.gjort, { v -> delsteg = delsteg.map { if (it.id == ds.id) it.copy(gjort = v) else it } }, Modifier.semantics { contentDescription = "Underoppgave ${ds.tittel}" + if (ds.gjort) ", gjort" else "" })
                        Text(ds.tittel, Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, textDecoration = if (ds.gjort) TextDecoration.LineThrough else null)
                        IconButton(onClick = { delsteg = delsteg.filterNot { it.id == ds.id } }) { Icon(Icons.Filled.Close, "Fjern underoppgave ${ds.tittel}") }
                    }
                }
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        nyttSteg, { nyttSteg = it }, label = { Text("Ny underoppgave") }, singleLine = true, modifier = Modifier.weight(1f),
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    )
                    FilledTonalButton(enabled = nyttSteg.isNotBlank(), onClick = { delsteg = delsteg + Delsteg(tittel = nyttSteg.trim()); nyttSteg = "" }) { Text("Legg til") }
                }
            }
            if (delsteg.isNotEmpty()) {
                Text(if (delPoeng == 0) "Poeng for underoppgaver" else "1 poeng per underoppgave. Du får dem for hver $delPoeng. du gjør, og resten når oppgaven er ferdig.", style = MaterialTheme.typography.labelLarge)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(delPoeng == 0, { delPoeng = 0 }, label = { Text("Ingen poeng") })
                    listOf(2, 3, 5).forEach { n -> FilterChip(delPoeng == n, { delPoeng = n }, label = { Text("Hver $n.") }) }
                }
            }
            DatoValg("Frist", frist) { frist = it }
            DatoValg("Planlagt dag", planlagt) { planlagt = it }
            if (eksisterende != null) TextButton(onClick = { Lager.slettOppgave(ctx, eksisterende.id); lukk() }) {
                Text("Slett oppgaven", color = MaterialTheme.colorScheme.error)
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

/** Trekker en tilfeldig åpen oppgave. Med flere å velge mellom trekkes aldri den som ble vist sist. Null når det ikke finnes åpne oppgaver. */
fun trekkTilfeldigOppgave(apne: List<Oppgave>, forrigeId: String? = null, tilfeldig: java.util.Random = java.util.Random()): Oppgave? {
    val kandidater = if (apne.size > 1) apne.filter { it.id != forrigeId } else apne
    return if (kandidater.isEmpty()) null else kandidater[tilfeldig.nextInt(kandidater.size)]
}

/** Dialogen for «Tilfeldig oppgave»: viser oppgaven som ble trukket, eller en beskjed når det ikke finnes åpne oppgaver. */
@Composable
fun TilfeldigOppgaveDialog(apne: List<Oppgave>, valgtId: String?, onNy: (String?) -> Unit, onApne: (String) -> Unit, onLukk: () -> Unit) {
    val valgt = apne.firstOrNull { it.id == valgtId }
    AlertDialog(
        onDismissRequest = onLukk,
        title = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Tilfeldig oppgave", Modifier.weight(1f))
                IconButton(onClick = onLukk) { Icon(Icons.Filled.Close, "Lukk") }
            }
        },
        text = {
            if (valgt == null) Text("Du har ingen åpne oppgaver å velge mellom.", style = MaterialTheme.typography.bodyMedium)
            else Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(valgt.tittel, style = MaterialTheme.typography.titleLarge)
                Text(
                    if (valgt.estimat > 0) "Estimert tid: ${varighetTekst(valgt.estimat)}" else "Ingen estimert tid",
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        },
        confirmButton = {
            if (valgt != null) TextButton(onClick = { onApne(valgt.id) }) { Text("Åpne") }
            else TextButton(onClick = onLukk) { Text("Greit") }
        },
        dismissButton = {
            if (valgt != null) TextButton(onClick = { onNy(trekkTilfeldigOppgave(apne, valgt.id)?.id) }) { Text("Velg en annen") }
        },
    )
}

@Composable
fun OppgaverSkjerm(d: Data, modifier: Modifier, onOppgave: (String?) -> Unit) {
    val apne = d.oppgaver.filter { !it.gjort }.sortedWith(compareBy<Oppgave> { it.frist ?: LocalDate.MAX }.thenByDescending { it.viktighet }.thenBy { it.opprettet })
    val ferdige = d.oppgaver.filter { it.gjort }.sortedByDescending { it.opprettet }
    val ctx = LocalContext.current.applicationContext
    var ferdigeApne by remember { mutableStateOf(Innstillinger.ferdigeApne(ctx)) }
    var tilfeldigApen by rememberSaveable { mutableStateOf(false) }
    var tilfeldigId by rememberSaveable { mutableStateOf<String?>(null) }
    Box(modifier.fillMaxSize()) {
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            item {
                Column(Modifier.padding(top = 24.dp, start = 4.dp, bottom = 8.dp, end = 104.dp)) {
                    Text("Oppgaver", style = MaterialTheme.typography.headlineMedium)
                    Text(
                        if (d.oppgaver.isEmpty()) "Ingen oppgaver ennå" else "${apne.size} å gjøre",
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            if (d.oppgaver.isEmpty()) item {
                Column(Modifier.fillMaxWidth().padding(top = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("Ingen oppgaver ennå", style = MaterialTheme.typography.titleLarge)
                    Text(
                        "Legg inn ting du skal gjøre, med hvor lang tid du tror det tar, når det må være ferdig og hvilken dag du vil gjøre det. " +
                            "Oppgavene du planlegger dukker opp i Min dag.",
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    OutlinedButton(onClick = { onOppgave(null) }) { Text("Lag din første oppgave") }
                }
            }
            items(apne, key = { "o-${it.id}" }) { o -> Box(Modifier.animateItem()) { OppgaveRad(o, onRediger = { onOppgave(o.id) }) } }
            if (ferdige.isNotEmpty()) {
                item(key = "ferdige") { FerdigeOverskrift(ferdige.size, apne = ferdigeApne) { ferdigeApne = it; Innstillinger.settFerdigeApne(ctx, it) } }
                if (ferdigeApne) items(ferdige, key = { "f-${it.id}" }) { o -> Box(Modifier.animateItem()) { OppgaveRad(o, onRediger = { onOppgave(o.id) }) } }
            }
        }
        Row(Modifier.align(Alignment.BottomEnd).padding(16.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            ExtendedFloatingActionButton(
                onClick = { tilfeldigId = trekkTilfeldigOppgave(apne)?.id; tilfeldigApen = true },
                icon = { Icon(Icons.Filled.Shuffle, null) },
                text = { Text("Tilfeldig") },
                containerColor = MaterialTheme.colorScheme.secondaryContainer,
                contentColor = MaterialTheme.colorScheme.onSecondaryContainer,
            )
            ExtendedFloatingActionButton(
                onClick = { onOppgave(null) },
                icon = { Icon(Icons.Filled.Add, null) },
                text = { Text("Ny oppgave") },
            )
        }
    }
    if (tilfeldigApen) TilfeldigOppgaveDialog(
        apne, tilfeldigId,
        onNy = { tilfeldigId = it },
        onApne = { id -> tilfeldigApen = false; onOppgave(id) },
        onLukk = { tilfeldigApen = false },
    )
}

/** Klikkbar overskrift «Ferdige» med pil. Folder ferdige oppgaver sammen/ut (Oppgaver og Min dag). */
@Composable
fun FerdigeOverskrift(antall: Int, apne: Boolean, onEndre: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(top = 12.dp).clip(RoundedCornerShape(12.dp))
            .clickable(onClickLabel = if (apne) "Skjul ferdige oppgaver" else "Vis ferdige oppgaver") { onEndre(!apne) }
            .heightIn(min = 44.dp).padding(horizontal = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text("Ferdige", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
        Text("$antall  ", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Icon(
            if (apne) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown,
            contentDescription = if (apne) "Åpen" else "Foldet sammen",
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
}
