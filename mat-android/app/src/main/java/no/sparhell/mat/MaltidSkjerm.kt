@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.mat

import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import no.sparhell.felles.KiFerdig
import no.sparhell.felles.KiVenter
import java.time.LocalTime

/** Mens Claude kjenner igjen maten. Går hun tilbake, lagres måltidet likevel når svaret kommer. */
@Composable
fun TolkSkjerm(onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val t by Tolker.tilstand.collectAsStateWithLifecycle()
    // Appen ble lukket av systemet imens: det er ikke noe å vente på lenger.
    LaunchedEffect(t) { if (t == Tolker.Tilstand.Ingen) onTilbake() }
    Scaffold(containerColor = Color.Transparent, topBar = { Topp("Maten din", onTilbake) }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            val bilde = when (val x = t) { is Tolker.Tilstand.Venter -> x.bilde; is Tolker.Tilstand.Feilet -> x.bilde; else -> null }
            val tekst = when (val x = t) { is Tolker.Tilstand.Venter -> x.tekst; is Tolker.Tilstand.Feilet -> x.tekst; else -> null }
            val bmp = remember(bilde) { bilde?.let { b -> runCatching { android.graphics.BitmapFactory.decodeByteArray(b, 0, b.size)?.asImageBitmap() }.getOrNull() } }
            bmp?.let { Image(it, "Bildet du tok", Modifier.fillMaxWidth().height(260.dp).clip(RoundedCornerShape(18.dp)), contentScale = ContentScale.Crop) }
            tekst?.let { Text("«$it»", style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 24.dp)) }
            when (val x = t) {
                is Tolker.Tilstand.Feilet -> {
                    Text(x.melding, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 24.dp))
                    Row(Modifier.padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        OutlinedButton(onClick = { Tolker.nullstill(); onTilbake() }) { Text("Lukk") }
                        Button(onClick = { Tolker.start(ctx, x.tekst, x.bilde, x.dato) }) { Text("Prøv igjen") }
                    }
                }
                else -> {
                    KiVenter(Modifier.padding(top = 28.dp).size(64.dp))
                    Text("Claude kjenner igjen maten", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 16.dp))
                    Text("Den lagres av seg selv. Du kan gå videre imens.", color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
                }
            }
        }
    }
}

@Composable
fun Topp(tittel: String, onTilbake: () -> Unit, handlinger: @Composable RowScope.() -> Unit = {}) = TopAppBar(
    title = { Text(tittel) }, navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Tilbake") } },
    actions = handlinger, colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
)

