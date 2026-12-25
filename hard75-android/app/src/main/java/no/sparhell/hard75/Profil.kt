@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.hard75

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import java.time.LocalDate
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.FlaggermusFlokk
import no.sparhell.felles.HvaErNyttArk
import no.sparhell.felles.Konto
import no.sparhell.felles.LocalClaude
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.PassordFelt
import no.sparhell.felles.PyntFigur
import no.sparhell.felles.visAngre
import no.sparhell.felles.Figur
import no.sparhell.felles.Tema

/**
 * Profil (innstillingene): alle reglene kan endres av henne (Tor 14.12.2026), ferdige varianter, ny start, konto og hva som er nytt.
 * Endrer hun en regel selv, blir varianten «Egen». Alt lagres med en gang.
 */
@Composable
fun ProfilSkjerm(d: Data, idag: LocalDate, modifier: Modifier) {
    val ctx = LocalContext.current.applicationContext
    val r = d.regler
    fun sett(ny: Regler) = Lager.settRegler(ctx, ny.copy(variant = "Egen"))

    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text("Profil", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(end = 130.dp, top = 8.dp))

        Seksjon("Regler") {
            Text("Variant", style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
            Row(Modifier.padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Regler.VARIANTER.forEach { v ->
                    FilterChip(selected = r.variant == v.variant, onClick = {
                        val for_ = r
                        Lager.settRegler(ctx, v.copy(dager = r.dager, kostholdNavn = r.kostholdNavn))
                        visAngre("Reglene er satt til ${v.variant}") { Lager.settRegler(ctx, for_) }
                    }, label = { Text(v.variant) })
                }
                FilterChip(selected = r.variant == "Egen", onClick = { if (r.variant != "Egen") sett(r) }, label = { Text("Egen") })
            }
            Stepper("Antall dager", "${r.dager}", { sett(r.copy(dager = (r.dager - 1).coerceAtLeast(1))) }, { sett(r.copy(dager = r.dager + 1)) })
            Stepper("Vann per dag", "${glassTall(r.vannMl)} glass · ${literTekst(r.vannLiter)}",
                { sett(r.copy(vannLiter = snapVann((r.vannLiter - 0.25).coerceAtLeast(0.0)))) },
                { sett(r.copy(vannLiter = snapVann(r.vannLiter + 0.25))) })
            Stepper("Økter per dag", "${r.okter}", { sett(r.copy(okter = (r.okter - 1).coerceAtLeast(0))) }, { sett(r.copy(okter = (r.okter + 1).coerceAtMost(4))) })
            if (r.okter > 0) {
                Stepper("Minutter per økt", "${r.minutter} min", { sett(r.copy(minutter = (r.minutter - 5).coerceAtLeast(5))) }, { sett(r.copy(minutter = r.minutter + 5)) })
                Bryter("Én økt må være ute", r.enUte) { sett(r.copy(enUte = it)) }
            }
            Stepper("Sider per dag", "${r.sider}", { sett(r.copy(sider = (r.sider - 1).coerceAtLeast(0))) }, { sett(r.copy(sider = r.sider + 1)) })
            Bryter("Bilde hver dag", r.bilde) { sett(r.copy(bilde = it)) }
            Bryter("Følg kostholdet", r.kosthold) { sett(r.copy(kosthold = it)) }
            if (r.kosthold) KostholdFelt(r.kostholdNavn) { sett(r.copy(kostholdNavn = it)) }
            Bryter("Ingen alkohol", r.alkohol) { sett(r.copy(alkohol = it)) }
            Text("Når en dag ikke blir fullført", style = MaterialTheme.typography.labelLarge, modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)) {
                SegmentedButton(selected = r.glipp == Glipp.START_PA_NYTT, onClick = { sett(r.copy(glipp = Glipp.START_PA_NYTT)) },
                    shape = SegmentedButtonDefaults.itemShape(0, 2)) { Text("Start på nytt") }
                SegmentedButton(selected = r.glipp == Glipp.FORTSETT, onClick = { sett(r.copy(glipp = Glipp.FORTSETT)) },
                    shape = SegmentedButtonDefaults.itemShape(1, 2)) { Text("Bare fortsett") }
            }
            Spacer(Modifier.height(4.dp))
        }

        Seksjon("Runden") {
            val start = d.start
            Text(
                if (start == null) "Ikke startet" else "Startet ${datoTekst(start).lowercase()}",
                style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp),
            )
            Row(Modifier.padding(horizontal = 16.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = {
                    val for_ = d
                    Lager.start(ctx, idag)
                    if (for_.start != null) visAngre("Ny start fra i dag") {
                        Lager.endre(ctx) { it.copy(start = for_.start, tilgitt = for_.tilgitt, tidligere = for_.tidligere) }
                    }
                }) { Text(if (start == null) "Start i dag" else "Start på nytt i dag") }
                OutlinedButton(onClick = {
                    val for_ = d
                    Lager.start(ctx, idag.plusDays(1))
                    if (for_.start != null) visAngre("Ny start fra i morgen") {
                        Lager.endre(ctx) { it.copy(start = for_.start, tilgitt = for_.tilgitt, tidligere = for_.tidligere) }
                    }
                }) { Text("Fra i morgen") }
            }
            Spacer(Modifier.height(8.dp))
        }

        val valgt by Fargetema.valgt.collectAsStateWithLifecycle()
        val pynt by Fargetema.pynt.collectAsStateWithLifecycle()
        Seksjon("Tema") {
            Tema.entries.forEach { t ->
                Row(
                    Modifier.fillMaxWidth().clickable { Fargetema.sett(ctx, t) }.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RadioButton(selected = t == valgt, onClick = null)
                    Column(Modifier.weight(1f).padding(start = 14.dp)) {
                        Text(t.tekst, style = MaterialTheme.typography.bodyLarge)
                        Text(t.beskrivelse, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Box(Modifier.size(22.dp).clip(CircleShape).background(t.palett.aksent))
                }
            }
            val likt by FellesTema.paa.collectAsStateWithLifecycle()
            Bryter("Samme tema i alle appene", likt) { FellesTema.sett(ctx, it) }
            Bryter("Pynt (skaller, flaggermus)", pynt) { Fargetema.settPynt(ctx, it) }
            if (pynt) Row(Modifier.padding(horizontal = 16.dp, vertical = 6.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                PyntFigur(Figur.SKALLE, 28.dp); PyntFigur(Figur.FLAGGERMUS, 28.dp); PyntFigur(Figur.SPOKELSE, 28.dp); PyntFigur(Figur.HJERTE, 24.dp)
                FlaggermusFlokk(listOf(32, 26, 30))
            }
        }

        PaminnelseSeksjon()

        var ikon by remember { mutableStateOf(AppIkon.valgt(ctx)) }
        Seksjon("App-ikon") {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                AppIkon.Ikon.entries.forEach { i ->
                    val valgtIkon = i == ikon
                    Column(
                        Modifier.weight(1f).clip(RoundedCornerShape(14.dp))
                            .selectable(selected = valgtIkon, role = Role.RadioButton) { AppIkon.velg(ctx, i); ikon = i }
                            .padding(vertical = 6.dp),
                        horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp),
                    ) {
                        Box(
                            Modifier.size(64.dp).clip(RoundedCornerShape(16.dp)).background(colorResource(i.bakgrunn))
                                .then(if (valgtIkon) Modifier.border(3.dp, MaterialTheme.colorScheme.primary, RoundedCornerShape(16.dp)) else Modifier),
                        ) { Image(painterResource(i.forgrunn), null, Modifier.fillMaxSize()) }
                        Text(i.tekst, style = MaterialTheme.typography.labelLarge,
                            color = if (valgtIkon) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
            Text("Ikonet på hjemskjermen byttes med en gang. Noen telefoner bruker et lite øyeblikk på å vise det nye.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
        }

        val apne = LocalClaude.current
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow, onClick = { apne("Profil") }) {
            Row(Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                Icon(Icons.Filled.AutoAwesome, null, tint = MaterialTheme.colorScheme.primary)
                Column(Modifier.weight(1f)) {
                    Text("Claude", style = MaterialTheme.typography.bodyLarge)
                    Text("Si hva du vil endre i appen, så lager Claude en ny versjon. Svarene kommer i chatten.",
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Icon(Icons.Filled.ChevronRight, null)
            }
        }

        KontoKort()

        var visNytt by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
        var visAlle by remember { mutableStateOf(false) }
        Seksjon("Om appen") {
            Bryter("Vis hva som er nytt etter en oppdatering", visNytt) { visNytt = it; Oppdatering.settVisHvaErNytt(ctx, it) }
            TextButton(onClick = { visAlle = true }, modifier = Modifier.padding(horizontal = 8.dp)) { Text("Hva er nytt i 75 Hard") }
            Text(
                "Bildene dine lagres bare på denne telefonen. Avkryssingene lagres i kontoen din, så de følger med til en ny telefon.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 16.dp),
            )
            Text("Versjon ${Oppdatering.versjon(ctx)}", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(16.dp))
        }
        if (visAlle) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { visAlle = false }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun KontoKort() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val synk by Sky.status.collectAsStateWithLifecycle()
    var bytt by remember { mutableStateOf(false) }
    var p1 by remember { mutableStateOf("") }
    var p2 by remember { mutableStateOf("") }
    var melding by remember { mutableStateOf<String?>(null) }
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.primaryContainer) {
        Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(Icons.Outlined.Lock, "Låst til kontoen din")
                Column(Modifier.weight(1f)) {
                    Text("Logget inn med Vaner-kontoen", style = MaterialTheme.typography.labelMedium)
                    Text(okt?.epost ?: "", style = MaterialTheme.typography.titleMedium)
                }
            }
            if (synk.isNotBlank()) Text(synk, style = MaterialTheme.typography.bodySmall)
            if (bytt) {
                PassordFelt(p1, { p1 = it }, "Nytt passord")
                PassordFelt(p2, { p2 = it }, "Skriv det en gang til")
                melding?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(enabled = p1.length >= 8 && p1 == p2, onClick = {
                        scope.launch {
                            val feil = Konto.byttPassord(ctx, p1)
                            melding = feil ?: "Passordet er byttet. Det gjelder også i Vaner."
                            if (feil == null) { bytt = false; p1 = ""; p2 = "" }
                        }
                    }) { Text("Lagre passordet") }
                    TextButton(onClick = { bytt = false; p1 = ""; p2 = "" }) { Text("Avbryt") }
                }
            } else {
                melding?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedButton(onClick = { bytt = true; melding = null }) { Text("Bytt passord") }
                    // Logg ut (skisse 1, valg A): valgboks bare når noe ikke er sendt til kontoen.
                    val loggUt = no.sparhell.felles.rememberLoggUt()
                    OutlinedButton(onClick = loggUt) { Text("Logg ut") }
                }
            }
        }
    }
}

@Composable
private fun Seksjon(tittel: String, innhold: @Composable ColumnScope.() -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
            Text(tittel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
            innhold()
        }
    }
}

