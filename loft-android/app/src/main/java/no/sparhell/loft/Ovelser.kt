@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.loft

import no.sparhell.felles.*
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import coil3.compose.AsyncImage
import coil3.request.ImageRequest
import coil3.svg.SvgDecoder
import kotlinx.coroutines.launch

/** Slås av i testene, så de aldri går på nett. */
object Illustrasjoner { var paa = true }

/**
 * Illustrasjonen av en øvelse, hentet fra nett (tegnet av Claude). Mangler den, bes Claude tegne den én gang,
 * og den hentes på nytt. Til den finnes, vises et nøytralt ikon.
 */
@Composable
fun OvelseBilde(o: Ovelse, modifier: Modifier = Modifier, skrives: Boolean = false) {
    val ctx = LocalContext.current
    val app = ctx.applicationContext
    val scope = rememberCoroutineScope()
    val p = LocalPalett.current
    // Mens hun skriver navnet: vent til det har stått stille litt før Claude bes tegne (ikke for K, Kn, Kne …, gk 21.12.2026).
    // Bare i skjemaet: i lister og grafen sto ellers bildet av forrige øvelse i 1,2 sekunder etter et bytte.
    val roligNavn by produceState(o.navn, o.navn) { if (skrives) kotlinx.coroutines.delay(1200); value = o.navn }
    val navn = if (skrives) roligNavn else o.navn
    var versjon by remember(navn) { mutableIntStateOf(0) }
    var feilet by remember(navn, versjon) { mutableStateOf(!Illustrasjoner.paa) }
    Box(modifier.clip(RoundedCornerShape(12.dp)).background(p.kort2), contentAlignment = Alignment.Center) {
        if (feilet) Icon(Icons.Outlined.FitnessCenter, null, Modifier.fillMaxSize(0.5f), tint = p.dempet)
        if (Illustrasjoner.paa && navn.isNotBlank()) AsyncImage(
            model = ImageRequest.Builder(ctx).data(illustrasjonUrl(navn, versjon)).decoderFactory(SvgDecoder.Factory()).build(),
            contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier.fillMaxSize().padding(3.dp),
            onSuccess = { feilet = false },
            onError = {
                feilet = true
                if (versjon == 0 && navn.trim().length >= 3) scope.launch { if (Sky.lagIllustrasjon(app, navn, o.utstyr)) versjon = 1 }
            },
        )
    }
}

/** Fanen Øvelser: alle øvelsene med illustrasjon. Trykk for å endre; + lager en ny (samme ark). */
@Composable
fun OvelserFane() {
    val ctx = LocalContext.current.applicationContext
    val ark = LocalOvelseArk.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    Box(Modifier.fillMaxSize()) {
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 96.dp)) {
            item { Topp("Øvelser") }
            items(d.synligeOvelser, key = { it.id }) { o ->
                val antall = d.ferdigeOkter.count { k -> k.ovelser.any { it.ovelseId == o.id } }
                Row(
                    Modifier.fillMaxWidth().clickable { ark(OvelseArkValg(o.id)) }.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    OvelseBilde(o, Modifier.size(52.dp))
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(o.navn, style = MaterialTheme.typography.titleMedium)
                        Text(
                            listOf(o.gruppe, o.utstyr, if (antall > 0) "$antall økter" else "").filter { it.isNotBlank() }.joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall, color = p.dempet,
                        )
                    }
                }
            }
        }
        FloatingActionButton(
            onClick = { ark(OvelseArkValg(null)) }, containerColor = p.aksent, contentColor = p.paAksent, shape = RoundedCornerShape(18.dp),
            modifier = Modifier.align(Alignment.BottomEnd).padding(16.dp),
        ) { Icon(Icons.Filled.Add, "Ny øvelse") }
    }
}

/**
 * Ny eller endret øvelse som ark nedenfra: illustrasjonen øverst, navn, muskelgruppe, utstyr og måling.
 * En eksisterende øvelse lagres mens hun skriver. En ny lagres med «Lagre»; drar hun arket bort, lagres den ikke (Avbryt).
 */
@Composable
fun OvelseArk(valg: OvelseArkValg, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val start = remember { Lager.last(ctx).ovelser.firstOrNull { it.id == valg.id } ?: Ovelse(navn = valg.navn) }
    var o by remember { mutableStateOf(start) }
    val ny = valg.id == null
    LaunchedEffect(o) { if (!ny && o.navn.isNotBlank() && o != start) Lager.lagreOvelse(ctx, o.copy(navn = o.navn.trim())) }

    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = p.kort) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (ny) "Ny øvelse" else "Øvelse", style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                if (!ny) IconButton(onClick = {
                    Lager.settSlettet(ctx, o.id, true); onLukk()
                    Bobler.angre("${o.navn} er slettet") { Lager.settSlettet(ctx, o.id, false) }
                }) { Icon(Icons.Outlined.Delete, "Slett øvelsen", tint = p.dempet) }
            }
            Row(
                Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(p.kort2).padding(14.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                OvelseBilde(o, Modifier.size(96.dp), skrives = true)
                Spacer(Modifier.width(14.dp))
                Text(
                    if (o.navn.isBlank()) "Skriv navnet, så tegner Claude en illustrasjon." else "Illustrasjonen tegnes av Claude og hentes inn av seg selv.",
                    style = MaterialTheme.typography.bodyMedium, color = p.dempet,
                )
            }
            OutlinedTextField(
                value = o.navn, onValueChange = { o = o.copy(navn = it) }, label = { Text("Navn") }, singleLine = true,
                shape = RoundedCornerShape(14.dp),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                modifier = Modifier.fillMaxWidth(),
            )
            Valg("Muskelgruppe", Muskelgrupper, o.gruppe) { o = o.copy(gruppe = if (o.gruppe == it) "" else it) }
            Valg("Utstyr", Utstyr, o.utstyr) { o = o.copy(utstyr = if (o.utstyr == it) "" else it) }
            Valg("Måles i", Maal.entries.map { it.tekst }, o.maal.tekst) { t -> o = o.copy(maal = Maal.entries.first { it.tekst == t }) }
            if (ny) LimeKnapp("Lagre") {
                if (o.navn.isNotBlank()) {
                    val lagret = o.copy(navn = o.navn.trim())
                    Lager.lagreOvelse(ctx, lagret)
                    onLukk(); valg.onLagret(lagret.id)
                }
            }
        }
    }
}

@Composable
private fun Valg(tittel: String, valg: List<String>, valgt: String, onVelg: (String) -> Unit) {
    val p = LocalPalett.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(tittel, style = MaterialTheme.typography.labelLarge, color = p.dempet)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            valg.forEach { v ->
                FilterChip(
                    selected = valgt == v, onClick = { onVelg(v) }, label = { Text(v) }, shape = RoundedCornerShape(12.dp),
                    colors = FilterChipDefaults.filterChipColors(
                        selectedContainerColor = p.aksent, selectedLabelColor = p.paAksent, containerColor = p.kort2, labelColor = p.tekst,
                    ),
                    border = null,
                )
            }
        }
    }
}
