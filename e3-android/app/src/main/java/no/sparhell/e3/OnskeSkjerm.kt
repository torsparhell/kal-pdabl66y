@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.e3

import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import no.sparhell.felles.ClaudeIkon
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.visAngre
import java.io.File
import java.time.LocalDate

@Composable
private fun Del(tekst: String) = Text(tekst, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))

/** Ønsket: alle feltene kan endres rett på siden, og alt lagres mens hun skriver. Samme side for nytt og gammelt. */
@Composable
fun OnskeSkjerm(d: Data, id: String, idag: LocalDate, snackbar: SnackbarHostState, onTilbake: () -> Unit, onNett: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val lagret = d.onske(id)
    val nytt = rememberSaveable(id) { lagret == null }
    var nyListe by rememberSaveable(id) { mutableStateOf(Valg.liste(ctx)) }
    val listeId = lagret?.listeId ?: nyListe
    val o = lagret ?: Onske(id, listeId)
    val poeng by Vaner.poeng.collectAsStateWithLifecycle()
    val hard by Hard75.hard.collectAsStateWithLifecycle()
    val apneLenke = rememberApneLenke()
    val haptikk = LocalHapticFeedback.current
    fun sett(f: (Onske) -> Onske) = Handling.sett(ctx, id, listeId, f)

    var navn by rememberSaveable(id) { mutableStateOf(o.navn) }
    var pris by rememberSaveable(id) { mutableStateOf(prisFelt(o.pris)) }
    var kategori by rememberSaveable(id) { mutableStateOf(o.kategori) }
    var lenke by rememberSaveable(id) { mutableStateOf(o.lenke) }
    var maalPoeng by rememberSaveable(id) { mutableStateOf(o.poeng?.toString() ?: "") }
    var maalDager by rememberSaveable(id) { mutableStateOf(o.dager?.toString() ?: "") }

    // Kameraappen kan få telefonen til å lukke denne appen imens, så fila huskes.
    var kameraFil by rememberSaveable(id) { mutableStateOf<String?>(null) }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val f = kameraFil?.let(::File)
        if (ok && f != null) Sky.scope.launch { Handling.settBilde(ctx, id, Bilder.krymp { f.inputStream() }); f.delete() }
    }
    val galleri = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u: Uri? ->
        if (u != null) Sky.scope.launch { Handling.settBilde(ctx, id, Bilder.krymp { ctx.contentResolver.openInputStream(u) }) }
    }

    Scaffold(
        containerColor = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text(if (nytt) "Nytt ønske" else "Ønske") },
                navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
                actions = { ClaudeIkon("Ønske"); TextButton(onClick = onTilbake) { Text("Ferdig") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, scrolledContainerColor = Color.Transparent),
            )
        },
    ) { innrykk ->
        Column(
            Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (o.bilde.isNotEmpty()) Box {
                OnskeBilde(o.bilde, "Bilde av ${o.visNavn}", Modifier.fillMaxWidth().height(230.dp).clip(RoundedCornerShape(18.dp)), ContentScale.Fit)
                FilledTonalIconButton(onClick = { Handling.fjernBilde(ctx, o) }, modifier = Modifier.align(Alignment.TopEnd).padding(6.dp)) { Icon(Icons.Outlined.Close, "Fjern bildet") }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                BildeKnapp(Icons.Outlined.PhotoCamera, "Kamera", Modifier.weight(1f)) {
                    val f = Bilder.kameraFil(ctx); kameraFil = f.path
                    runCatching { kamera.launch(Bilder.uri(ctx, f)) }.onFailure { visAngre("Fant ingen kameraapp på telefonen", null) }
                }
                BildeKnapp(Icons.Outlined.PhotoLibrary, "Galleri", Modifier.weight(1f)) { galleri.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
                BildeKnapp(Icons.Outlined.ImageSearch, "Fra nett", Modifier.weight(1f), onNett)
            }

            OutlinedTextField(navn, { navn = it; sett { x -> x.copy(navn = it) } }, label = { Text("Hva ønsker du deg?") },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth())

            val prisFeil = pris.isNotBlank() && lesPris(pris) == null
            OutlinedTextField(pris, { pris = it; if (it.isBlank() || lesPris(it) != null) sett { x -> x.copy(pris = lesPris(it)) } }, label = { Text("Pris") }, suffix = { Text("kr") },
                singleLine = true, isError = prisFeil, supportingText = if (prisFeil) { { Text("Skriv prisen med tall, for eksempel 299") } } else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth())

            OutlinedTextField(kategori, { kategori = it; sett { x -> x.copy(kategori = it) } }, label = { Text("Kategori") }, singleLine = true,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth())
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                (d.kategorier(d.aktive.filter { it.id != id }) + KATEGORI_FORSLAG).distinctBy { it.lowercase() }.take(8).forEach { k ->
                    val pa = kategori.trim() == k
                    FilterChip(selected = pa, onClick = { kategori = if (pa) "" else k; sett { x -> x.copy(kategori = kategori) } }, label = { Text(k) })
                }
            }

            val lenkeFeil = lenke.isNotBlank() && helLenke(lenke) == null
            OutlinedTextField(lenke, { lenke = it; sett { x -> x.copy(lenke = it.trim()) } }, label = { Text("Lenke, hvis den finnes på nett") },
                isError = lenkeFeil, supportingText = if (lenkeFeil) { { Text("Lim inn hele adressen, for eksempel eksempel.no/vare") } } else null,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri), modifier = Modifier.fillMaxWidth())
            nettsted(lenke)?.let { sted ->
                FilledTonalButton(onClick = { apneLenke(lenke) }) { Icon(Icons.AutoMirrored.Outlined.OpenInNew, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Åpne $sted") }
            }

            if (d.aktiveLister.size > 1) {
                Del("Liste")
                FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    d.aktiveLister.forEach { l -> FilterChip(selected = l.id == listeId, onClick = { if (lagret == null) { nyListe = l.id; Valg.settListe(ctx, l.id) } else sett { x -> x.copy(listeId = l.id) } }, label = { Text(l.navn) }) }
                }
            }

            if (o.fatt == null) {
                Del("Belønning")
                Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
                    Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text("Vil du gjøre deg fortjent til det? Fyll inn det ene eller begge.", style = MaterialTheme.typography.bodyMedium)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Tallfelt(maalPoeng, "Langtidspoeng", Modifier.weight(1f)) { maalPoeng = it; val n = it.toIntOrNull()?.takeIf { t -> t > 0 }; sett { x -> x.copy(poeng = n) } }
                            Tallfelt(maalDager, "Dager på rad", Modifier.weight(1f)) { maalDager = it; Handling.settDager(ctx, id, listeId, it.toIntOrNull()?.takeIf { t -> t > 0 }) }
                        }
                        if (o.erBelonning) BelonningFremdrift(o, poeng, hard, idag)
                        else Text("Poengene er langtidspoengene i Vaner. Dagene er fra 75 Hard.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (o.klar(poeng, hard, idag)) {
                            Button(onClick = { haptikk.performHapticFeedback(HapticFeedbackType.LongPress); onTilbake(); Handling.fatt(ctx, o, belonning = true) }, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
                                Icon(Icons.Outlined.CardGiftcard, null); Spacer(Modifier.width(8.dp)); Text("Unn deg den")
                            }
                            o.poeng?.let { Text("Bruker $it langtidspoeng i Vaner. Da har du ${saldoTekst((poeng ?: 0) - it)} igjen.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) }
                        }
                    }
                }
            } else Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
                Column(Modifier.fillMaxWidth().padding(14.dp)) {
                    Text("Fått ${datoTekst(o.fatt)}", style = MaterialTheme.typography.titleMedium)
                    if (o.brukId.isNotEmpty()) Text("${o.poeng ?: 0} langtidspoeng brukt. Legger du det tilbake, får du dem igjen.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }

            if (lagret != null) Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                if (o.fatt == null) OutlinedButton(onClick = { onTilbake(); Handling.fatt(ctx, o, belonning = false) }) { Icon(Icons.Outlined.Check, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Har fått den") }
                else OutlinedButton(onClick = { Handling.leggTilbake(ctx, id) }) { Text("Legg tilbake på lista") }
                Spacer(Modifier.weight(1f))
                TextButton(onClick = { onTilbake(); Handling.slett(ctx, o) }) { Icon(Icons.Outlined.Delete, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Slett") }
            }
        }
    }
}

@Composable
private fun Tallfelt(verdi: String, tekst: String, modifier: Modifier, onEndre: (String) -> Unit) =
    OutlinedTextField(verdi, { onEndre(it.filter(Char::isDigit).take(5)) }, label = { Text(tekst) }, singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = modifier)

@Composable
private fun BildeKnapp(ikon: ImageVector, tekst: String, modifier: Modifier, onTrykk: () -> Unit) =
    FilledTonalButton(onClick = onTrykk, modifier = modifier.heightIn(min = 56.dp), shape = RoundedCornerShape(16.dp), contentPadding = PaddingValues(horizontal = 6.dp, vertical = 8.dp)) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) { Icon(ikon, null, Modifier.size(22.dp)); Text(tekst) }
    }

private sealed interface Sok {
    data object Ingen : Sok
    data object Leter : Sok
    data object Feilet : Sok
    class Funnet(val bilder: List<Nettbilder.Funn>) : Sok
}

/** Bilde fra nett: finner bildene på siden hun har lagt inn (eller limer inn her), og hun trykker på det hun vil ha. */
@Composable
fun NettbildeSkjerm(lenke: String, onTilbake: () -> Unit, onValgt: (ByteArray) -> Unit) {
    val scope = rememberCoroutineScope()
    var adresse by rememberSaveable { mutableStateOf(lenke) }
    var sok by remember { mutableStateOf<Sok>(Sok.Ingen) }
    var jobb by remember { mutableStateOf<kotlinx.coroutines.Job?>(null) }
    fun finn() {
        if (helLenke(adresse) == null) return
        jobb?.cancel()
        sok = Sok.Leter
        jobb = scope.launch { sok = Nettbilder.sok(adresse)?.let { Sok.Funnet(it) } ?: Sok.Feilet }
    }
    LaunchedEffect(Unit) { finn() } // står lenken der alt, er bildene det hun kom hit for
    Scaffold(
        containerColor = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background,
        topBar = {
            TopAppBar(title = { Text("Bilde fra nett") }, navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, scrolledContainerColor = Color.Transparent))
        },
    ) { innrykk ->
        LazyVerticalGrid(GridCells.Fixed(2), Modifier.padding(innrykk).fillMaxSize().imePadding(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 32.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item(span = { GridItemSpan(maxLineSpan) }) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(adresse, { adresse = it }, label = { Text("Adressen til siden eller bildet") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, imeAction = ImeAction.Search),
                        keyboardActions = KeyboardActions(onSearch = { finn() }), modifier = Modifier.fillMaxWidth())
                    Button(enabled = helLenke(adresse) != null && sok != Sok.Leter, onClick = { finn() }) { Icon(Icons.Outlined.ImageSearch, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Finn bilder") }
                    val s = sok
                    val tekst = when {
                        s is Sok.Leter -> "Leter etter bilder på siden"
                        s is Sok.Funnet && s.bilder.isNotEmpty() -> "Trykk på bildet du vil ha"
                        s is Sok.Feilet -> "Fikk ikke åpnet siden. Noen nettbutikker slipper ikke inn apper."
                        s is Sok.Funnet -> "Fant ingen bilder på siden."
                        else -> null
                    }
                    if (s is Sok.Leter) LinearProgressIndicator(Modifier.fillMaxWidth())
                    tekst?.let { Text(it, style = MaterialTheme.typography.bodyLarge) }
                    if (s is Sok.Feilet || (s is Sok.Funnet && s.bilder.isEmpty()))
                        Text("Du kan åpne siden i nettleseren, holde på bildet og laste det ned. Da ligger det under Galleri.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            (sok as? Sok.Funnet)?.let { f ->
                itemsIndexed(f.bilder) { i, b ->
                    val bmp = remember(b) { BitmapFactory.decodeByteArray(b.jpeg, 0, b.jpeg.size)?.asImageBitmap() }
                    Box(Modifier.fillMaxWidth().aspectRatio(1f).clip(RoundedCornerShape(16.dp)).background(MaterialTheme.colorScheme.surfaceContainer).clickable(onClickLabel = "Velg bildet") { onValgt(b.jpeg) }) {
                        if (bmp != null) Image(bmp, "Bilde ${i + 1}", Modifier.fillMaxSize(), contentScale = ContentScale.Fit)
                    }
                }
            }
        }
    }
}
