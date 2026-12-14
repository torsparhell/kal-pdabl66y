@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.loft

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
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
fun OvelseBilde(o: Ovelse, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current
    val app = ctx.applicationContext
    val scope = rememberCoroutineScope()
    var versjon by remember(o.navn) { mutableIntStateOf(0) }
    var feilet by remember(o.navn, versjon) { mutableStateOf(!Illustrasjoner.paa) }
    Box(
        modifier.clip(RoundedCornerShape(10.dp)).background(MaterialTheme.colorScheme.primaryContainer),
        contentAlignment = Alignment.Center,
    ) {
        if (feilet) Icon(Icons.Outlined.FitnessCenter, null, Modifier.fillMaxSize(0.55f), tint = MaterialTheme.colorScheme.onPrimaryContainer)
        if (Illustrasjoner.paa) AsyncImage(
            model = ImageRequest.Builder(ctx).data(illustrasjonUrl(o.navn, versjon)).decoderFactory(SvgDecoder.Factory()).build(),
            contentDescription = null,
            contentScale = ContentScale.Fit,
            modifier = Modifier.fillMaxSize().padding(3.dp),
            onSuccess = { feilet = false },
            onError = {
                feilet = true
                if (versjon == 0) scope.launch { if (Sky.lagIllustrasjon(app, o.navn, o.utstyr)) versjon = 1 }
            },
        )
    }
}

/** Fanen Øvelser: alle øvelsene med illustrasjon. Trykk for å redigere; + lager en ny. */
@Composable
fun OvelserFane(onRediger: (String?) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    Scaffold(
        topBar = { Topp("Øvelser") },
        floatingActionButton = {
            FloatingActionButton(onClick = { onRediger(null) }) { Icon(Icons.Filled.Add, "Ny øvelse") }
        },
    ) { innrykk ->
        LazyColumn(Modifier.padding(innrykk).fillMaxSize(), contentPadding = PaddingValues(bottom = 96.dp)) {
            items(d.synligeOvelser, key = { it.id }) { o ->
                val antall = d.ferdigeOkter.count { k -> k.ovelser.any { it.ovelseId == o.id } }
                ListItem(
                    headlineContent = { Text(o.navn) },
                    supportingContent = {
                        Text(listOf(o.gruppe, o.utstyr, if (antall > 0) "$antall økter" else "").filter { it.isNotBlank() }.joinToString(" · "))
                    },
                    leadingContent = { OvelseBilde(o, Modifier.size(52.dp)) },
                    modifier = Modifier.clickable { onRediger(o.id) },
                )
            }
        }
    }
}

/** Ny eller endret øvelse. Bare navnet må fylles ut. Alt lagres mens hun skriver. */
@Composable
fun RedigerOvelseSkjerm(id: String?, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val d = Lager.last(ctx)
    val start = remember { d.ovelser.firstOrNull { it.id == id } ?: Ovelse(navn = "") }
    var o by remember { mutableStateOf(start) }
    val ny = id == null

    // Autolagring: alt med et navn lagres med en gang. En ny øvelse uten navn lagres ikke.
    LaunchedEffect(o) { if (o.navn.isNotBlank() && o != start) Lager.lagreOvelse(ctx, o.copy(navn = o.navn.trim())) }

    Scaffold(topBar = {
        TopAppBar(
            title = { Text(if (ny) "Ny øvelse" else o.navn.ifBlank { "Øvelse" }) },
            navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            actions = {
                if (!ny) IconButton(onClick = {
                    Lager.settSlettet(ctx, o.id, true); onTilbake()
                    Bobler.angre("${o.navn} er slettet") { Lager.settSlettet(ctx, o.id, false) }
                }) { Icon(Icons.Outlined.Delete, "Slett øvelsen") }
            },
        )
    }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
            OutlinedTextField(
                value = o.navn, onValueChange = { o = o.copy(navn = it) }, label = { Text("Navn") }, singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                modifier = Modifier.fillMaxWidth(),
            )
            Valg("Muskelgruppe", Muskelgrupper, o.gruppe) { o = o.copy(gruppe = if (o.gruppe == it) "" else it) }
            Valg("Utstyr", Utstyr, o.utstyr) { o = o.copy(utstyr = if (o.utstyr == it) "" else it) }
            Text("Måles i", style = MaterialTheme.typography.titleSmall)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Maal.entries.forEach { m -> FilterChip(selected = o.maal == m, onClick = { o = o.copy(maal = m) }, label = { Text(m.tekst) }) }
            }
            if (o.navn.isNotBlank()) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OvelseBilde(o, Modifier.size(96.dp))
                Text(
                    "Claude tegner en illustrasjon til øvelsen. Den hentes inn av seg selv.",
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
private fun Valg(tittel: String, valg: List<String>, valgt: String, onVelg: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(tittel, style = MaterialTheme.typography.titleSmall)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            valg.forEach { v -> FilterChip(selected = valgt == v, onClick = { onVelg(v) }, label = { Text(v) }) }
        }
    }
}
