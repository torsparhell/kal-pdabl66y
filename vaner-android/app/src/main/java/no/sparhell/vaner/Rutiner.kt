@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import java.time.LocalTime
import java.time.format.DateTimeFormatter

/** Ny eller rediger rutine: navn, klokkeslett, påminnelse og hvilke vaner som er med. */
@Composable
fun RutineSkjerm(
    d: Data, eksisterende: Rutine?, onAvbryt: () -> Unit, onLagre: (Rutine) -> Unit, onSlett: (String) -> Unit,
    onNyVane: (Vane) -> Unit,
) {
    val ctx = LocalContext.current
    val nyId = rememberSaveable { java.util.UUID.randomUUID().toString() } // samme id ved dobbelttrykk på Lagre
    val start = eksisterende ?: Rutine(id = nyId, navn = "")
    // Halvferdig fra sist (Kladd.kt). Feltene starter der hun slapp.
    val kladdNokkel = "rutine:${eksisterende?.id ?: ""}"
    val grunn = remember(eksisterende) { eksisterende?.let { Lager.tilJson(Data(rutiner = listOf(it))).toString() } ?: "" }
    val kladd = remember { Kladd.data(Kladd.les(ctx, kladdNokkel, grunn))?.rutiner?.firstOrNull() }
    val fra = kladd ?: start
    var navn by rememberSaveable { mutableStateOf(fra.navn) }
    var tid by rememberSaveable { mutableStateOf(fra.tid) }
    var paminnelse by rememberSaveable { mutableStateOf(fra.paminnelse) }
    var valgte by rememberSaveable { mutableStateOf(fra.vaner.filter { id -> d.vaner.any { it.id == id } }) }
    var visTid by remember { mutableStateOf(false) }
    var bekreftSlett by remember { mutableStateOf(false) }
    var nyVane by rememberSaveable { mutableStateOf(false) }

    val tillatelse = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    val kanLagre = navn.isNotBlank()
    val skjema = start.copy(navn = navn.trim(), tid = tid, paminnelse = paminnelse, vaner = valgte)
    var forkastet by remember { mutableStateOf(false) }
    val foerst = remember { skjema }
    LaunchedEffect(skjema) { if (!forkastet && (kladd != null || skjema != foerst)) Kladd.lagre(ctx, kladdNokkel, grunn, Data(rutiner = listOf(skjema))) }

    // «Ny vane i rutinen» (03.12.2026): lager vanen her og krysser den av i rutinen, uten å miste det som er skrevet inn.
    if (nyVane) {
        androidx.activity.compose.BackHandler { nyVane = false }
        RedigerSkjerm(
            eksisterende = null,
            onAvbryt = { nyVane = false },
            onLagre = { v -> onNyVane(v); valgte = valgte + v.id; nyVane = false },
            kladdNokkel = "vane:rutine",
        )
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(if (eksisterende == null) "Ny rutine" else "Rediger rutine") },
                navigationIcon = { IconButton(onClick = { forkastet = true; Kladd.kast(ctx, kladdNokkel); onAvbryt() }) { Icon(Icons.Filled.Close, "Avbryt") } },
                actions = {
                    ClaudeIkon(if (eksisterende == null) "Ny rutine" else "Rediger rutine")
                    Button(
                        enabled = kanLagre,
                        onClick = {
                            if (paminnelse && Build.VERSION.SDK_INT >= 33 &&
                                ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                            ) tillatelse.launch(Manifest.permission.POST_NOTIFICATIONS)
                            forkastet = true; Kladd.kast(ctx, kladdNokkel)
                            onLagre(skjema)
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
                value = navn, onValueChange = { navn = it }, label = { Text("Navn på rutinen") },
                placeholder = { Text("f.eks. Morgenrutine") },
                singleLine = true, modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )

            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Column {
                    Row(
                        Modifier.fillMaxWidth().clickable(onClickLabel = "Endre klokkeslett") { visTid = true }
                            .padding(horizontal = 16.dp, vertical = 14.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text("Klokkeslett", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                        Text(tid.format(DateTimeFormatter.ofPattern("HH:mm")), style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary)
                    }
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = MaterialTheme.colorScheme.outlineVariant)
                    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Påminnelse", style = MaterialTheme.typography.bodyLarge)
                            Text(
                                if (paminnelse) "Én påminnelse for hele rutinen · bare hvis noe ikke er gjort" else "Av",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Switch(checked = paminnelse, onCheckedChange = { paminnelse = it })
                    }
                }
            }

            val sum = d.vaner.filter { it.id in valgte }.sumMinutter()
            Text(
                "Vaner i rutinen" + if (sum > 0) " · ${varighetTekst(sum)}" else "",
                style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
            if (d.vaner.isEmpty()) {
                Text("Du har ingen vaner ennå. Lag den første rett her.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            val iRutinen = valgte.mapNotNull { id -> d.vaner.firstOrNull { it.id == id } }
            if (iRutinen.isEmpty() && d.vaner.isNotEmpty()) {
                Text("Ingen vaner er med ennå. Kryss av vaner under.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                iRutinen.forEachIndexed { i, v ->
                    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                        Row(
                            Modifier.fillMaxWidth().padding(start = 12.dp, end = 4.dp, top = 4.dp, bottom = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            IkonFlis(v)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(v.navn, style = MaterialTheme.typography.bodyLarge)
                                Text(
                                    "${frekvensTekst(v)} · ${v.tid.tekst.lowercase()}" + if (v.minutter > 0) " · ${varighetTekst(v.minutter)}" else "",
                                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            IconButton(enabled = i > 0, onClick = { valgte = flytt(valgte, v.id, -1) }) {
                                Icon(Icons.Filled.KeyboardArrowUp, "Flytt ${v.navn} opp")
                            }
                            IconButton(enabled = i < iRutinen.size - 1, onClick = { valgte = flytt(valgte, v.id, 1) }) {
                                Icon(Icons.Filled.KeyboardArrowDown, "Flytt ${v.navn} ned")
                            }
                            IconButton(onClick = { valgte = valgte - v.id }) { Icon(Icons.Filled.Close, "Ta ${v.navn} ut av rutinen") }
                        }
                    }
                }
            }

            val andre = d.vaner.filter { it.id !in valgte }
            if (andre.isNotEmpty()) {
                Text("Andre vaner (trykk for å legge i rutinen)", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    andre.forEach { v ->
                        val annen = d.rutineFor(v.id)?.takeIf { it.id != start.id }
                        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                            Row(
                                Modifier.fillMaxWidth().clickable { valgte = valgte + v.id }
                                    .padding(start = 12.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                IkonFlis(v)
                                Spacer(Modifier.width(14.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(v.navn, style = MaterialTheme.typography.bodyLarge)
                                    Text(
                                        if (annen != null) "Er i ${annen.navn} (flyttes hit hvis du legger den til)"
                                        else "${frekvensTekst(v)} · ${v.tid.tekst.lowercase()}" + if (v.minutter > 0) " · ${varighetTekst(v.minutter)}" else "",
                                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                                Checkbox(checked = false, onCheckedChange = { valgte = valgte + v.id })
                            }
                        }
                    }
                }
            }

            TextButton(onClick = { nyVane = true }) {
                Icon(Icons.Filled.Add, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Ny vane i rutinen")
            }

            if (eksisterende != null) {
                TextButton(
                    onClick = { bekreftSlett = true },
                    colors = ButtonDefaults.textButtonColors(contentColor = MaterialTheme.colorScheme.error),
                    modifier = Modifier.align(Alignment.CenterHorizontally),
                ) { Text("Slett rutinen") }
            }
            Spacer(Modifier.height(24.dp))
        }
    }

    if (visTid) {
        val state = rememberTimePickerState(tid.hour, tid.minute, is24Hour = true)
        AlertDialog(
            onDismissRequest = { visTid = false },
            confirmButton = { TextButton(onClick = { tid = LocalTime.of(state.hour, state.minute); visTid = false }) { Text("OK") } },
            dismissButton = { TextButton(onClick = { visTid = false }) { Text("Avbryt") } },
            text = { TimePicker(state = state) },
        )
    }

    if (bekreftSlett && eksisterende != null) {
        AlertDialog(
            onDismissRequest = { bekreftSlett = false },
            title = { Text("Slette ${eksisterende.navn}?") },
            text = { Text("Vanene blir ikke slettet. De vises som før på I dag-skjermen.") },
            confirmButton = { TextButton(onClick = { bekreftSlett = false; forkastet = true; Kladd.kast(ctx, kladdNokkel); onSlett(eksisterende.id) }) { Text("Slett") } },
            dismissButton = { TextButton(onClick = { bekreftSlett = false }) { Text("Avbryt") } },
        )
    }
}

/** Flytter en vane ett hakk opp (-1) eller ned (+1) i rekkefølgen. */
fun flytt(ider: List<String>, id: String, steg: Int): List<String> {
    val i = ider.indexOf(id)
    val j = i + steg
    if (i < 0 || j !in ider.indices) return ider
    return ider.toMutableList().also { java.util.Collections.swap(it, i, j) }
}
