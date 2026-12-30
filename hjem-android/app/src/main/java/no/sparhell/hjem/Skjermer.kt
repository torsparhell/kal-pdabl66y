package no.sparhell.hjem

import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import no.sparhell.handlefelles.HandleAngreBoble
import no.sparhell.handlefelles.HandleLager
import no.sparhell.handlefelles.HandleListeSkjerm
import no.sparhell.handlefelles.HandlePleier
import no.sparhell.handlefelles.HandleRad
import no.sparhell.tofaktor.KodeSkjema

import androidx.compose.material3.Switch

import androidx.compose.foundation.selection.toggleable

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ShoppingCart
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.delay
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

@Composable
fun HjemApp(m: HjemModell) {
    val view = LocalView.current
    DisposableEffect(m.visning) {
        view.keepScreenOn = m.erVegg
        onDispose { }
    }
    // Feil fra «Album til veggen». Uten nett står det bare i Innstillinger.
    val vegg = VeggBilder.status
    LaunchedEffect(vegg.feil, vegg.kode) {
        val tekst = vegg.feil
        if (tekst != null && vegg.kode != "uten nett" && m.innlogget) {
            m.feil = HjemFeil("Bilder til veggen", vegg.kode ?: "", tekst) { VeggBilder.planlegg(view.context.applicationContext) }
        }
    }
    // Feil vises som banner øverst med tjeneste, feilkode og «Prøv igjen» – ingen popup (gk-hjem-09).
    Box(Modifier.fillMaxSize()) {
        if (m.innlogget) {
            // Forsiden husker hvor langt den er rullet mens en side er åpen
            val husker = rememberSaveableStateHolder()
            var side by rememberSaveable { mutableStateOf<String?>(null) }
            LaunchedEffect(m.visHjemme) { if (!m.visHjemme) side = null }
            when (side.takeIf { m.visHjemme }) {
                HjemmeData.HUSET -> HusetSkjerm(m.hjemme) { side = null }
                HjemmeData.SPARING -> SparingSkjerm(m.hjemme, slett = { m.slettSparemal(it) }) { side = null }
                else -> husker.SaveableStateProvider("forside") { HovedSkjerm(m) { side = it } }
            }
        } else LoginSkjerm(m)
        m.feil?.let { f -> Feilbanner(f, lukk = { m.feil = null }) }
        // Angre-boblen for den felles handlelista (når Hjems egen boble ikke står der)
        if (m.angre == null) HandleAngreBoble(Modifier.align(Alignment.BottomCenter).padding(bottom = 16.dp))
        m.angre?.let { a ->
            Card(
                Modifier.align(Alignment.BottomCenter).padding(16.dp).navigationBarsPadding(),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.inverseSurface),
            ) {
                Row(Modifier.padding(start = 16.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(a.tekst, color = MaterialTheme.colorScheme.inverseOnSurface, modifier = Modifier.weight(1f, fill = false))
                    TextButton(onClick = { m.angreSiste() }) { Text("Angre", color = MaterialTheme.colorScheme.inversePrimary) }
                }
            }
        }
    }
}

