@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.symptomer

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.health.connect.client.PermissionController
import kotlinx.coroutines.launch
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Tema

/** Første gang appen åpnes: ett skjermbilde, så er hun i gang. */
@Composable
fun OppstartSkjerm() {
    val ctx = LocalContext.current.applicationContext
    var valgt by rememberSaveable { mutableStateOf(listOf("Hodepine", "Mage")) }
    var faste by rememberSaveable { mutableStateOf(listOf<String>()) }
    var eget by rememberSaveable { mutableStateOf("") }
    var ekstra by rememberSaveable { mutableStateOf(listOf<String>()) }
    Scaffold(containerColor = androidx.compose.ui.graphics.Color.Transparent) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp)) {
            Text("Hva vil du følge med på?", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(top = 24.dp))
            Text("Velg noen. Du kan legge til flere når som helst.", style = MaterialTheme.typography.bodyLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 4.dp, bottom = 12.dp))
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                (FORSLAG + ekstra).forEach { navn ->
                    val pa = navn in valgt
                    FilterChip(selected = pa, onClick = { valgt = if (pa) valgt - navn else valgt + navn; if (pa) faste = faste - navn }, label = { Text(navn) })
                }
            }
            OutlinedTextField(eget, { eget = it }, label = { Text("Noe annet") }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(top = 12.dp),
                trailingIcon = {
                    TextButton(enabled = eget.isNotBlank(), onClick = {
                        val n = eget.trim().replaceFirstChar { it.uppercase() }; ekstra = ekstra + n; valgt = valgt + n; eget = ""
                    }) { Text("Legg til") }
                })
            if (valgt.isNotEmpty()) {
                Overskrift("Er noe av det nesten alltid der?")
                valgt.forEach { navn ->
                    val fast = navn in faste
                    Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text(navn, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                        FilterChip(selected = !fast, onClick = { faste = faste - navn }, label = { Text("Kommer og går") })
                        Spacer(Modifier.width(6.dp))
                        FilterChip(selected = fast, onClick = { faste = faste + navn }, label = { Text("Fast plage") })
                    }
                }
            }
            Button(enabled = valgt.isNotEmpty(), onClick = {
                Handling.fullforOppsett(ctx, valgt.map { it to if (it in faste) Type.FAST else Type.EPISODE })
            }, modifier = Modifier.fillMaxWidth().padding(top = 24.dp).height(52.dp)) { Text("Start") }
            val okt by Konto.innlogget.collectAsState()
            okt?.let { Text("Innlogget som ${it.epost} · samme konto som Vaner", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 10.dp).align(Alignment.CenterHorizontally)) }
        }
    }
}

