@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.e3

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.OpenInNew
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.LocalFireDepartment
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.StarOutline
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.ClaudeKnapp
import no.sparhell.felles.Figur
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.LocalPynt
import no.sparhell.felles.NyttBoble
import no.sparhell.felles.PyntFigur
import no.sparhell.felles.visAngre
import java.time.LocalDate

/** Forsiden: poengene og dagene på rad, listene, og ønskene i lista hun ser på. */
@Composable
fun ListeSkjerm(d: Data, idag: LocalDate, snackbar: SnackbarHostState, onInnstillinger: () -> Unit, onOnske: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val poeng by Vaner.poeng.collectAsStateWithLifecycle()
    val hard by Hard75.hard.collectAsStateWithLifecycle()
    var valgt by remember { mutableStateOf(Valg.liste(ctx)) }
    val lister = d.aktiveLister
    val liste = lister.firstOrNull { it.id == valgt } ?: lister.first()
    fun velg(id: String) { valgt = id; Valg.settListe(ctx, id) }
    var kategori by rememberSaveable { mutableStateOf<String?>(null) }
    var visFatt by rememberSaveable { mutableStateOf(false) }
    var arkListe by rememberSaveable { mutableStateOf<String?>(null) }

    val alle = d.iListe(liste.id)
    val paaLista = alle.filter { it.fatt == null }
    val fatt = alle.filter { it.fatt != null }.sortedByDescending { it.fatt }
    val kategorier = d.kategorier(paaLista)
    val filter = kategori?.takeIf { it in kategorier }
    val vises = if (filter == null) paaLista else paaLista.filter { it.kategori.trim() == filter }

    Scaffold(
        containerColor = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background,
        snackbarHost = { SnackbarHost(snackbar) },
        topBar = {
            TopAppBar(
                title = { Text(stringResource(R.string.app_navn)) },
                actions = {
                    ClaudeKnapp("Ønskelistene")
                    IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
                },
                colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent, scrolledContainerColor = Color.Transparent),
            )
        },
        floatingActionButton = {
            ExtendedFloatingActionButton(onClick = { Valg.settListe(ctx, liste.id); onOnske(nyId()) }, icon = { Icon(Icons.Filled.Add, "Nytt ønske") }, text = { Text("Nytt ønske") } /* knappen leser ikke opp teksten selv */,
                containerColor = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary)
        },
    ) { innrykk ->
        LazyColumn(
            Modifier.padding(innrykk).fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 96.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item(key = "nytt") { NyttBoble() }
            item(key = "tall") { TallRad(idag) }
            item(key = "lister") {
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    lister.forEach { l -> FilterChip(selected = l.id == liste.id, onClick = { velg(l.id) }, label = { Text(l.navn) }) }
                    AssistChip(onClick = { arkListe = nyId() }, label = { Text("Ny liste") }, leadingIcon = { Icon(Icons.Filled.Add, null, Modifier.size(18.dp)) })
                }
            }
            item(key = "topp") {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(liste.navn, style = MaterialTheme.typography.titleLarge)
                        val sum = vises.sumOf { it.pris ?: 0L }
                        if (vises.isNotEmpty()) Text((if (vises.size == 1) "1 ønske" else "${vises.size} ønsker") + (if (sum > 0) " · ${prisTekst(sum)}" else ""),
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    IconButton(onClick = { arkListe = liste.id }) { Icon(Icons.Outlined.Edit, "Endre lista") }
                }
            }
            if (kategorier.isNotEmpty()) item(key = "kategorier") {
                Row(Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(selected = filter == null, onClick = { kategori = null }, label = { Text("Alle") })
                    kategorier.forEach { k -> FilterChip(selected = k == filter, onClick = { kategori = if (k == filter) null else k }, label = { Text(k) }) }
                }
            }
            if (paaLista.isEmpty()) item(key = "tomt") { Tomt() }
            items(vises, key = { it.id }) { o -> OnskeRad(o, poeng, hard, idag) { onOnske(o.id) } }
            if (fatt.isNotEmpty()) {
                item(key = "fatt") {
                    Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).clickable { visFatt = !visFatt }.heightIn(min = 48.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("Fått (${fatt.size})", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                        Icon(if (visFatt) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown, if (visFatt) "Skjul det du har fått" else "Vis det du har fått")
                    }
                }
                if (visFatt) items(fatt, key = { it.id }) { o -> OnskeRad(o, poeng, hard, idag) { onOnske(o.id) } }
            }
        }
    }
    arkListe?.let { id -> ListeArk(lister.firstOrNull { it.id == id }, id, onLagret = { velg(id) }) { arkListe = null } }
}