@Composable
fun LoginSkjerm(m: HjemModell) {
    var epost by rememberSaveable { mutableStateOf(Api.epost ?: "") }
    var passord by remember { mutableStateOf("") }
    var melding by remember { mutableStateOf<String?>(null) }
    var opptatt by remember { mutableStateOf(false) }
    var venterPaaKode by remember { mutableStateOf(Api.venterPaaKode) }
    Scaffold { pad ->
        Column(
            Modifier.padding(pad).padding(24.dp).fillMaxWidth().imePadding(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Spacer(Modifier.heightIn(min = 48.dp))
            if (venterPaaKode) {
                KodeSkjema(send = { m.bekreftKode(it) }, tilbake = { Api.avbrytKode(); venterPaaKode = false; melding = it })
                return@Column
            }
            Text(BuildConfig.NAVN, style = MaterialTheme.typography.displaySmall)
            OutlinedTextField(epost, { epost = it }, label = { Text("E-post") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next), modifier = Modifier.fillMaxWidth())
            OutlinedTextField(passord, { passord = it }, label = { Text("Passord") }, singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done), modifier = Modifier.fillMaxWidth())
            Button(
                onClick = { opptatt = true; m.loggInn(epost, passord) { opptatt = false; melding = it; venterPaaKode = Api.venterPaaKode; if (it == null) passord = "" } },
                enabled = epost.isNotBlank() && passord.isNotEmpty() && !opptatt,
                modifier = Modifier.fillMaxWidth(),
            ) { Text(if (opptatt) "Logger inn" else "Logg inn") }
            melding?.let { Text(it, color = MaterialTheme.colorScheme.error) }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HovedSkjerm(m: HjemModell, aapne: (String) -> Unit = {}) {
    var visTegn by remember { mutableStateOf(false) }
    var visInnst by remember { mutableStateOf(false) }
    val slaPaKalender = kalenderPa(m.kalender)
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(remember(m.dag) { Dato.overskrift() }) },
                actions = {
                    IconButton(onClick = { visTegn = true }) { Icon(Icons.Filled.Edit, contentDescription = "Ny beskjed") }
                    IconButton(onClick = { visInnst = true }) { Icon(Icons.Filled.Settings, contentDescription = "Innstillinger") }
                },
            )
        },
    ) { pad ->
        Box(Modifier.padding(pad).fillMaxSize()) { Oppdaterbar(!m.erVegg, m.drar, { m.dra() }) { BoxWithConstraints(Modifier.fillMaxSize()) {
            val innhold = PaddingValues(horizontal = 16.dp, vertical = 8.dp)
            if (maxWidth >= 840.dp) {
                Row(Modifier.fillMaxSize()) {
                    LazyColumn(Modifier.weight(1f), contentPadding = innhold) { frakoblet(m); if (m.erVegg) klokke(m); vaer(m); husk(m) }
                    LazyColumn(Modifier.weight(1f), contentPadding = innhold) { beskjeder(m) }
                    LazyColumn(Modifier.weight(1f).imePadding(), contentPadding = innhold) { lister(m) }
                }
            } else if (maxWidth >= 600.dp) {
                Row(Modifier.fillMaxSize()) {
                    LazyColumn(Modifier.weight(1f), contentPadding = innhold) { frakoblet(m); if (m.erVegg) klokke(m); vaer(m); husk(m); beskjeder(m) }
                    LazyColumn(Modifier.weight(1f).imePadding(), contentPadding = innhold) { lister(m) }
                }
            } else {
                LazyColumn(Modifier.fillMaxSize().imePadding(), contentPadding = innhold) {
                    frakoblet(m)
                    if (m.erVegg) klokke(m)
                    vaer(m); husk(m); kalenderen(m, slaPaKalender); beskjeder(m); lister(m); hjemme(m, aapne)
                }
            }
        } } }
    }
    if (visTegn) TegneArk(m) { visTegn = false }
    if (visInnst) InnstillingerDialog(m, slaPaKalender) { visInnst = false }
}

// ---------- seksjoner ----------

private fun LazyListScope.seksjon(tittel: String, m: HjemModell, innhold: @Composable () -> Unit) {
    item(key = "t-$tittel") {
        Text(tittel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
            modifier = Modifier.padding(start = 4.dp, top = 16.dp, bottom = 8.dp))
    }
    item(key = "k-$tittel") {
        Card(
            Modifier.fillMaxWidth(),
            border = if (m.erEink) CardDefaults.outlinedCardBorder() else null,
            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
        ) { Column(Modifier.padding(vertical = 4.dp)) { innhold() } }
    }
}

