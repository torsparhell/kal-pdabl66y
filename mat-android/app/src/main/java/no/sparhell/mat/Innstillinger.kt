@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.mat

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.HvaErNyttArk
import no.sparhell.felles.Konto
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Tema

@Composable
private fun Ramme(tittel: String, onTilbake: () -> Unit, innhold: @Composable ColumnScope.() -> Unit) = Scaffold(containerColor = Color.Transparent, topBar = { Topp(tittel, onTilbake) }) { innrykk ->
    Column(Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 90.dp), content = innhold)
}

@Composable
private fun Rad(tittel: String, under: String?, onClick: () -> Unit) = ListItem(headlineContent = { Text(tittel) }, supportingContent = under?.let { { Text(it) } },
    trailingContent = { Icon(Icons.Outlined.ChevronRight, null) }, modifier = Modifier.clickable(onClick = onClick), colors = ListItemDefaults.colors(containerColor = Color.Transparent))

/** Alle innstillingene ligger her (aldri i Android-innstillingene). */
@Composable
fun InnstillingerSkjerm(d: Data, onTilbake: () -> Unit, onNaering: () -> Unit, onTema: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val tema by Fargetema.valgt.collectAsStateWithLifecycle()
    val lenker = LocalUriHandler.current
    var nytt by remember { mutableStateOf(false) }
    var klokke by remember { mutableStateOf(false) }
    Ramme("Innstillinger", onTilbake) {
        Gruppe {
            Rad("Næring og mål", d.inn.vises().joinToString(", ") { it.naering.tekst.lowercase() }.replaceFirstChar { it.uppercase() }.ifBlank { "Velg hva du vil se" }, onNaering)
            Rad("Tema og ikon", tema.tekst, onTema)
        }
        Overskrift("Påminnelse")
        Gruppe {
            val kl = d.inn.paminnelse
            fun sett(m: Int?) { Handling.innstillinger(ctx) { it.copy(paminnelse = m) }; if (m != null) Paminnelse.planlegg(ctx, m) else Paminnelse.stopp(ctx) }
            Bryter("Minn meg på å logge", if (kl == null) "Av. Velg klokkeslett selv." else "Ett varsel hvis du ikke har logget noe den dagen.", kl != null) { pa -> if (pa) klokke = true else sett(null) }
            if (kl != null) Rad("Klokkeslett", "%02d:%02d".format(kl / 60, kl % 60)) { klokke = true }
            if (klokke) {
                val t = rememberTimePickerState((kl ?: (19 * 60)) / 60, (kl ?: 0) % 60, true)
                AlertDialog(onDismissRequest = { klokke = false }, text = { TimeInput(t) },
                    confirmButton = { TextButton(onClick = { sett(t.hour * 60 + t.minute); klokke = false }) { Text("Slå på påminnelsen") } },
                    dismissButton = { TextButton(onClick = { klokke = false }) { Text("Avbryt") } })
            }
        }
        Overskrift("De andre appene dine")
        Gruppe {
            Bryter("Koble til Symptomer", "Mat og plager vises sammen i Mønstre. Alt regnes ut på telefonen.", d.inn.symptomerPa) { pa ->
                Handling.innstillinger(ctx) { it.copy(symptomerPa = pa) }
                scope.launch { Kilder.hent(ctx, tving = true) }
            }
            val kosthold by Kilder.kosthold.collectAsStateWithLifecycle()
            kosthold?.let { ListItem(headlineContent = { Text(it) }, supportingContent = { Text("Kostholdet du har skrevet i 75 Hard") }, colors = ListItemDefaults.colors(containerColor = Color.Transparent)) }
        }
        Overskrift("Hva er nytt")
        Gruppe {
            Rad("Hva er nytt i Mat", "Versjon ${Oppdatering.versjon(ctx)}") { nytt = true }
            var vis by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
            Bryter("Vis hva som er nytt etter en oppdatering", null, vis) { vis = it; Oppdatering.settVisHvaErNytt(ctx, it) }
        }
        Overskrift("Hvor tallene kommer fra")
        Gruppe { Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("Norske tall først. Er noe et anslag fra Claude, står det på varen.")
            TextButton(contentPadding = PaddingValues(0.dp), onClick = { lenker.openUri("https://www.matvaretabellen.no") }) { Text("Matvaretabellen 2026. Mattilsynet (CC BY 4.0)") }
            TextButton(contentPadding = PaddingValues(0.dp), onClick = { lenker.openUri("https://no.openfoodfacts.org") }) { Text("© Open Food Facts contributors (ODbL)") }
            TextButton(contentPadding = PaddingValues(0.dp), onClick = { lenker.openUri("https://kassal.app") }) { Text("Kassalapp") }
        } }
        Overskrift("Konto")
        Gruppe { Column(Modifier.padding(16.dp)) {
            Text("Innlogget som ${okt?.epost ?: ""}", style = MaterialTheme.typography.bodyLarge)
            Text("Samme konto som de andre appene dine. Andre kan ikke lese det du logger. Bildene ligger bare på telefonen.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            val loggUt = no.sparhell.felles.rememberLoggUt()
            TextButton(onClick = loggUt) { Text("Logg ut") }
            SlettAltKnapp()
        } }
    }
    if (nytt) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { nytt = false }
}