@Composable
private fun Stepper(tekst: String, verdi: String, minus: () -> Unit, pluss: () -> Unit) {
    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(tekst, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        IconButton(onClick = minus) { Icon(Icons.Filled.Remove, "Mindre $tekst".lowercase()) }
        Text(verdi, style = MaterialTheme.typography.titleMedium, modifier = Modifier.widthIn(min = 56.dp))
        IconButton(onClick = pluss) { Icon(Icons.Filled.Add, "Mer $tekst".lowercase()) }
    }
}

@Composable
private fun Bryter(tekst: String, pa: Boolean, onEndre: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().toggleable(value = pa, role = Role.Switch, onValueChange = onEndre).padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(tekst, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Switch(checked = pa, onCheckedChange = null)
    }
}

/** Hvilket kosthold hun følger: fritekst som lagres mens hun skriver. */
@Composable
private fun KostholdFelt(navn: String, lagre: (String) -> Unit) {
    // Ikke rememberSaveable: teksten er alt lagret, og en gammel husket tekst skrev over en nyere verdi fra kontoen (22.12.2026).
    var tekst by remember { mutableStateOf(navn) }
    // Lagres når hun tar en pause i skrivingen, og når feltet forsvinner – ikke hele fila per tastetrykk (gk 21.12.2026).
    var endret by remember { mutableStateOf(false) }
    // Alltid de nyeste reglene: onDispose brukte reglene fra da Profil ble åpnet, så vann, økter og sider hun hadde endret i mellomtiden, gikk tilbake.
    val lagreNaa by rememberUpdatedState(lagre)
    LaunchedEffect(navn) { if (!endret && tekst.trim() != navn) tekst = navn } // endret på en annen telefon
    LaunchedEffect(tekst) { kotlinx.coroutines.delay(400); if (endret) { lagreNaa(tekst.trim()); endret = false } }
    DisposableEffect(Unit) { onDispose { if (endret) lagreNaa(tekst.trim()) } }
    OutlinedTextField(
        value = tekst, onValueChange = { tekst = it; endret = true }, singleLine = true,
        label = { Text("Hvilket kosthold følger du?") }, placeholder = { Text("for eksempel lavkarbo") },
        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp).testTag("kostholdFelt"),
    )
}