/** Langtidspoengene fra Vaner og dagene på rad fra 75 Hard. */
@Composable
fun TallRad(idag: LocalDate) {
    val poeng by Vaner.poeng.collectAsStateWithLifecycle()
    val utenVaner by Vaner.finnesIkke.collectAsStateWithLifecycle()
    val hard by Hard75.hard.collectAsStateWithLifecycle()
    val utenHard by Hard75.finnesIkke.collectAsStateWithLifecycle()
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Tall(Icons.Outlined.StarOutline, poeng?.let(::saldoTekst) ?: "–", "langtidspoeng",
            if (poeng != null) "Fra Vaner" else if (utenVaner) "Ingen poeng i Vaner ennå" else "Venter på Vaner", Modifier.weight(1f))
        val h = hard; val rad = h?.takeIf { it.start != null }?.paRad(idag)
        Tall(Icons.Outlined.LocalFireDepartment, rad?.toString() ?: "–", if (rad == 1) "dag på rad" else "dager på rad", when {
            h?.start != null -> h.dagNr(idag)?.let { "Dag $it av ${h.lengde} i 75 Hard" } ?: "Fra 75 Hard"
            h != null || utenHard -> "Ikke startet i 75 Hard"
            else -> "Venter på 75 Hard"
        }, Modifier.weight(1f))
    }
}

@Composable
private fun Tall(ikon: ImageVector, tall: String, hva: String, under: String, modifier: Modifier) {
    val p = LocalPalett.current
    Surface(modifier.fillMaxHeight().semantics(mergeDescendants = true) {}, shape = RoundedCornerShape(16.dp), color = p.kort, contentColor = p.tekst) {
        Column(Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(ikon, null, Modifier.size(22.dp), tint = p.aksent2)
                Spacer(Modifier.width(6.dp))
                Text(tall, style = MaterialTheme.typography.headlineMedium)
            }
            Text(hva, style = MaterialTheme.typography.titleSmall)
            Text(under, style = MaterialTheme.typography.bodySmall, color = p.dempet)
        }
    }
}

@Composable
private fun OnskeRad(o: Onske, poeng: Int?, hard: Hard?, idag: LocalDate, onApne: () -> Unit) {
    val p = LocalPalett.current
    val apneLenke = rememberApneLenke()
    Surface(shape = RoundedCornerShape(16.dp), color = p.kort, contentColor = p.tekst, onClick = onApne, modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
            OnskeBilde(o.bilde, null, Modifier.size(76.dp).clip(RoundedCornerShape(12.dp)))
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(o.visNavn, style = MaterialTheme.typography.titleMedium)
                val under = listOfNotNull(o.kategori.trim().takeIf { it.isNotEmpty() }, o.pris?.let(::prisTekst)).joinToString(" · ")
                if (under.isNotEmpty()) Text(under, style = MaterialTheme.typography.bodyMedium, color = p.dempet)
                if (o.fatt != null) Text("Fått ${datoTekst(o.fatt)}", style = MaterialTheme.typography.bodySmall, color = p.aksent2)
                else if (o.klar(poeng, hard, idag)) Text("Klar! Unn deg den", style = MaterialTheme.typography.titleSmall, color = p.aksent2)
                else BelonningFremdrift(o, poeng, hard, idag)
            }
            if (helLenke(o.lenke) != null) IconButton(onClick = { apneLenke(o.lenke) }) { Icon(Icons.AutoMirrored.Outlined.OpenInNew, "Åpne lenken til ${o.visNavn}", tint = p.aksent2) }
        }
    }
}

/** Hvor langt hun er kommet mot belønningen: én strek per krav. Aldri rødt, og ikke noe om at det går for sakte. */
@Composable
fun BelonningFremdrift(o: Onske, poeng: Int?, hard: Hard?, idag: LocalDate) {
    o.poeng?.let { Strek((poeng ?: 0).coerceAtLeast(0), it, "poeng") }
    o.dager?.let { maal ->
        val naadd = hard?.naadd(maal, o.dagerFra ?: idag, idag) == true
        Strek(if (naadd) maal else (hard?.paRad(idag) ?: 0).coerceAtMost(maal), maal, "dager på rad")
    }
}