/** Ett måltid. Det er alltid lagret allerede – alt hun retter her, lagres med en gang. */
@Composable
fun MaltidSkjerm(m: Maltid, inn: Innstillinger, nytt: Boolean, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var vare by remember { mutableStateOf<Int?>(null) }
    var leggTil by remember { mutableStateOf(false) }
    var tid by remember { mutableStateOf(false) }
    val bmp by produceState<androidx.compose.ui.graphics.ImageBitmap?>(null, m.id) { value = withContext(Dispatchers.IO) { Bilder.les(ctx, m.id)?.asImageBitmap() } }
    val kl = m.tid.atZone(Klokke.sone)
    Scaffold(containerColor = Color.Transparent, topBar = {
        TopAppBar(
            title = { Row(Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClickLabel = "Endre tiden") { tid = true }.padding(6.dp), verticalAlignment = Alignment.CenterVertically) {
                Text("${maltidNavn(m.tid)} kl. ${kl.format(Kl)}", style = MaterialTheme.typography.titleLarge); Spacer(Modifier.width(6.dp)); Icon(Icons.Outlined.Edit, null, Modifier.size(18.dp)) } },
            navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Tilbake") } },
            actions = { IconButton(onClick = { Handling.slett(ctx, m.id); onTilbake() }) { Icon(Icons.Outlined.Delete, "Slett måltidet") } },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent))
    }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 90.dp)) {
            bmp?.let { Image(it, "Bilde av maten", Modifier.fillMaxWidth().height(200.dp).clip(RoundedCornerShape(16.dp)), contentScale = ContentScale.Crop) }
            var tittel by remember(m.id) { mutableStateOf(m.tittel) }
            TextField(tittel, { t -> tittel = t; if (t.isNotBlank()) Handling.endre(ctx, m.id) { it.copy(tittel = t.trim()) } }, textStyle = MaterialTheme.typography.titleLarge,
                label = { Text("Navn") }, leadingIcon = if (nytt) { { KiFerdig(Modifier.size(22.dp)) } } else null, modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
                colors = TextFieldDefaults.colors(focusedContainerColor = Color.Transparent, unfocusedContainerColor = Color.Transparent, unfocusedIndicatorColor = MaterialTheme.colorScheme.outlineVariant))
            FlowRow(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                m.varer.forEachIndexed { i, v -> AssistChip(onClick = { vare = i }, label = { Text(v.navn) }, trailingIcon = if (v.kilde == "anslag") { { Text("anslag", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant) } } else null) }
                AssistChip(onClick = { leggTil = true }, label = { Text("Legg til") }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) })
            }
            val en = m.varer.singleOrNull()
            Overskrift("Hvor mye?")
            // En skannet vare har nøyaktige tall: da er gram og porsjon riktigere enn Litt, Vanlig og Mye.
            if (en != null && en.kilde in setOf("kassalapp", "openfoodfacts", "pakke")) Mengde(en, m.faktor) { ny -> Handling.endre(ctx, m.id) { it.copy(varer = listOf(ny)) } }
            else Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("Litt" to 0.7, "Vanlig" to 1.0, "Mye" to 1.4).forEach { (t, f) -> FilterChip(selected = m.faktor == f, onClick = { Handling.endre(ctx, m.id) { it.copy(faktor = f) } }, label = { Text(t) }) }
            }
            m.sporsmal?.let { s ->
                Overskrift(s.tekst)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    s.valg.forEach { v -> FilterChip(selected = m.svar == v.tekst, onClick = { Handling.endre(ctx, m.id) { it.copy(svar = if (it.svar == v.tekst) null else v.tekst) } }, label = { Text(v.tekst) }) }
                }
            }
            val vises = inn.vises()
            if (vises.isNotEmpty()) { Overskrift("I måltidet"); Gruppe { NaeringRad(vises, { m.sum(it) }, strek = false, modifier = Modifier.padding(14.dp)) } }
        }
    }
    vare?.let { nr -> m.varer.getOrNull(nr)?.let { v -> VareArk(v, m.faktor, inn, onEndre = { ny -> Handling.endre(ctx, m.id) { it.copy(varer = it.varer.mapIndexed { i, x -> if (i == nr) ny else x }) } },
        onFjern = { vare = null; Handling.fjernVare(ctx, m.id, nr) }, onLukk = { vare = null }) } }
    if (leggTil) LeggTilArk(onLukk = { leggTil = false }) { nye -> leggTil = false; Handling.endre(ctx, m.id, if (nye.size == 1) "${nye[0].navn} er lagt til" else "Lagt til") { it.copy(varer = it.varer + nye) } }
    if (tid) TidValg(m, onLukk = { tid = false })
}

/** Gram med − og +, og porsjonene kilden kjenner (skive, beger, hele pakka). Tallene hun ser, er med Litt/Vanlig/Mye regnet inn. */
@Composable
private fun Mengde(v: Vare, faktor: Double, onEndre: (Vare) -> Unit) {
    val g = v.gram * faktor
    fun sett(x: Double, t: String? = null) = onEndre(v.medGram(x / faktor, t))
    val steg = if (g < 20) 1.0 else if (g < 100) 5.0 else 10.0
    Teller("${tall(g)} g", v.navn, { sett((g - steg).coerceAtLeast(1.0)) }, { sett(g + steg) })
    if (v.porsjoner.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        v.porsjoner.take(3).flatMap { p -> listOf(0.5 to "Halv", 1.0 to "1", 2.0 to "2").map { (n, t) -> Triple(p, n, "$t ${p.navn}") } }
            .filter { (p, n, _) -> n == 1.0 || p.navn != "hele pakka" || n == 0.5 }.forEach { (p, n, t) ->
                FilterChip(selected = kotlin.math.abs(g - p.gram * n) < 0.5, onClick = { sett(p.gram * n, t) }, label = { Text(t) })
            }
    }
}