/** Vises øverst når siste henting feilet: hvor gamle dataene er, og om noe venter på å bli sendt. */
private fun LazyListScope.frakoblet(m: HjemModell) {
    val grunn = m.frakoblet ?: return
    item(key = "frakoblet") {
        Card(Modifier.fillMaxWidth().padding(vertical = 4.dp), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)) {
            Column(Modifier.padding(16.dp)) {
                Text(grunn, style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                val tid = if (m.oppdatert > 0) java.time.Instant.ofEpochMilli(m.oppdatert).atZone(ZoneId.systemDefault())
                    .format(java.time.format.DateTimeFormatter.ofPattern("d. MMM 'kl.' HH:mm", java.util.Locale.forLanguageTag("nb"))) else null
                Text(if (tid != null) "Viser det som var oppdatert $tid." else "Har ikke hentet noe ennå.",
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (m.antallVentende > 0) Text(
                    if (m.antallVentende == 1) "1 endring sendes når nettet er tilbake." else "${m.antallVentende} endringer sendes når nettet er tilbake.",
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private fun LazyListScope.klokke(m: HjemModell) {
    item(key = "klokke") {
        val naa by produceState(LocalTime.now()) {
            while (true) { value = LocalTime.now(); delay(10_000) }
        }
        Column(Modifier.padding(start = 4.dp, top = 8.dp)) {
            Text(naa.format(DateTimeFormatter.ofPattern("HH:mm")), fontSize = 64.sp, fontWeight = FontWeight.Bold)
            Text(Dato.overskrift(), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

private fun LazyListScope.vaer(m: HjemModell) = seksjon("Været", m) {
    val v = m.vaer
    val s = m.sted
    if (s == null) {
        Text("Velg posisjon i Hjem-appen på iPhone eller på nettsiden.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    } else if (v == null) {
        Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
            Spacer(Modifier.width(12.dp)); Text("Henter været …")
        }
    } else {
        val naa = java.time.Instant.now()
        val rest = v.timer.filter { it.tid.isAfter(naa.minusSeconds(3600)) }
        val forst = rest.firstOrNull()
        if (forst != null) {
            val midnatt = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant()
            val idag = rest.filter { it.tid.isBefore(midnatt) }
            val mm = idag.mapNotNull { it.nedbor }.sum()
            Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(VaerTjeneste.ikon(forst.symbol), fontSize = 44.sp)
                Spacer(Modifier.width(12.dp))
                Text("${Math.round(forst.temp)}°", fontSize = 44.sp, fontWeight = FontWeight.Light)
                Spacer(Modifier.width(14.dp))
                Column {
                    Text(VaerTjeneste.navn(forst.symbol), style = MaterialTheme.typography.bodyLarge)
                    if (idag.isNotEmpty()) Text(
                        "Resten av dagen ${Math.round(idag.minOf { it.temp })}° til ${Math.round(idag.maxOf { it.temp })}°, " +
                            if (mm >= 0.1) "%.1f mm".format(Dato.norsk, mm) else "oppholdsvær",
                        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text("Vind ${Math.round(forst.vind)} m/s", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(start = 8.dp, end = 8.dp, bottom = 12.dp)) {
                rest.take(24).forEachIndexed { i, t ->
                    Column(Modifier.width(54.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(if (i == 0) "Nå" else t.tid.atZone(ZoneId.systemDefault()).format(DateTimeFormatter.ofPattern("HH")),
                            style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text(VaerTjeneste.ikon(t.symbol), fontSize = 22.sp)
                        Text("${Math.round(t.temp)}°")
                        Text(t.nedbor?.takeIf { it > 0 }?.let { "%.1f".format(Dato.norsk, it) } ?: " ",
                            style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                    }
                }
            }
        }
    }
}

private fun LazyListScope.husk(m: HjemModell) = seksjon("Husk i dag", m) {
    val huske = m.liste.filter { !it.done && it.liste == "huske" && (it.frist ?: "9") <= m.dag }
    val handle = HandleLager.varer   // den felles handlelista (felles/HandleAndroid)
    val nye = m.beskjeder.filter { it.settAt == null && m.erTilMeg(it) }
    GliRader(huske, { it.id }, rolig = m.erEink) { _, r -> ListeRadRad(m, r, visFrist = false) }
    if (handle.isNotEmpty()) {
        Rad(ikon = { Icon(Icons.Filled.ShoppingCart, null, tint = if (m.erEink) Color.Black else Color(0xFF34A853)) }) {
            Text("Handle: " + handle.take(4).joinToString(", ") { it.tekst } + if (handle.size > 4) " og ${handle.size - 4} til" else "")
        }
    }
    if (nye.isNotEmpty()) {
        Rad(ikon = { Icon(Icons.Filled.Favorite, null, tint = if (m.erEink) Color.Black else Color(0xFFE91E63)) }) {
            Text(if (nye.size == 1) "Ny beskjed fra ${nye[0].fra ?: ""}" else "${nye.size} nye beskjeder")
        }
    }
    if (huske.isEmpty() && handle.isEmpty() && nye.isEmpty()) {
        Text("Ingenting å huske i dag.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Rad(ikon: @Composable () -> Unit, innhold: @Composable () -> Unit) {
    Row(Modifier.fillMaxWidth().heightIn(min = 56.dp).padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.width(36.dp)) { ikon() }
        Box(Modifier.weight(1f)) { innhold() }
    }
}

@Composable
private fun ListeRadRad(m: HjemModell, r: ListeRad, visFrist: Boolean) {
    val haptikk = LocalHapticFeedback.current
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp)
            .clickable(role = Role.Checkbox) { haptikk.performHapticFeedback(HapticFeedbackType.LongPress); m.veksle(r) }
            .padding(start = 4.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Checkbox(checked = r.done, onCheckedChange = { m.veksle(r) })
        Text(
            r.tekst, Modifier.weight(1f),
            color = if (r.done) MaterialTheme.colorScheme.onSurfaceVariant else MaterialTheme.colorScheme.onSurface,
            textDecoration = if (r.done) TextDecoration.LineThrough else null,
        )
        if (visFrist && r.frist != null) {
            Text(Dato.fristTekst(r.frist), style = MaterialTheme.typography.bodyMedium,
                color = if (!r.done && r.frist <= Dato.idag) Color(0xFFFF9500) else MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (visFrist) IconButton(onClick = { m.slett(r) }) { Icon(Icons.Filled.Close, contentDescription = "Slett", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
    }
}

/** Bare på telefonen (én kolonne, «Vanlig»). Ingen hendelser: ingen seksjon. Slått av eller sagt nei: ingen seksjon. */
private fun LazyListScope.kalenderen(m: HjemModell, slaPa: () -> Unit) {
    val k = m.kalender
    if (m.erVegg || k.av) return
    if (!k.tilgang) {
        seksjon("Kalenderen", m) {
            Box(Modifier.clickable(role = Role.Button, onClick = slaPa)) {
                Rad(ikon = { Icon(Icons.Filled.DateRange, null, tint = MaterialTheme.colorScheme.primary) }) { Text("Vis kalenderen") }
            }
        }
        return
    }
    val rader = k.rader.orEmpty()
    if (rader.isNotEmpty()) seksjon("Kalenderen", m) {
        val ctx = LocalContext.current
        KalenderRader(rader) { h ->
            // Bare på skjermen, ikke i feilloggen: ingenting om kalenderen sendes
            if (!apneHendelse(ctx, h)) m.feil = HjemFeil("Kalenderen", "ingen kalenderapp", "Fant ingen app som kan åpne hendelsen.")
        }
    } else if (k.lesefeil) seksjon("Kalenderen", m) {
        Text("Kunne ikke lese kalenderen. Dra ned for å prøve igjen.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

private fun LazyListScope.hjemme(m: HjemModell, aapne: (String) -> Unit) {
    if (m.visHjemme) seksjon("Hjemme", m) { HjemmeRader(m.hjemme, aapne); HorizontalDivider(Modifier.padding(start = 16.dp)); FliserTilIpaden() }
    // Bare i «Vanlig»: på veggskjerm og e-ink er forsiden som før
    else if (!m.erVegg) seksjon("Veggen", m) { FliserTilIpaden() }
}

private fun LazyListScope.lister(m: HjemModell) {
    item(key = "listevalg") {
        var valgt by rememberSaveable { mutableStateOf(Api.prefs.getString("liste", "handle") ?: "handle") }
        var ny by rememberSaveable { mutableStateOf("") }
        var frist by rememberSaveable { mutableStateOf<String?>(Dato.idag) }
        // «I dag» valgt i går (appen lå åpen over midnatt) er dagens dato (kontroll 22.12.2026)
        val gyldigFrist = frist?.let { if (it < m.dag) m.dag else it }
        var visHandle by rememberSaveable { mutableStateOf(false) }
        if (visHandle) {
            Dialog(onDismissRequest = { visHandle = false }, properties = DialogProperties(usePlatformDefaultWidth = false)) {
                HandleListeSkjerm(lukk = { visHandle = false })
            }
        }
        Column {
            Spacer(Modifier.heightIn(min = 16.dp))
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                listOf("handle" to "Handleliste", "huske" to "Huskeliste").forEachIndexed { i, (k, navn) ->
                    SegmentedButton(
                        selected = valgt == k,
                        onClick = { valgt = k; Api.prefs.edit().putString("liste", k).apply() },
                        shape = SegmentedButtonDefaults.itemShape(i, 2),
                    ) { Text(navn) }
                }
            }
            Spacer(Modifier.heightIn(min = 8.dp))
            Card(
                Modifier.fillMaxWidth(),
                border = if (m.erEink) CardDefaults.outlinedCardBorder() else null,
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
            ) {
                // Handlelista er den felles lista (felles/HandleAndroid, Tor 21.12.2026 skisse 3A): samme rader, kø og angre
                // som i Handle-appen. Huskelista er som før.
                var antall = 0
                if (valgt == "handle") {
                    GliRader(HandleLager.varer, { it.id }, rolig = m.erEink) { forst, v ->
                        if (!forst) HorizontalDivider(Modifier.padding(start = 56.dp))
                        HandleRad(v)
                    }
                    antall = HandleLager.varer.size
                } else {
                    val rader = m.liste.filter { it.liste == valgt }
                        .sortedWith(compareBy<ListeRad>({ it.done }, { it.frist ?: "9" }, { it.createdAt }))
                    GliRader(rader, { it.id }, rolig = m.erEink) { forst, r ->
                        if (!forst) HorizontalDivider(Modifier.padding(start = 56.dp))
                        ListeRadRad(m, r, visFrist = true)
                    }
                    antall = rader.size
                }
                if (antall > 0) HorizontalDivider(Modifier.padding(start = 56.dp))
                TextField(
                    ny, { ny = it },
                    placeholder = { Text(if (valgt == "handle") "Legg til vare" else "Legg til noe å huske") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                    keyboardActions = KeyboardActions(onDone = { m.leggTil(ny, valgt, gyldigFrist); ny = "" }),
                    colors = TextFieldDefaults.colors(
                        focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent,
                        focusedIndicatorColor = Color.Transparent, unfocusedIndicatorColor = Color.Transparent,
                    ),
                    modifier = Modifier.fillMaxWidth().padding(start = 40.dp),
                )
                if (valgt == "handle") {
                    // «Pleier å kjøpe» som brikker, og hele den felles lista (med Handlet) bak «Hele lista»
                    Column(Modifier.padding(start = 56.dp, end = 16.dp, bottom = 8.dp)) {
                        HandlePleier()
                        TextButton(onClick = { visHandle = true }) { Text("Hele lista") }
                    }
                }
                if (valgt == "huske") {
                    Row(Modifier.padding(start = 56.dp, end = 16.dp, bottom = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf(null to "Ingen dato", Dato.idag to "I dag", Dato.imorgen to "I morgen").forEach { (v, navn) ->
                            FilterChip(selected = gyldigFrist == v, onClick = { frist = v }, label = { Text(navn) })
                        }
                    }
                }
            }
        }
    }
}

private fun LazyListScope.beskjeder(m: HjemModell) = seksjon("Beskjeder", m) {
    if (m.beskjeder.isEmpty()) {
        Text("Ingen beskjeder. Trykk på blyanten for å skrive eller tegne en.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
    GliRader(m.beskjeder, { it.id }, rolig = m.erEink) { forst, b ->
        if (!forst) HorizontalDivider(Modifier.padding(start = 16.dp))
        val ny = b.settAt == null && (m.erTilMeg(b) || m.erVegg)
        // Bare beskjeder som faktisk er på skjermen, merkes som sett
        DisposableEffect(b.id) { m.beskjedSynes(b.id, true); onDispose { m.beskjedSynes(b.id, false) } }
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (ny) Icon(Icons.Filled.Favorite, "Ny", Modifier.size(14.dp), tint = if (m.erEink) Color.Black else Color(0xFFE91E63))
                if (ny) Spacer(Modifier.width(6.dp))
                Text("Fra ${b.fra ?: "?"} til ${if (b.til == "Alle") "alle" else b.til ?: "alle"}",
                    style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                Text(Dato.naar(b.createdAt) + if (b.fra == m.hvem && b.settAt != null) " · Sett" else "",
                    style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            b.tekst?.takeIf { it.isNotBlank() }?.let {
                Text(it, style = if (m.erVegg) MaterialTheme.typography.headlineSmall else MaterialTheme.typography.titleLarge, modifier = Modifier.padding(top = 4.dp))
            }
            b.tegning?.takeIf { it.strokes.isNotEmpty() }?.let { TegningVisning(it, m.erEink, Modifier.padding(top = 8.dp)) }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = { m.fjern(b) }) { Text("Fjern") }
            }
        }
    }
}

// ---------- ny beskjed ----------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TegneArk(m: HjemModell, lukk: () -> Unit) {
    val ark = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var fra by remember { mutableStateOf(if (m.erVegg) Api.prefs.getString("sisteFra", m.hvem) ?: m.hvem else m.hvem) }
    var til by remember { mutableStateOf(if (fra == "Tor") "Elisabeth" else "Tor") }
    // Utkastet ligger i modellen, så tekst og tegning overlever at arket sveipes ned, Tilbake og rotasjon (gk-hjem-14).
    val streker = m.utkastStreker
    var fargeValg by remember { mutableStateOf("#ff2d55") }
    var sender by remember { mutableStateOf(false) }
    val farger = listOf("#ff2d55", "#ff3b30", "#ff9500", "#34c759", "#007aff", "#af52de", "#000000")
    ModalBottomSheet(onDismissRequest = lukk, sheetState = ark) {
        // Arket kan rulles, så tegneflata nås på lave skjermer også når tastaturet er ute (designvalg punkt 19)
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Ny beskjed", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                Button(
                    enabled = !sender && (m.utkastTekst.isNotBlank() || streker.isNotEmpty()),
                    onClick = {
                        sender = true
                        Api.prefs.edit().putString("sisteFra", fra).apply()
                        val t = if (streker.isEmpty()) null else Tegning(4.0, 3.0, streker.map { it.copy(p = it.p.toList()) })
                        m.send(fra, til, m.utkastTekst.trim().ifEmpty { null }, t) { ok -> sender = false; if (ok) { m.utkastTekst = ""; m.utkastStreker.clear(); lukk() } }
                    },
                ) { Text("Send") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("Tor", "Elisabeth").forEach { n -> FilterChip(selected = fra == n, onClick = { fra = n; if (til == n) til = if (n == "Tor") "Elisabeth" else "Tor" }, label = { Text("Fra $n") }) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("Elisabeth", "Tor", "Alle").forEach { n -> FilterChip(selected = til == n, onClick = { til = n }, label = { Text("Til ${if (n == "Alle") "alle" else n}") }) }
            }
            OutlinedTextField(m.utkastTekst, { m.utkastTekst = it }, label = { Text("Beskjed (valgfritt)") }, modifier = Modifier.fillMaxWidth())
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                farger.forEach { f ->
                    Box(
                        Modifier.size(36.dp).selectable(selected = fargeValg == f, onClick = { fargeValg = f }, role = Role.RadioButton),
                        contentAlignment = Alignment.Center,
                    ) {
                        androidx.compose.foundation.Canvas(Modifier.size(if (fargeValg == f) 30.dp else 24.dp)) {
                            drawCircle(farge(f))
                        }
                    }
                }
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { if (streker.isNotEmpty()) streker.removeAt(streker.lastIndex) }) { Text("Angre") }
                TextButton(onClick = { streker.clear() }) { Text("Tøm") }
            }
            Tegneflate(streker, { fargeValg }, m.erEink)
            Text("Tegn med fingeren eller pennen.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

// ---------- innstillinger ----------

@Composable
fun InnstillingerDialog(m: HjemModell, slaPaKalender: () -> Unit, lukk: () -> Unit) {
    val ctx = LocalContext.current
    // Utlogging tømmer køen: spør først når noe ikke er sendt (feiljakt gj-b22-04, samme mønster som Gjøreliste)
    var sporLoggUt by remember { mutableStateOf(false) }
    var kontoMelding by remember { mutableStateOf("") }
    if (sporLoggUt) {
        AlertDialog(
            onDismissRequest = { sporLoggUt = false },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    TextButton(onClick = {
                        sporLoggUt = false
                        m.sendForUtlogging { ok ->
                            if (ok) { m.loggUt(); lukk() } else kontoMelding = "Endringene kunne ikke sendes nå. Du er fortsatt logget inn."
                        }
                    }) { Text("Send endringene først, så logg ut") }
                    TextButton(onClick = { sporLoggUt = false; m.loggUt(); lukk() }) {
                        Text("Logg ut og forkast ${m.ventendeTekst}")
                    }
                    TextButton(onClick = { sporLoggUt = false }) { Text("Avbryt") }
                }
            },
        )
    }
    AlertDialog(
        onDismissRequest = lukk,
        confirmButton = { TextButton(onClick = lukk) { Text("Ferdig") } },
        dismissButton = {
            // En sletting i angre-boblen legges i køen først, ellers kom raden tilbake etter utlogging (som på iPhone, kontroll 22.12.2026)
            TextButton(onClick = { m.fullforAngre(); if (m.venterVedUtlogging > 0) sporLoggUt = true else { m.loggUt(); lukk() } }) {
                Text("Logg ut", color = MaterialTheme.colorScheme.error)
            }
        },
        title = { Text("Innstillinger") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                Text("Hvem bruker denne enheten", style = MaterialTheme.typography.titleSmall)
                listOf("Tor", "Elisabeth").forEach { n -> ValgRad(n, m.hvem == n) { m.settHvem(n) } }
                Spacer(Modifier.heightIn(min = 12.dp))
                // Øverst, så den synes uten å rulle. Android-veggskjermen har ikke valget.
                if (!m.erVegg) {
                    VeggValg(m.hvem)
                    Spacer(Modifier.heightIn(min = 12.dp))
                }
                Text("Visning", style = MaterialTheme.typography.titleSmall)
                listOf("auto" to "Vanlig", "vegg" to "Veggskjerm", "eink" to "E-ink-skjerm").forEach { (k, n) ->
                    ValgRad(n, m.visning == k) { m.settVisning(k); Varsler.planlegg(ctx) }
                }
                Spacer(Modifier.heightIn(min = 12.dp))
                Row(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp)
                        .toggleable(value = m.varsler, onValueChange = { m.settVarsler(ctx, it) }, role = Role.Switch),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Varsel om nye beskjeder og ting på listene")
                        Text("Sjekkes omtrent hvert 15. minutt", style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Switch(checked = m.varsler, onCheckedChange = null)
                }
                // Veggskjerm og e-ink har ingen kalender
                if (!m.erVegg) Row(
                    Modifier.fillMaxWidth().heightIn(min = 48.dp)
                        .toggleable(value = m.kalender.pa, onValueChange = { if (it) slaPaKalender() else m.kalender.slaAv() }, role = Role.Switch),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        Text("Kalenderen på forsiden")
                        Text("Leses på telefonen og sendes ikke noe sted", style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Switch(checked = m.kalender.pa, onCheckedChange = null)
                }
                Spacer(Modifier.heightIn(min = 12.dp))
                Text("Innlogget som ${Api.epost ?: ""}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (kontoMelding.isNotEmpty()) Text(kontoMelding, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        },
    )
}

@Composable
private fun ValgRad(tekst: String, valgt: Boolean, velg: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).selectable(selected = valgt, onClick = velg, role = Role.RadioButton),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RadioButton(selected = valgt, onClick = null)
        Spacer(Modifier.width(8.dp))
        Text(tekst)
    }
}

@Composable
fun Feilbanner(f: HjemFeil, lukk: () -> Unit) {
    Card(
        Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp).statusBarsPadding(),
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
    ) {
        Row(Modifier.padding(start = 14.dp, end = 4.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("${f.tjeneste} feilet (${f.kode})", style = MaterialTheme.typography.titleSmall, color = Color(0xFFFF9500))
                Text(f.tekst, style = MaterialTheme.typography.bodySmall)
            }
            f.prov?.let { p -> TextButton(onClick = { lukk(); p() }) { Text("Prøv igjen") } }
            IconButton(onClick = lukk) { Icon(Icons.Filled.Close, contentDescription = "Skjul feilmeldingen") }
        }
    }
}