/** Daglig varsel som minner henne på å fylle inn dagen: av/på og klokkeslett. */
@Composable
private fun PaminnelseSeksjon() {
    val ctx = LocalContext.current.applicationContext
    var pa by remember { mutableStateOf(Paminnelse.pa(ctx)) }
    var minutt by remember { mutableStateOf(Paminnelse.minutt(ctx)) }
    var velg by remember { mutableStateOf(false) }
    val tillatelse = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission(),
    ) { }
    fun bedOmTillatelse() {
        if (android.os.Build.VERSION.SDK_INT >= 33 &&
            androidx.core.content.ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) tillatelse.launch(android.Manifest.permission.POST_NOTIFICATIONS)
    }
    Seksjon("Daglig påminnelse") {
        Bryter("Minn meg på å fylle inn dagen", pa) {
            pa = it; Paminnelse.sett(ctx, it, minutt); if (it) bedOmTillatelse()
        }
        if (pa) {
            Row(
                Modifier.fillMaxWidth().clickable { velg = true }.padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text("Klokkeslett", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                Text(Paminnelse.tekst(minutt), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary)
            }
        }
        Text("Du får et varsel hver dag som spør hva du har gjennomført. Har du fullført dagen, uteblir det.",
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 4.dp))
    }
    if (velg) {
        val st = rememberTimePickerState(minutt / 60, minutt % 60, is24Hour = true)
        AlertDialog(
            onDismissRequest = { velg = false },
            title = { Text("Klokkeslett for påminnelsen") },
            text = { TimePicker(state = st) },
            confirmButton = { TextButton(onClick = {
                minutt = st.hour * 60 + st.minute; Paminnelse.sett(ctx, pa, minutt); velg = false
            }) { Text("Lagre") } },
            dismissButton = { TextButton(onClick = { velg = false }) { Text("Avbryt") } },
        )
    }
}