@Composable
private fun VareArk(v: Vare, faktor: Double, inn: Innstillinger, onEndre: (Vare) -> Unit, onFjern: () -> Unit, onLukk: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
            Text(v.navn, style = MaterialTheme.typography.titleLarge)
            Text(v.kildeTekst(), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(bottom = 10.dp))
            Mengde(v, faktor, onEndre)
            if (inn.vises().isNotEmpty()) NaeringRad(inn.vises(), { (v.per100[it.nokkel] ?: 0.0) * v.gram * faktor / 100 }, strek = false, modifier = Modifier.padding(vertical = 14.dp))
            Row(Modifier.fillMaxWidth()) {
                TextButton(onClick = onFjern) { Icon(Icons.Outlined.Delete, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Fjern") }
                Spacer(Modifier.weight(1f)); Button(onClick = onLukk) { Text("Ferdig") }
            }
        }
    }
}

/** Søk i Matvaretabellen mens hun skriver, eller la Claude forstå hele setningen. */
@Composable
private fun LeggTilArk(onLukk: () -> Unit, onVarer: (List<Vare>) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var tekst by remember { mutableStateOf("") }
    var treff by remember { mutableStateOf<List<Vare>>(emptyList()) }
    var jobber by remember { mutableStateOf(false) }
    var feil by remember { mutableStateOf<String?>(null) }
    LaunchedEffect(tekst) {
        val q = tekst.trim(); feil = null
        if (q.length < 2) { treff = emptyList(); return@LaunchedEffect }
        delay(350)
        try { treff = MatKlient.sok(ctx, q) } catch (e: MatKlient.Feil) { treff = emptyList(); feil = e.message }
    }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
            Text("Hva mer var det?", style = MaterialTheme.typography.titleLarge)
            OutlinedTextField(tekst, { tekst = it }, label = { Text("Matvare") }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp))
            Button(enabled = tekst.isNotBlank() && !jobber, modifier = Modifier.fillMaxWidth(), onClick = {
                jobber = true; feil = null
                scope.launch { try { onVarer(MatKlient.tolk(ctx, tekst.trim(), null).varer) } catch (e: MatKlient.Feil) { feil = e.message } finally { jobber = false } }
            }) { if (jobber) { KiVenter(Modifier.size(20.dp)); Spacer(Modifier.width(8.dp)) }; Text("Legg til det jeg skrev") }
            feil?.let { Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp)) }
            if (treff.isNotEmpty()) Overskrift("Eller velg fra Matvaretabellen")
            treff.take(12).forEach { v -> ListItem(headlineContent = { Text(v.navn) }, supportingContent = { Text(v.mengde) }, modifier = Modifier.clickable { onVarer(listOf(v)) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent)) }
        }
    }
}

@Composable
private fun TidValg(m: Maltid, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val start = m.tid.atZone(Klokke.sone)
    val kl = rememberTimePickerState(start.hour, start.minute, true)
    var dag by remember { mutableStateOf(start.toLocalDate()) }
    var feil by remember { mutableStateOf<String?>(null) }
    AlertDialog(onDismissRequest = onLukk, text = {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { dag = dag.minusDays(1) }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, "Dagen før") }
                Text(dagTekst(dag), textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
                IconButton(enabled = dag.isBefore(Klokke.idag()), onClick = { dag = dag.plusDays(1) }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, "Dagen etter") }
            }
            Spacer(Modifier.height(12.dp)); TimeInput(kl)
            feil?.let { Text(it, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
    }, confirmButton = { TextButton(onClick = {
        feil = Handling.settTid(ctx, m.id, dag.atTime(LocalTime.of(kl.hour, kl.minute)).atZone(Klokke.sone).toInstant()); if (feil == null) onLukk()
    }) { Text("Lagre tiden") } }, dismissButton = { TextButton(onClick = onLukk) { Text("Avbryt") } })
}