@Composable
private fun SlettAltKnapp() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var spor by remember { mutableStateOf(false) }
    var sletter by remember { mutableStateOf(false) }
    TextButton(onClick = { spor = true }) { Text("Slett alle dataene mine") }
    if (spor) AlertDialog(
        onDismissRequest = { if (!sletter) spor = false },
        text = { Text("Alt du har logget i Mat slettes fra telefonen og kontoen, også bildene. Det kan ikke angres. De andre appene dine berøres ikke.") },
        confirmButton = { TextButton(enabled = !sletter, onClick = { sletter = true; scope.launch {
            val ok = Sky.slettAlt(ctx); sletter = false; spor = false
            if (ok) { Paminnelse.stopp(ctx); Kladd.lagre(ctx, "") }
            else no.sparhell.felles.FeilBanner.vis(ctx, "Kontoen", "slett", "Dataene ble ikke slettet. Prøv igjen når du er på nett.", "SlettAlt")
        } }) { Text("Slett alt i Mat") } },
        dismissButton = { TextButton(enabled = !sletter, onClick = { spor = false }) { Text("Avbryt") } },
    )
}

/** Hva hun vil se, og målene hun selv velger. Appen foreslår aldri et tall. */
@Composable
fun NaeringSkjerm(d: Data, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var skriv by remember { mutableStateOf<Naering?>(null) }
    val synlige = d.inn.mal.filter { d.inn.visKalorier || it.naering != Naering.KCAL }
    Ramme("Næring og mål", onTilbake) {
        Gruppe {
            if (synlige.isEmpty()) Text("Ingen næring vises. Legg til det du vil følge med på under.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            synlige.forEachIndexed { i, m ->
                if (i > 0) HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = LocalPalett.current.linje)
                val n = m.naering
                Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(n.tekst, style = MaterialTheme.typography.bodyLarge)
                        Text(if (m.tall == null) "Uten mål" else m.retning.tekst, style = MaterialTheme.typography.bodySmall, color = LocalPalett.current.aksent2,
                            modifier = if (m.tall == null) Modifier else Modifier.clip(RoundedCornerShape(6.dp)).clickable(onClickLabel = "Bytt mellom minst, helst under og omtrent") {
                                Handling.innstillinger(ctx) { x -> x.copy(mal = x.mal.map { if (it.naering == n) it.copy(retning = Retning.entries[(it.retning.ordinal + 1) % 3]) else it }) }
                            }.padding(vertical = 4.dp))
                    }
                    Teller(m.tall?.let { "${tall(it)} ${n.enhet}" } ?: "Velg", n.tekst.lowercase(), { Handling.justerMal(ctx, n, false) }, { Handling.justerMal(ctx, n, true) }) { skriv = n }
                    IconButton(onClick = { Handling.fjernMal(ctx, n) }) { Icon(Icons.Outlined.Close, "Fjern ${n.tekst.lowercase()}", Modifier.size(20.dp)) }
                }
            }
        }
        val flere = Naering.entries.filter { n -> n != Naering.KCAL && d.inn.mal.none { it.naering == n } } + if (d.inn.visKalorier && d.inn.mal.none { it.naering == Naering.KCAL }) listOf(Naering.KCAL) else emptyList()
        if (flere.isNotEmpty()) {
            Overskrift("Legg til")
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) { flere.forEach { n -> AssistChip(onClick = { Handling.leggTilMal(ctx, n) }, label = { Text(n.tekst) }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) }) } }
        }
        Text("Målene er dine egne, og du kan la være å ha noen. Er du usikker på hva som passer deg, kan legen eller en klinisk ernæringsfysiolog hjelpe.",
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(vertical = 14.dp))
        Gruppe { Bryter("Vis kalorier", "Skjult til du slår det på.", d.inn.visKalorier) { pa -> Handling.innstillinger(ctx) { it.copy(visKalorier = pa) } } }
        Text("Sukker er alt sukker i maten, også det som er i frukt og melk, fordi pakkene bare oppgir det.", style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 14.dp))
    }
    skriv?.let { n ->
        var t by remember(n) { mutableStateOf(d.inn.mal.firstOrNull { it.naering == n }?.tall?.let(::tall) ?: "") }
        val x = t.replace(',', '.').toDoubleOrNull()?.takeIf { it > 0 && it < 10000 }
        AlertDialog(onDismissRequest = { skriv = null },
            text = { OutlinedTextField(t, { t = it.take(6) }, label = { Text("${n.tekst} per dag, ${n.enhet}") }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)) },
            confirmButton = { TextButton(enabled = x != null, onClick = { Handling.settMal(ctx, n) { x }; skriv = null }) { Text("Lagre målet") } },
            dismissButton = { Row { TextButton(onClick = { Handling.settMal(ctx, n) { null }; skriv = null }) { Text("Uten mål") }; TextButton(onClick = { skriv = null }) { Text("Avbryt") } } })
    }
}