/** Alle innstillingene ligger her (aldri i Android-innstillingene). */
@Composable
fun InnstillingerSkjerm(d: Data, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val tema by Fargetema.valgt.collectAsState()
    val pynt by Fargetema.pynt.collectAsState()
    val okt by Konto.innlogget.collectAsState()
    var symptomArk by remember { mutableStateOf<String?>(null) }
    var harHelse by remember { mutableStateOf(false) }
    val helseFeil by Helse.feil.collectAsState()
    LaunchedEffect(d.inn.helsePa) { harHelse = Helse.harTillatelse(ctx) }
    val sporHelse = rememberLauncherForActivityResult(PermissionController.createRequestPermissionResultContract()) { gitt ->
        val ok = gitt.containsAll(Helse.TILLATELSER)
        Handling.innstillinger(ctx) { it.copy(helsePa = ok) }
        harHelse = ok
        if (ok) scope.launch { Helse.hent(ctx) }
    }

    Scaffold(
        containerColor = androidx.compose.ui.graphics.Color.Transparent,
        topBar = {
            TopAppBar(title = { Text("Innstillinger") }, navigationIcon = {
                IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Tilbake") }
            }, colors = TopAppBarDefaults.topAppBarColors(containerColor = androidx.compose.ui.graphics.Color.Transparent))
        },
    ) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp)) {
            Overskrift("Symptomene dine")
            Gruppe {
                d.aktive.forEach { s ->
                    ListItem(
                        headlineContent = { Text(s.navn) },
                        supportingContent = {
                            Text(listOfNotNull(
                                if (s.type == Type.FAST) "Fast plage, vanlig ${s.vanlig}" else "Kommer og går",
                                if (s.fysioPerUke > 0) "fysio ${s.fysioPerUke} i uka" else null,
                            ).joinToString(" · "))
                        },
                        trailingContent = { Icon(Icons.Outlined.ChevronRight, null) },
                        modifier = Modifier.clickableRad { symptomArk = s.id },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                }
            }

            Overskrift("Syklus")
            Gruppe {
                Bryter("Følg med på syklus", "Mensdager i kalenderen, og om plager henger sammen med syklusen.", d.inn.syklusPa) { pa ->
                    Handling.innstillinger(ctx) { it.copy(syklusPa = pa) }
                }
            }

            Overskrift("Health Connect")
            Gruppe {
                Column(Modifier.padding(16.dp)) {
                    Text("Søvn og mensperioder fra Android- eller Samsung Helse. Appen leser bare, og bare det du sier ja til.",
                        style = MaterialTheme.typography.bodyMedium)
                    when {
                        !Helse.tilgjengelig(ctx) -> Text("Health Connect finnes ikke eller er stengt på denne telefonen. Appen virker som før uten.",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                        d.inn.helsePa && harHelse -> Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.CheckCircle, null, Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp)); Text("Koblet til", modifier = Modifier.weight(1f))
                            TextButton(onClick = { Handling.innstillinger(ctx) { it.copy(helsePa = false) }; Helse.sovn.value = emptyMap() }) { Text("Koble fra") }
                        }
                        else -> FilledTonalButton(onClick = { sporHelse.launch(Helse.TILLATELSER) }, modifier = Modifier.padding(top = 8.dp)) { Text("Koble til") }
                    }
                    helseFeil?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                }
            }

            Overskrift("Påminnelse")
            Gruppe {
                Bryter("Spør meg om kvelden", "Ett varsel kl. 20 hvis du ikke har logget noe den dagen.", d.inn.kveldPa) { pa ->
                    Handling.innstillinger(ctx) { it.copy(kveldPa = pa) }
                    if (pa) Kveld.planlegg(ctx) else Kveld.stopp(ctx)
                }
            }

            Overskrift("Tema")
            Gruppe {
                Tema.entries.forEach { t ->
                    ListItem(
                        headlineContent = { Text(t.tekst) }, supportingContent = { Text(t.beskrivelse) },
                        leadingContent = { RadioButton(selected = t == tema, onClick = { Fargetema.sett(ctx, t) }) },
                        modifier = Modifier.clickableRad { Fargetema.sett(ctx, t) },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    )
                }
                val likt by FellesTema.paa.collectAsState()
                Bryter("Samme tema i alle appene", "Bytter du her, følger de andre etter.", likt) { FellesTema.sett(ctx, it) }
                Bryter("Pynt", "Flaggermus, hjerter og skaller.", pynt) { Fargetema.settPynt(ctx, it) }
            }

            Overskrift("Hva er nytt")
            Gruppe {
                var vis by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
                Bryter("Vis hva som er nytt etter en oppdatering", null, vis) { vis = it; Oppdatering.settVisHvaErNytt(ctx, it) }
            }

            Overskrift("Konto")
            Gruppe {
                Column(Modifier.padding(16.dp)) {
                    Text("Innlogget som ${okt?.epost ?: ""}", style = MaterialTheme.typography.bodyLarge)
                    Text("Samme konto som Vaner, Løft og 75 Hard. Andre kan ikke lese det du logger.", style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    val loggUt = no.sparhell.felles.rememberLoggUt()
                    TextButton(onClick = loggUt, modifier = Modifier.padding(top = 4.dp)) { Text("Logg ut") }
                    SlettAltKnapp()
                    Text("Versjon ${Oppdatering.versjon(ctx)}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
    symptomArk?.let { id -> d.symptom(id)?.let { s -> SymptomArk(s, onLukk = { symptomArk = null }) } }
}

@Composable
private fun SymptomArk(s: Symptom, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    ModalBottomSheet(onDismissRequest = onLukk) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 28.dp)) {
            var navn by remember(s.id) { mutableStateOf(s.navn) }
            OutlinedTextField(navn, { navn = it; if (it.isNotBlank()) Handling.endreSymptom(ctx, s.id) { x -> x.copy(navn = it.trim()) } },
                label = { Text("Navn") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            Row(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilterChip(selected = s.type == Type.EPISODE, onClick = { Handling.endreSymptom(ctx, s.id) { it.copy(type = Type.EPISODE) } }, label = { Text("Kommer og går") })
                FilterChip(selected = s.type == Type.FAST, onClick = { Handling.endreSymptom(ctx, s.id) { it.copy(type = Type.FAST) } }, label = { Text("Fast plage") })
            }
            if (s.type == Type.FAST) {
                Text("Vanlig nivå: ${s.vanlig}", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(top = 16.dp))
                Slider(value = s.vanlig.toFloat(), onValueChange = { v -> Handling.endreSymptom(ctx, s.id) { it.copy(vanlig = Math.round(v)) } },
                    valueRange = 1f..10f, steps = 8)
            }
            Row(Modifier.fillMaxWidth().padding(top = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("Fysioøvelser", style = MaterialTheme.typography.bodyLarge)
                    Text(if (s.fysioPerUke == 0) "Ingen" else "${s.fysioPerUke} ganger i uka", style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                IconButton(enabled = s.fysioPerUke > 0, onClick = { Handling.endreSymptom(ctx, s.id) { it.copy(fysioPerUke = it.fysioPerUke - 1) } }) {
                    Icon(Icons.Outlined.Remove, "Færre")
                }
                IconButton(enabled = s.fysioPerUke < 14, onClick = { Handling.endreSymptom(ctx, s.id) { it.copy(fysioPerUke = it.fysioPerUke + 1) } }) {
                    Icon(Icons.Outlined.Add, "Flere")
                }
            }
            Row(Modifier.fillMaxWidth().padding(top = 16.dp)) {
                TextButton(onClick = { Handling.skjulSymptom(ctx, s); onLukk() }) { Icon(Icons.Outlined.Delete, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Fjern fra lista") }
                Spacer(Modifier.weight(1f))
                Button(onClick = onLukk) { Text("Ferdig") }
            }
        }
    }
}

@Composable
private fun Gruppe(innhold: @Composable ColumnScope.() -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) { Column(Modifier.fillMaxWidth(), content = innhold) }
}

@Composable
private fun Bryter(tittel: String, under: String?, pa: Boolean, onEndre: (Boolean) -> Unit) {
    ListItem(
        headlineContent = { Text(tittel) }, supportingContent = under?.let { { Text(it) } },
        trailingContent = { Switch(checked = pa, onCheckedChange = onEndre) },
        modifier = Modifier.clickableRad { onEndre(!pa) },
        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
    )
}

fun Modifier.clickableRad(onClick: () -> Unit): Modifier = this.clickable(onClick = onClick)


/**
 * «Slett alle dataene mine» (gk 21.12.2026): helsedata skal kunne slettes i appen, ikke bare via chat eller e-post.
 * Valgboksen sier hele handlingen; det kan ikke angres, fordi kontoens kopi slettes også.
 */
@Composable
private fun SlettAltKnapp() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var spor by remember { mutableStateOf(false) }
    var sletter by remember { mutableStateOf(false) }
    TextButton(onClick = { spor = true }) { Text("Slett alle dataene mine") }
    if (spor) AlertDialog(
        onDismissRequest = { if (!sletter) spor = false },
        text = { Text("Alt du har logget i Symptomer slettes fra telefonen og kontoen. Det kan ikke angres. Vaner, Løft og 75 Hard berøres ikke.") },
        confirmButton = {
            TextButton(enabled = !sletter, onClick = {
                sletter = true
                scope.launch {
                    val ok = Sky.slettAlt(ctx)
                    sletter = false; spor = false
                    if (!ok) no.sparhell.felles.FeilBanner.vis(ctx, "Kontoen", "slett", "Dataene ble ikke slettet. Prøv igjen når du er på nett.", "SlettAlt")
                }
            }) { Text("Slett alt i Symptomer") }
        },
        dismissButton = { TextButton(enabled = !sletter, onClick = { spor = false }) { Text("Avbryt") } },
    )
}
