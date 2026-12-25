@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import java.time.DayOfWeek
import java.time.LocalTime
import java.time.format.DateTimeFormatter

@Composable
fun RedigerSkjerm(
    eksisterende: Vane?, onAvbryt: () -> Unit, onLagre: (Vane) -> Unit,
    rutine: Rutine? = null, onTaUtAvRutine: (String) -> Unit = {}, kladdNokkel: String = "vane:${eksisterende?.id ?: ""}",
) {
    val ctx = LocalContext.current
    val nyId = rememberSaveable { java.util.UUID.randomUUID().toString() } // samme id ved dobbelttrykk på Lagre
    val start = eksisterende ?: Vane(id = nyId, navn = "")
    // Halvferdig fra sist (Kladd.kt). Feltene starter der hun slapp.
    val grunn = remember(eksisterende) { eksisterende?.let { Lager.tilJson(Data(vaner = listOf(it))).toString() } ?: "" }
    val kladd = remember { Kladd.data(Kladd.les(ctx, kladdNokkel, grunn))?.vaner?.firstOrNull() }
    val fra = kladd ?: start
    var navn by rememberSaveable { mutableStateOf(fra.navn) }
    var ikonNavn by rememberSaveable { mutableStateOf(fra.ikon) }
    var farge by rememberSaveable { mutableStateOf(fra.farge) }
    var frekvens by rememberSaveable { mutableStateOf(fra.frekvens) }
    var dager by rememberSaveable { mutableStateOf(fra.dager) }
    var perUke by rememberSaveable { mutableStateOf(fra.perUke) }
    var tid by rememberSaveable { mutableStateOf(fra.tid) }
    var type by rememberSaveable { mutableStateOf(fra.type) }
    var maal by rememberSaveable { mutableStateOf(if (fra.type == Type.TELL && fra.maal > 0) fra.maal else 8) }
    var harMaal by rememberSaveable { mutableStateOf(!fra.utenMaal) }
    var enhet by rememberSaveable { mutableStateOf(fra.enhet.ifBlank { "glass" }) }
    var maalTekst by rememberSaveable { mutableStateOf(fra.maalTekst) }
    var paminnelse by rememberSaveable { mutableStateOf(fra.paminnelse) }
    var hvorfor by rememberSaveable { mutableStateOf(fra.hvorfor) }
    var minutter by rememberSaveable { mutableStateOf(if (fra.minutter > 0) fra.minutter.toString() else "") }
    var visTid by remember { mutableStateOf(false) }
    var alleIkoner by remember { mutableStateOf(false) }

    val tillatelse = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }
    fun slaPaPaminnelse() {
        if (paminnelse == null) paminnelse = when (tid) {
            Tid.MORGEN -> LocalTime.of(8, 0); Tid.DAG -> LocalTime.of(12, 0)
            Tid.KVELD -> LocalTime.of(19, 0); Tid.NAAR -> LocalTime.of(18, 0)
        }
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(ctx, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) tillatelse.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    val skjema = start.copy(
            navn = navn.trim(), ikon = ikonNavn, farge = farge, frekvens = frekvens,
            dager = dager, perUke = perUke, tid = tid, type = type,
            maal = if (type == Type.TELL) (if (harMaal) maal else 0) else 1,
            enhet = if (type == Type.TELL) enhet.trim() else "",
            maalTekst = if (type == Type.KRYSS) maalTekst.trim() else "",
            paminnelse = paminnelse, hvorfor = hvorfor.trim(),
            minutter = minutter.toIntOrNull()?.coerceIn(0, 1440) ?: 0,
    )
    var forkastet by remember { mutableStateOf(false) }
    val foerst = remember { skjema }
    LaunchedEffect(skjema) { if (!forkastet && (kladd != null || skjema != foerst)) Kladd.lagre(ctx, kladdNokkel, grunn, Data(vaner = listOf(skjema))) }

    val kanLagre = navn.isNotBlank() && (frekvens != Frekvens.DAGER || dager.isNotEmpty())

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(if (eksisterende == null) "Ny vane" else "Rediger vane") },
                navigationIcon = { IconButton(onClick = { forkastet = true; Kladd.kast(ctx, kladdNokkel); onAvbryt() }) { Icon(Icons.Filled.Close, "Avbryt") } },
                actions = {
                    ClaudeIkon(if (eksisterende == null) "Ny vane" else "Rediger vane")
                    Button(
                        enabled = kanLagre,
                        onClick = {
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
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) {
            OutlinedTextField(
                value = navn, onValueChange = { navn = it }, label = { Text("Navn på vanen") },
                singleLine = true, modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )

            Del("Ikon og farge") {
                val synlige = if (alleIkoner) Ikoner else Ikoner.take(11)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    synlige.forEach { (n, bilde) ->
                        val valgt = n == ikonNavn
                        Box(
                            Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).background(flisFarge(farge))
                                .then(if (valgt) Modifier.border(3.dp, MaterialTheme.colorScheme.primary, RoundedCornerShape(14.dp)) else Modifier)
                                .clickable(onClickLabel = "Velg ikon") { ikonNavn = n },
                            contentAlignment = Alignment.Center,
                        ) { Icon(bilde, contentDescription = ikonTekst(n)) }
                    }
                    if (!alleIkoner) Box(
                        Modifier.size(48.dp).clip(RoundedCornerShape(14.dp)).border(1.dp, MaterialTheme.colorScheme.outline, RoundedCornerShape(14.dp))
                            .clickable { alleIkoner = true },
                        contentAlignment = Alignment.Center,
                    ) { Icon(Icons.Filled.Add, "Flere ikoner") }
                }
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.padding(top = 4.dp)) {
                    Farger.indices.forEach { i ->
                        Box(
                            Modifier.size(36.dp).clip(CircleShape).background(flisFarge(i))
                                .then(if (i == farge) Modifier.border(3.dp, MaterialTheme.colorScheme.primary, CircleShape) else Modifier)
                                .clickable(onClickLabel = "Velg farge") { farge = i }
                                .semantics { contentDescription = FargeNavn.getOrElse(i) { "Farge" }; selected = i == farge; role = Role.RadioButton },
                        )
                    }
                }
            }

            Del("Hvor ofte") {
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(Frekvens.HVER_DAG to "Hver dag", Frekvens.DAGER to "Bestemte dager", Frekvens.PER_UKE to "X ganger i uka").forEach { (f, t) ->
                        FilterChip(selected = frekvens == f, onClick = { frekvens = f }, label = { Text(t) })
                    }
                }
                if (frekvens == Frekvens.DAGER) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        DayOfWeek.entries.forEachIndexed { i, dag ->
                            val valgt = dag in dager
                            Box(
                                Modifier.size(44.dp).clip(CircleShape)
                                    .background(if (valgt) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surface)
                                    .then(if (!valgt) Modifier.border(1.dp, MaterialTheme.colorScheme.outline, CircleShape) else Modifier)
                                    .clickable { dager = if (valgt) dager - dag else dager + dag },
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(Ukedager[i], color = if (valgt) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
                if (frekvens == Frekvens.PER_UKE) {
                    Stepper(perUke, 1, 7, "ganger i uka") { perUke = it }
                }
            }

            Del("Tid på dagen") {
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                    Tid.entries.forEachIndexed { i, t ->
                        SegmentedButton(
                            selected = tid == t, onClick = { tid = t },
                            shape = SegmentedButtonDefaults.itemShape(i, Tid.entries.size),
                            icon = {},
                        ) { Text(if (t == Tid.NAAR) "Når som helst" else t.tekst, maxLines = 1) }
                    }
                }
            }

            Del("Mål") {
                SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
                    SegmentedButton(selected = type == Type.KRYSS, onClick = { type = Type.KRYSS }, shape = SegmentedButtonDefaults.itemShape(0, 2)) { Text("Kryss av") }
                    SegmentedButton(selected = type == Type.TELL, onClick = { type = Type.TELL }, shape = SegmentedButtonDefaults.itemShape(1, 2)) { Text("Tell opp") }
                }
                if (type == Type.KRYSS) {
                    OutlinedTextField(
                        value = maalTekst, onValueChange = { maalTekst = it }, singleLine = true,
                        label = { Text("Mål (valgfritt)") }, placeholder = { Text("f.eks. 20 minutter") },
                        modifier = Modifier.fillMaxWidth(),
                    )
                } else {
                    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Har et mål", style = MaterialTheme.typography.bodyLarge)
                            Text(
                                if (harMaal) "Du teller opp mot et antall" else "Bare tell hvor ofte, uten mål. Du får statistikk over antall.",
                                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                        Switch(checked = harMaal, onCheckedChange = { harMaal = it })
                    }
                    if (harMaal) Stepper(maal, 2, 100, null) { maal = it }
                    OutlinedTextField(
                        value = enhet, onValueChange = { enhet = it }, singleLine = true,
                        label = { Text("Hva telles") }, placeholder = { Text("glass, sider, ganger …") },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            }

            OutlinedTextField(
                value = minutter, onValueChange = { n -> minutter = n.filter { it.isDigit() }.take(4) }, singleLine = true,
                label = { Text("Hvor lang tid tar den? (minutter, valgfritt)") }, placeholder = { Text("f.eks. 15") },
                modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(keyboardType = androidx.compose.ui.text.input.KeyboardType.Number),
            )

            if (rutine != null && eksisterende != null) {
                Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                    Row(Modifier.fillMaxWidth().padding(start = 16.dp, end = 4.dp, top = 4.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Rutine", style = MaterialTheme.typography.bodyLarge)
                            Text("Er med i ${rutine.navn}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        TextButton(onClick = { onTaUtAvRutine(eksisterende.id) }) { Text("Ta ut av rutinen") }
                    }
                }
            }

            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLowest) {
                Row(Modifier.fillMaxWidth().clickable(enabled = paminnelse != null) { visTid = true }.padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Påminnelse", style = MaterialTheme.typography.bodyLarge)
                        Text(
                            paminnelse?.let { "kl. ${it.format(DateTimeFormatter.ofPattern("HH:mm"))} · bare hvis ikke gjort" } ?: "Av",
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Switch(checked = paminnelse != null, onCheckedChange = { pa -> if (pa) slaPaPaminnelse() else paminnelse = null })
                }
            }

            OutlinedTextField(
                value = hvorfor, onValueChange = { hvorfor = it }, minLines = 2,
                label = { Text("Hvorfor jeg gjør dette (valgfritt)") }, modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
            Spacer(Modifier.height(24.dp))
        }
    }

    if (visTid) {
        val p = paminnelse ?: LocalTime.of(18, 0)
        val state = rememberTimePickerState(p.hour, p.minute, is24Hour = true)
        AlertDialog(
            onDismissRequest = { visTid = false },
            confirmButton = { TextButton(onClick = { paminnelse = LocalTime.of(state.hour, state.minute); visTid = false }) { Text("OK") } },
            dismissButton = { TextButton(onClick = { visTid = false }) { Text("Avbryt") } },
            text = { TimePicker(state = state) },
        )
    }
}

@Composable
private fun Del(tittel: String, innhold: @Composable ColumnScope.() -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(tittel, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        innhold()
    }
}

@Composable
private fun Stepper(verdi: Int, min: Int, maks: Int, tekst: String?, onEndre: (Int) -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        OutlinedIconButton(onClick = { onEndre((verdi - 1).coerceAtLeast(min)) }, enabled = verdi > min) { Icon(Icons.Filled.Remove, "Mindre") }
        Text("$verdi", style = MaterialTheme.typography.titleLarge)
        OutlinedIconButton(onClick = { onEndre((verdi + 1).coerceAtMost(maks)) }, enabled = verdi < maks) { Icon(Icons.Filled.Add, "Mer") }
        if (tekst != null) Text(tekst, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}
