@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e5

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import no.sparhell.felles.ClaudeKnapp
import no.sparhell.felles.LocalPalett

/** Forsiden: alle plantene, den som trenger vann først øverst. */
@Composable
fun PlanteListe(d: Data, idag: LocalDate, snackbar: SnackbarHostState, onInnstillinger: () -> Unit, onPlante: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val planter = d.sortert(idag)
    Scaffold(
        containerColor = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.app_navn)) },
                actions = {
                    ClaudeKnapp("Plantene")
                    IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, scrolledContainerColor = Color.Transparent),
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(onClick = { onPlante(nyId()) }, icon = { Icon(Icons.Filled.Add, "Ny plante") }, text = { Text("Ny plante") } /* knappen leser ikke opp teksten selv */,
                containerColor = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary)
        },
    ) { innrykk ->
        if (planter.isEmpty()) {
            Column(Modifier.padding(innrykk).fillMaxSize().padding(32.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                Text("Ingen planter ennå", style = MaterialTheme.typography.titleMedium)
                Spacer(Modifier.height(8.dp))
                Text("Trykk på «Ny plante» for å legge inn den første, med hvor mange dager det skal gå mellom hver vanning.",
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else LazyColumn(
            Modifier.padding(innrykk).fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(planter, key = { it.id }) { p ->
                val trenger = p.trengerVann(idag)
                Surface(onClick = { onPlante(p.id) }, shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp, top = 12.dp, bottom = 12.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text(p.visNavn, style = MaterialTheme.typography.titleMedium)
                            Text(vannTekst(p, idag), style = MaterialTheme.typography.bodyMedium,
                                color = if (trenger) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
                            Text("Hver ${dagerTekst(p.dagerMellom)}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        if (trenger) Button(onClick = { Handling.vannet(ctx, p.id, idag) }) { Text("Vannet nå") }
                        else OutlinedButton(onClick = { Handling.vannet(ctx, p.id, idag) }) { Text("Vannet nå") }
                    }
                }
            }
        }
    }
}

fun dagerTekst(n: Int) = if (n == 1) "dag" else "$n. dag"

/** Legg inn eller endre en plante. Egen side, ikke en boks, så tastaturet ikke dekker feltene. */
@Composable
fun PlanteSkjerm(d: Data, id: String, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val finnes = d.plante(id)
    var navn by rememberSaveable(id) { mutableStateOf(finnes?.navn ?: "") }
    var dager by rememberSaveable(id) { mutableStateOf((finnes?.dagerMellom ?: 7).toString()) }
    val antall = dager.toIntOrNull()?.takeIf { it in 1..365 }
    Scaffold(containerColor = Color.Transparent, topBar = {
        TopAppBar(title = { Text(if (finnes == null) "Ny plante" else "Plante") },
            navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent))
    }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            OutlinedTextField(navn, { navn = it }, label = { Text("Navn") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(dager, { dager = it.filter(Char::isDigit).take(3) }, label = { Text("Dager mellom hver vanning") }, singleLine = true,
                keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = KeyboardType.Number), isError = antall == null,
                supportingText = { if (antall == null) Text("Skriv et tall mellom 1 og 365") }, modifier = Modifier.fillMaxWidth())
            Button(enabled = navn.isNotBlank() && antall != null, onClick = { Handling.lagre(ctx, id, navn, antall!!); onTilbake() }, modifier = Modifier.fillMaxWidth()) { Text("Lagre") }
            if (finnes != null) TextButton(onClick = { Handling.slett(ctx, id); onTilbake() }) { Text("Slett planten") }
        }
    }
}

/** Velg klokkeslettet for varselet. */
@Composable
fun KlokkeSkjerm(onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val m = VarselValg.minutt(ctx)
    val tilstand = rememberTimePickerState(initialHour = m / 60, initialMinute = m % 60, is24Hour = true)
    Scaffold(containerColor = Color.Transparent, topBar = {
        TopAppBar(title = { Text("Klokkeslett for varsel") },
            navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent))
    }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(16.dp)) {
            TimePicker(tilstand)
            Button(onClick = { VarselValg.settMinutt(ctx, tilstand.hour * 60 + tilstand.minute); onTilbake() }, modifier = Modifier.fillMaxWidth()) { Text("Lagre klokkeslettet") }
        }
    }
}
