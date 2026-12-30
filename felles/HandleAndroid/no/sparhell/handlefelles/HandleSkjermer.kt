package no.sparhell.handlefelles

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.AssistChip
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

// Skjermene til den delte handlelista (skisse 3A), tilpasset Android: hovedlista, «Ny vare», «Handlet» og innstillinger.
// Samme innhold og oppførsel som HandleListeView i felles/Handle/HandleListe.swift.

/**
 * Hele handlelista. [lukk]: vis tilbake-pil (når lista er åpnet fra en annen app-skjerm, som i Hjem).
 * [loggUt]: bare Handle-appen – raden «Logg ut av Handle» i innstillingene.
 */
@Composable
fun HandleListeSkjerm(lukk: (() -> Unit)? = null, loggUt: (() -> Unit)? = null) {
    var side by rememberSaveable { mutableStateOf("liste") }
    // Henter når lista åpnes og hvert minutt mens den er åpen, så det den andre legger inn dukker opp
    // Bare mens appen er framme, og med en gang den kommer fram igjen (som på iPhone). Før gikk den i bakgrunnen også, og
    // lista kunne være opptil et minutt gammel når appen ble åpnet (kontroll 22.12.2026)
    val eier = LocalLifecycleOwner.current
    LaunchedEffect(eier) { eier.repeatOnLifecycle(Lifecycle.State.STARTED) { while (true) { HandleLager.last(); delay(60_000) } } }
    DisposableEffect(Unit) { onDispose { HandleLager.fullforAngre() } }
    BackHandler(enabled = side != "liste" || lukk != null) { if (side != "liste") side = "liste" else lukk?.invoke() }
    when (side) {
        "ny" -> HandleNyVare { side = "liste" }
        "handlet" -> HandleHandlet { side = "liste" }
        "innst" -> HandleInnstillinger(loggUt) { side = "liste" }
        else -> HandleHovedliste(lukk) { side = it }
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun HandleHovedliste(lukk: (() -> Unit)?, aapne: (String) -> Unit) {
    val l = HandleLager
    val scope = rememberCoroutineScope()
    var henter by remember { mutableStateOf(false) }
    // Husker hvor på lista man var, også til neste gang appen åpnes
    val tilstand = rememberLazyListState(initialFirstVisibleItemIndex = l.rullTil, initialFirstVisibleItemScrollOffset = l.rullInn)
    LaunchedEffect(tilstand) {
        snapshotFlow { tilstand.firstVisibleItemIndex to tilstand.firstVisibleItemScrollOffset }
            .collect { (rad, inn) -> l.rullTil = rad; l.rullInn = inn }
    }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Handle") },
                navigationIcon = {
                    if (lukk != null) IconButton(onClick = lukk) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Tilbake") }
                },
                actions = {
                    TextButton(onClick = { aapne("handlet") }) { Text("Handlet") }
                    IconButton(onClick = { aapne("innst") }) { Icon(Icons.Filled.Settings, contentDescription = "Innstillinger") }
                },
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(
                onClick = { aapne("ny") },
                icon = { Icon(Icons.Filled.Add, contentDescription = null) },
                text = { Text("Ny vare") },
            )
        },
    ) { pad ->
        PullToRefreshBox(
            isRefreshing = henter,
            onRefresh = { scope.launch { henter = true; l.last(alt = true); henter = false } },
            modifier = Modifier.padding(pad).fillMaxSize(),
        ) {
            LazyColumn(Modifier.fillMaxSize(), state = tilstand, contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 96.dp)) {
                item(key = "status") { HandleStatus() }
                if (l.varer.isEmpty()) {
                    item(key = "tom") {
                        Column(Modifier.fillMaxWidth().padding(vertical = 40.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                            if (l.lastet) {
                                Icon(Icons.Filled.ShoppingCart, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(40.dp))
                                Spacer(Modifier.height(8.dp))
                                Text("Ingenting å handle", style = MaterialTheme.typography.titleMedium)
                                Text("Legg til varer med «Ny vare», eller trykk på en vare du pleier å kjøpe.",
                                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp))
                            } else {
                                CircularProgressIndicator()
                                Text("Henter lista", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                            }
                        }
                    }
                } else {
                    items(l.varer, key = { it.id }) { v ->
                        Card(
                            Modifier.fillMaxWidth().padding(vertical = 2.dp),
                            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
                        ) { HandleRad(v) }
                    }
                }
                if (l.pleier.isNotEmpty()) {
                    item(key = "pleier") {
                        Column(Modifier.fillMaxWidth().padding(top = 16.dp)) {
                            Text("Pleier å kjøpe", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            HandlePleier()
                        }
                    }
                }
            }
            HandleAngreBoble(Modifier.align(Alignment.BottomCenter).padding(bottom = 88.dp))
        }
    }
}

/** Brikkene «+ Brød»: ett trykk legger varen på lista. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun HandlePleier() {
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        HandleLager.pleier.forEach { k ->
            AssistChip(
                onClick = { HandleLager.leggTil(k.tekst) },
                label = { Text(HandleLenker.kortnavn(k.tekst)) },
                leadingIcon = { Icon(Icons.Filled.Add, contentDescription = "Legg på lista", modifier = Modifier.size(18.dp)) },
            )
        }
    }
}

/** Én vare: sirkel som krysser av, navnet, hvem som la den inn (når det er den andre) og liten Slett. */
@Composable
fun HandleRad(v: HandleVare) {
    val haptikk = LocalHapticFeedback.current
    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = { haptikk.performHapticFeedback(HapticFeedbackType.LongPress); HandleLager.kryssAv(v) }) {
            Box(Modifier.size(24.dp).border(2.dp, MaterialTheme.colorScheme.outline, CircleShape))
        }
        HandleVareNavn(v.tekst, Modifier.weight(1f).padding(vertical = 8.dp))
        val av = v.lagetAv
        if (!av.isNullOrEmpty() && av != HandleLager.hvem) {
            Text(av, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 4.dp))
        }
        IconButton(onClick = { HandleLager.slett(v) }) {
            Icon(Icons.Filled.Close, contentDescription = "Slett ${HandleLenker.kortnavn(v.tekst)}", tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

/** Feil og «uten nett» øverst i lista – aldri en dialog. */
@Composable
fun HandleStatus() {
    val l = HandleLager
    Column {
        l.feil?.let { f ->
            Card(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
                Column(Modifier.padding(12.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Filled.Warning, contentDescription = null, tint = Color(0xFFFF9500))
                        Spacer(Modifier.width(8.dp))
                        Text("${f.tjeneste} feilet (${f.kode})", fontWeight = FontWeight.SemiBold)
                    }
                    Text(f.tekst, modifier = Modifier.padding(top = 2.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(top = 4.dp)) {
                        OutlinedButton(onClick = { l.provIgjen() }) { Text("Prøv igjen") }
                        TextButton(onClick = { l.feil = null }) { Text("Skjul") }
                    }
                }
            }
        }
        l.frakoblet?.let { grunn ->
            Card(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
                Column(Modifier.padding(12.dp)) {
                    Text(grunn, fontWeight = FontWeight.SemiBold)
                    Text(if (l.ventende == 0) "Lista virker som før. Det du endrer, sendes når nettet er tilbake." else l.ventendeTekst)
                }
            }
        }
    }
}

/** Angre-boblen nederst: «Melk» er handlet · Angre. Står i seks sekunder. */
@Composable
fun HandleAngreBoble(modifier: Modifier = Modifier) {
    val a = HandleLager.angre ?: return
    Surface(
        modifier = modifier.padding(horizontal = 16.dp).navigationBarsPadding(),
        shape = RoundedCornerShape(28.dp),
        color = MaterialTheme.colorScheme.inverseSurface,
        shadowElevation = 6.dp,
    ) {
        Row(Modifier.padding(start = 18.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("«${HandleLenker.kortnavn(a.vare.tekst)}» er " + if (a.handlet) "handlet" else "slettet",
                color = MaterialTheme.colorScheme.inverseOnSurface, modifier = Modifier.weight(1f, fill = false))
            TextButton(onClick = { HandleLager.angreSiste() }) { Text("Angre", color = MaterialTheme.colorScheme.inversePrimary) }
        }
    }
}

/** «Ny vare»: tekstfelt, forslag fra tidligere kjøp, «Lagt til: …». Blir stående til «Ferdig». */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HandleNyVare(ferdig: () -> Unit) {
    val l = HandleLager
    var tekst by rememberSaveable { mutableStateOf("") }
    var lagtTil by rememberSaveable { mutableStateOf(listOf<String>()) }
    var fantes by rememberSaveable { mutableStateOf<String?>(null) }
    val fokus = remember { FocusRequester() }
    val haptikk = LocalHapticFeedback.current
    fun legg(t: String) {
        val navn = t.trim()
        when (l.leggTil(navn)) {
            LagtTil.NY -> { lagtTil = lagtTil + navn; fantes = null; haptikk.performHapticFeedback(HapticFeedbackType.LongPress) }
            LagtTil.FANTES -> fantes = navn
            LagtTil.TOM -> {}
        }
        tekst = ""
    }
    // Det som står i feltet når skjermen lukkes, legges også til – ingenting som er skrevet går tapt
    fun lukk() { if (tekst.isNotBlank()) l.leggTil(tekst); ferdig() }
    BackHandler { lukk() }
    LaunchedEffect(Unit) { fokus.requestFocus() }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Ny vare") },
                navigationIcon = { IconButton(onClick = { lukk() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Tilbake") } },
                actions = { TextButton(onClick = { lukk() }) { Text("Ferdig") } },
            )
        },
    ) { pad ->
        LazyColumn(Modifier.padding(pad).fillMaxSize().imePadding(), contentPadding = PaddingValues(16.dp)) {
            item(key = "felt") {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        tekst, { tekst = it },
                        label = { Text("Vare") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { legg(tekst) }),
                        modifier = Modifier.weight(1f).focusRequester(fokus),
                    )
                    Button(onClick = { legg(tekst) }, enabled = tekst.isNotBlank()) { Text("Legg til") }
                }
            }
            if (lagtTil.isNotEmpty()) {
                item(key = "lagt") {
                    Row(Modifier.padding(top = 10.dp)) {
                        Text("Lagt til: ", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(HandleLager.varetekst(lagtTil), fontWeight = FontWeight.SemiBold)
                    }
                }
            }
            fantes?.let { f ->
                item(key = "fantes") { Text("«${HandleLenker.kortnavn(f)}» står på lista fra før.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 10.dp)) }
            }
            val forslag = l.forslag(tekst)
            if (forslag.isNotEmpty()) {
                item(key = "kjopt") {
                    Text("Kjøpt før", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(top = 18.dp, bottom = 4.dp))
                }
                items(forslag, key = { "f-" + it.tekst.lowercase() }) { k ->
                    Row(
                        Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable { legg(k.tekst) },
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Icon(Icons.Filled.Add, contentDescription = "Legg på lista", tint = MaterialTheme.colorScheme.primary)
                        Spacer(Modifier.width(12.dp))
                        Text(HandleLenker.kortnavn(k.tekst))
                    }
                    HorizontalDivider()
                }
            }
        }
    }
}

private val datoFormat = DateTimeFormatter.ofPattern("d. MMMM", Locale("nb", "NO"))
private fun handletDato(iso: String?): String? = try {
    if (iso == null) null else "Handlet " + Instant.parse(iso).atZone(ZoneId.systemDefault()).format(datoFormat)
} catch (e: Exception) { null }

/** «Handlet»: det som er krysset av de siste 30 dagene, med «På lista» for å legge det inn igjen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HandleHandlet(ferdig: () -> Unit) {
    val l = HandleLager
    BackHandler { ferdig() }
    LaunchedEffect(Unit) { l.last(alt = true) }
    val rader = remember(l.handlet) { l.handlet.distinctBy { it.tekst.lowercase() } }
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Handlet") },
                navigationIcon = { IconButton(onClick = ferdig) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Tilbake") } },
            )
        },
    ) { pad ->
        LazyColumn(Modifier.padding(pad).fillMaxSize(), contentPadding = PaddingValues(16.dp)) {
            if (rader.isEmpty()) {
                item(key = "tom") {
                    Column(Modifier.fillMaxWidth().padding(vertical = 40.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Text("Ingenting handlet ennå", style = MaterialTheme.typography.titleMedium)
                        Text("Varer du krysser av, havner her i 30 dager.", color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp))
                    }
                }
            }
            items(rader, key = { it.id }) { v ->
                Row(Modifier.fillMaxWidth().heightIn(min = 56.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f).padding(vertical = 6.dp)) {
                        HandleVareNavn(v.tekst)
                        handletDato(v.doneAt)?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                    }
                    if (l.varer.any { it.tekst.equals(v.tekst, ignoreCase = true) }) {
                        Icon(Icons.Filled.Check, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(18.dp))
                        Text(" På lista", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    } else {
                        OutlinedButton(onClick = { l.leggTil(v.tekst) }) {
                            Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                            Text(" På lista")
                        }
                    }
                }
                HorizontalDivider()
            }
        }
    }
}

/** Innstillinger: hvem som bruker enheten, synk og (i Handle-appen) «Logg ut». Alt ligger i appen. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun HandleInnstillinger(loggUt: (() -> Unit)?, ferdig: () -> Unit) {
    val l = HandleLager
    BackHandler { ferdig() }
    LaunchedEffect(Unit) { l.fullforAngre() }   // en sletting i angre-boblen skal med i køen før «Logg ut» (kontroll 22.12.2026)
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Innstillinger") },
                navigationIcon = { IconButton(onClick = ferdig) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Tilbake") } },
            )
        },
    ) { pad ->
        Column(Modifier.padding(pad).padding(16.dp).fillMaxSize(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Hvem bruker denne enheten", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (l.hvemFraApp == null) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("Elisabeth", "Tor").forEach { n ->
                        FilterChip(selected = l.hvem == n, onClick = { l.settHvem(n) }, label = { Text(n) })
                    }
                }
            } else {
                Text(l.hvem, fontWeight = FontWeight.SemiBold)
                Text("Byttes i innstillingene i appen.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Text("Varer den andre har lagt inn, får navnet i grått til høyre.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.height(12.dp))
            Text("Synk", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
            val naar = l.oppdatert?.let {
                Instant.ofEpochMilli(it).atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("d. MMMM 'kl.' HH:mm", Locale("nb", "NO")))
            }
            Text("Sist hentet: " + (naar ?: "ikke ennå"))
            if (l.ventende > 0) Text(l.ventendeTekst)
            if (loggUt != null) {
                Spacer(Modifier.height(12.dp))
                OutlinedButton(onClick = loggUt, enabled = l.ventende == 0) { Text("Logg ut av Handle") }
                if (l.ventende > 0) Text("Du kan logge ut når endringene som venter, er sendt.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}