@Composable
fun TemaSkjerm(onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val valgt by Fargetema.valgt.collectAsStateWithLifecycle()
    val pynt by Fargetema.pynt.collectAsStateWithLifecycle()
    val felles by FellesTema.paa.collectAsStateWithLifecycle()
    val p = LocalPalett.current
    Ramme("Tema og ikon", onTilbake) {
        Gruppe { Bryter("Samme tema i alle appene", "Bytter du her, følger de andre etter når de er oppdatert.", felles) { FellesTema.sett(ctx, it) } }
        Overskrift("Tema")
        Gruppe { Column(Modifier.padding(10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Tema.entries.chunked(3).forEach { rad -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                rad.forEach { t ->
                    Column(Modifier.weight(1f).clip(RoundedCornerShape(12.dp)).clickable { Fargetema.sett(ctx, t) }.padding(4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Row(Modifier.fillMaxWidth().height(36.dp).clip(RoundedCornerShape(10.dp)).border(if (t == valgt) 3.dp else 1.dp, if (t == valgt) p.aksent2 else p.linje, RoundedCornerShape(10.dp))) {
                            Box(Modifier.weight(1f).fillMaxHeight().background(t.palett.aksent)); Box(Modifier.weight(2f).fillMaxHeight().background(t.palett.kort))
                        }
                        Text(t.tekst, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 4.dp))
                    }
                }
                repeat(3 - rad.size) { Spacer(Modifier.weight(1f)) }
            } }
        } }
        Gruppe(Modifier.padding(top = 10.dp)) { Bryter("Pynt", "Flaggermus, skaller og hjerter.", pynt) { Fargetema.settPynt(ctx, it) } }
        Overskrift("App-ikon")
        Gruppe {
            var ikon by remember { mutableStateOf(AppIkon.valgt(ctx)) }
            Row(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                Ikon.entries.forEach { i ->
                    Column(Modifier.weight(1f).clip(RoundedCornerShape(16.dp)).clickable { AppIkon.velg(ctx, i); ikon = i }.padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                        Box(Modifier.size(68.dp).clip(RoundedCornerShape(18.dp)).background(Color(i.bakgrunn)).border(if (ikon == i) 3.dp else 1.dp, if (ikon == i) p.aksent2 else p.linje, RoundedCornerShape(18.dp)), contentAlignment = Alignment.Center) {
                            Image(painterResource(i.forgrunn), i.tekst, Modifier.fillMaxSize().graphicsLayer(scaleX = 1.35f, scaleY = 1.35f))
                        }
                        Text(i.tekst, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 6.dp))
                    }
                }
            }
            Text("Ikonet byttes på startskjermen etter noen sekunder. Det gjelder bare denne telefonen.", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 14.dp))
        }
    }
}