@Composable
private fun Strek(naa: Int, maal: Int, hva: String) {
    val p = LocalPalett.current
    Column(Modifier.padding(top = 2.dp)) {
        Text("${minOf(naa, maal)} av $maal $hva", style = MaterialTheme.typography.bodySmall, color = p.dempet)
        Box(Modifier.padding(top = 3.dp).fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(p.kort2)) {
            Box(Modifier.fillMaxHeight().fillMaxWidth((naa.toFloat() / maal).coerceIn(0f, 1f)).background(p.aksent2, RoundedCornerShape(3.dp)))
        }
    }
}

/** Bildet av ønsket. Uten bilde: pergamentrullen fra ikonet. */
@Composable
fun OnskeBilde(id: String, beskrivelse: String?, modifier: Modifier, skala: ContentScale = ContentScale.Crop) {
    val ctx = LocalContext.current.applicationContext
    val bilde by produceState<android.graphics.Bitmap?>(null, id) { value = null; if (id.isNotEmpty()) value = Bilder.last(ctx, id) }
    Box(modifier.background(LocalPalett.current.kort2), contentAlignment = Alignment.Center) {
        val b = bilde
        if (b != null) Image(b.asImageBitmap(), beskrivelse, Modifier.fillMaxSize(), contentScale = skala) else Pergament(44.dp)
    }
}

/** Pergamentrull med skriftlinjer og segl, i temaets farger. */
@Composable
fun Pergament(storrelse: Dp, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Canvas(modifier.size(storrelse)) {
        val e = size.minDimension / 100f
        fun boks(x: Float, y: Float, b: Float, h: Float, r: Float, farge: Color) = drawRoundRect(farge, Offset(x * e, y * e), Size(b * e, h * e), CornerRadius(r * e))
        rotate(-10f) {
            boks(24f, 20f, 52f, 60f, 5f, p.tekst.copy(alpha = 0.85f))
            boks(16f, 12f, 68f, 15f, 7f, p.dempet); boks(16f, 74f, 68f, 15f, 7f, p.dempet)
            boks(32f, 36f, 36f, 5f, 2f, p.kort2); boks(32f, 46f, 36f, 5f, 2f, p.kort2); boks(32f, 56f, 20f, 5f, 2f, p.kort2)
            drawCircle(p.aksent, 10f * e, Offset(65f * e, 63f * e))
        }
    }
}

@Composable
private fun Tomt() {
    val p = LocalPalett.current
    Surface(shape = RoundedCornerShape(20.dp), color = p.kort, contentColor = p.tekst, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(24.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Pergament(84.dp)
                if (LocalPynt.current) PyntFigur(Figur.CHIBI_FLAGGERMUS, 44.dp)
            }
            Text("Hva ønsker du deg?", style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center)
            Text("Trykk «Nytt ønske» og skriv det ned.", style = MaterialTheme.typography.bodyMedium, color = p.dempet, textAlign = TextAlign.Center)
        }
    }
}

/** Ny liste, eller navnet på en som finnes. Navnet lagres mens hun skriver når lista finnes fra før. */
@Composable
private fun ListeArk(l: Liste?, id: String, onLagret: () -> Unit, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    // Bare det som gjaldt da arket ble åpnet: lagres navnet mens hun skriver, skal ikke arket bytte utseende.
    val finnes = rememberSaveable(id) { l != null }
    var navn by rememberSaveable(id) { mutableStateOf(l?.navn ?: "") }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp).padding(bottom = 28.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (finnes) "Endre lista" else "Ny liste", style = MaterialTheme.typography.titleLarge)
            OutlinedTextField(navn, { navn = it; if (finnes) Handling.settListe(ctx, id, it) }, label = { Text("Navn på lista") }, singleLine = true,
                keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth())
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                if (finnes && l != null) TextButton(onClick = { onLukk(); Handling.slettListe(ctx, l) }) { Text("Slett lista og ønskene i den") }
                Spacer(Modifier.weight(1f))
                Button(enabled = navn.isNotBlank(), onClick = { Handling.settListe(ctx, id, navn); onLagret(); onLukk() }) { Text(if (finnes) "Ferdig" else "Lag lista") }
            }
        }
    }
}

private val DATO = java.time.format.DateTimeFormatter.ofPattern("d. MMMM yyyy", no.sparhell.felles.Norsk)
fun datoTekst(d: LocalDate): String = d.format(DATO)

/** Åpner lenken i nettleseren. */
@Composable
fun rememberApneLenke(): (String) -> Unit {
    val uri = LocalUriHandler.current
    return { l -> helLenke(l)?.let { a -> runCatching { uri.openUri(a) }.onFailure { visAngre("Fant ingen nettleser på telefonen", null) } } }
}
