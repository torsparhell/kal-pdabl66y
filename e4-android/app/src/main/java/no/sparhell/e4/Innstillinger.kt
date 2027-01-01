@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e4

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.AppInfo
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.HvaErNyttArk
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Tema
import kotlinx.coroutines.launch

@Composable
private fun Overskrift(tekst: String) = Box(Modifier.padding(top = 18.dp, bottom = 6.dp)) {
    LesTekst(tekst, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
}

@Composable
private fun Gruppe(innhold: @Composable ColumnScope.() -> Unit) =
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) { Column(Modifier.fillMaxWidth(), content = innhold) }

@Composable
private fun Bryter(tittel: String, under: String?, pa: Boolean, onEndre: (Boolean) -> Unit) = ListItem(
    headlineContent = { Text(tittel) }, supportingContent = under?.let { { Text(it) } },
    trailingContent = { Switch(checked = pa, onCheckedChange = onEndre) },
    modifier = Modifier.clickable { onEndre(!pa) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent),
)

/** Alle innstillingene ligger her (aldri i Android-innstillingene). */
@Composable
fun InnstillingerSkjerm(onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val tema by Fargetema.valgt.collectAsStateWithLifecycle()
    val pynt by Fargetema.pynt.collectAsStateWithLifecycle()
    val felles by FellesTema.paa.collectAsStateWithLifecycle()
    var nytt by remember { mutableStateOf(false) }
    var vis by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
    Scaffold(containerColor = Color.Transparent, topBar = {
        TopAppBar(title = { LesTekst("Innstillinger", style = MaterialTheme.typography.titleLarge) }, navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent))
    }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 40.dp)) {
            Overskrift("Tema")
            Gruppe {
                Bryter("Samme tema i alle appene", "Bytter du her, følger de andre etter når de er oppdatert.", felles) { FellesTema.sett(ctx, it) }
                Tema.entries.forEach { t ->
                    ListItem(headlineContent = { Text(t.tekst) }, supportingContent = { Text(t.beskrivelse) }, leadingContent = { RadioButton(selected = t == tema, onClick = { Fargetema.sett(ctx, t) }) },
                        modifier = Modifier.clickable { Fargetema.sett(ctx, t) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent))
                }
                Bryter("Pynt", "Flaggermus, skaller og hjerter.", pynt) { Fargetema.settPynt(ctx, it) }
            }
            Overskrift("Hva er nytt")
            Gruppe {
                ListItem(headlineContent = { Text("Hva er nytt i ${AppInfo.navn}") }, supportingContent = { Text("Versjon ${Oppdatering.versjon(ctx)}") },
                    modifier = Modifier.clickable { nytt = true }, colors = ListItemDefaults.colors(containerColor = Color.Transparent))
                Bryter("Vis hva som er nytt etter en oppdatering", null, vis) { vis = it; Oppdatering.settVisHvaErNytt(ctx, it) }
            }
            Overskrift("Konto")
            Gruppe {
                Column(Modifier.padding(16.dp)) {
                    Text("Innlogget som ${okt?.epost ?: ""}", style = MaterialTheme.typography.bodyLarge)
                    Text("Samme konto som de andre appene dine. Andre kan ikke lese det du legger inn.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    val loggUt = no.sparhell.felles.rememberLoggUt()
                    TextButton(onClick = loggUt) { Text("Logg ut") }
                    SlettAltKnapp()
                }
            }
        }
    }
    if (nytt) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { nytt = false }
}

/** Boksen sier hele handlingen, for denne kan ikke angres: kopien i kontoen slettes også. */
@Composable
private fun SlettAltKnapp() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var spor by remember { mutableStateOf(false) }
    var sletter by remember { mutableStateOf(false) }
    TextButton(onClick = { spor = true }) { Text("Slett alle dataene mine") }
    if (spor) AlertDialog(
        onDismissRequest = { if (!sletter) spor = false },
        text = { Text("Alle beløp, kategorier og rammer i ${AppInfo.navn} slettes fra telefonen og kontoen. Det kan ikke angres. De andre appene dine berøres ikke.") },
        confirmButton = {
            TextButton(enabled = !sletter, onClick = {
                sletter = true
                scope.launch {
                    val ok = Sky.slettAlt(ctx)
                    sletter = false; spor = false
                    if (!ok) no.sparhell.felles.FeilBanner.vis(ctx, "Kontoen", "slett", "Dataene ble ikke slettet. Prøv igjen når du er på nett.", "SlettAlt")
                }
            }) { Text("Slett alt i ${AppInfo.navn}") }
        },
        dismissButton = { TextButton(enabled = !sletter, onClick = { spor = false }) { Text("Avbryt") } },
    )
}
