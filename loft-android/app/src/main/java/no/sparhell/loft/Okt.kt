@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import java.time.Duration
import java.time.Instant
import java.time.format.DateTimeFormatter

private val DatoFormat = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)

/** Hviletimeren: tidspunktet (millisekunder) hvilen er ferdig. Null = ingen hvile. */
object Hvile {
    val slutt = MutableStateFlow<Long?>(null)
    fun start(sek: Int) { slutt.value = if (sek > 0) System.currentTimeMillis() + sek * 1000L else null }
}

fun varighet(okt: Okt): String {
    val fra = runCatching { Instant.parse(okt.start) }.getOrNull() ?: return ""
    val til = okt.slutt?.let { runCatching { Instant.parse(it) }.getOrNull() } ?: Instant.now()
    val min = Duration.between(fra, til).toMinutes()
    return if (min >= 60) "${min / 60} t ${min % 60} min" else "$min min"
}

/** Fanen Økt: pågående økt, eller knapp for å starte, og historikken under. */
@Composable
fun OktFane(onVisOkt: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val aktiv = d.aktivOkt
    if (aktiv != null) { AktivOktSkjerm(aktiv, d); return }

    Scaffold(
        topBar = { Topp("Økt") },
        floatingActionButton = {
            ExtendedFloatingActionButton(
                onClick = { Lager.startOkt(ctx) },
                icon = { Icon(Icons.Filled.PlayArrow, null) },
                text = { Text("Start økt") },
            )
        },
    ) { innrykk ->
        val historikk = d.ferdigeOkter.reversed()
        LazyColumn(Modifier.padding(innrykk).fillMaxSize(), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 96.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { SpillKort(d) }
            if (historikk.isEmpty()) item {
                Text(
                    "Ingen økter ennå. Trykk «Start økt» og legg til øvelsene du gjør.",
                    style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
            } else item { Text("Tidligere økter", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 8.dp)) }
            items(historikk, key = { it.id }) { k ->
                Card(onClick = { onVisOkt(k.id) }, modifier = Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(k.dato.format(DatoFormat).replaceFirstChar { it.uppercase() }, style = MaterialTheme.typography.titleSmall)
                        Text(
                            k.ovelser.joinToString(", ") { d.ovelse(it.ovelseId)?.navn ?: "Øvelse" },
                            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Text("${varighet(k)} · ${tonnTekst(totaltKg(listOf(k)))}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
    }
}

/** Økta som pågår: øvelsene med sett, hviletimer, legg til øvelse og Ferdig. Alt lagres med en gang. */
@Composable
fun AktivOktSkjerm(okt: Okt, d: Data) {
    val ctx = LocalContext.current.applicationContext
    var velgOvelse by remember { mutableStateOf(false) }
    var tid by remember { mutableStateOf(varighet(okt)) }
    LaunchedEffect(okt.id) { while (true) { tid = varighet(okt); delay(30_000) } }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Column { Text("Økt i gang"); Text(tid, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant) } },
                actions = {
                    ClaudeKnapp("Økt i gang", Modifier.padding(end = 4.dp))
                    var meny by remember { mutableStateOf(false) }
                    Box {
                        IconButton(onClick = { meny = true }) { Icon(Icons.Outlined.MoreVert, "Flere valg") }
                        DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
                            DropdownMenuItem(
                                text = { Text("Forkast økta") },
                                leadingIcon = { Icon(Icons.Outlined.Delete, null) },
                                onClick = {
                                    meny = false
                                    Lager.settOktSlettet(ctx, okt.id, true)
                                    Hvile.slutt.value = null
                                    Bobler.angre("Økta er forkastet") { Lager.settOktSlettet(ctx, okt.id, false) }
                                },
                            )
                        }
                    }
                },
            )
        },
        bottomBar = {
            Surface(tonalElevation = 3.dp) {
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    HvileVisning(d.innst.hviletid)
                    Spacer(Modifier.weight(1f))
                    Button(onClick = {
                        Lager.ferdigOkt(ctx, okt.id)
                        Hvile.slutt.value = null
                        val ferdig = Lager.last(ctx).okter.first { it.id == okt.id }
                        Bobler.vis(Boble("Økta er lagret", "${ferdig.ovelser.size} øvelser · ${tonnTekst(totaltKg(listOf(ferdig)))}"))
                    }) { Icon(Icons.Filled.Check, null); Spacer(Modifier.width(6.dp)); Text("Ferdig") }
                }
            }
        },
    ) { innrykk ->
        LazyColumn(Modifier.padding(innrykk).fillMaxSize().imePadding(), contentPadding = PaddingValues(12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            items(okt.ovelser.indices.toList(), key = { "${okt.id}-$it-${okt.ovelser[it].ovelseId}" }) { i ->
                OvelseIOkt(okt, i, d)
            }
            item {
                OutlinedButton(onClick = { velgOvelse = true }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Filled.Add, null); Spacer(Modifier.width(6.dp)); Text("Øvelse")
                }
            }
        }
    }
    if (velgOvelse) VelgOvelseArk(d, onVelg = { id -> velgOvelse = false; Lager.leggTilOvelse(ctx, okt.id, id) }, onLukk = { velgOvelse = false })
}

/** Hviletimeren nederst. Trykk for å stoppe; +15 s forlenger. */
@Composable
fun HvileVisning(standard: Int) {
    val slutt by Hvile.slutt.collectAsStateWithLifecycle()
    var naa by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(slutt) { while (slutt != null) { naa = System.currentTimeMillis(); delay(500) } }
    val s = slutt
    if (s == null) {
        AssistChip(onClick = { Hvile.start(standard) }, label = { Text("Hvile ${sekTekst(standard)}") }, leadingIcon = { Icon(Icons.Outlined.Timer, null) })
        return
    }
    val igjen = ((s - naa) / 1000).toInt()
    if (igjen <= 0) {
        AssistChip(onClick = { Hvile.slutt.value = null }, label = { Text("Hvilen er ferdig") }, leadingIcon = { Icon(Icons.Filled.Check, null) })
    } else Row(verticalAlignment = Alignment.CenterVertically) {
        FilterChip(selected = true, onClick = { Hvile.slutt.value = null }, label = { Text("Hvile ${sekTekst(igjen)}") }, leadingIcon = { Icon(Icons.Outlined.Timer, null) })
        TextButton(onClick = { Hvile.slutt.value = s + 15_000 }) { Text("+15 s") }
    }
}

fun sekTekst(sek: Int): String = "${sek / 60}:${(sek % 60).toString().padStart(2, '0')}"

/** Én øvelse i økta: navn, illustrasjon og settene (Forrige, kg, reps, hake). */
@Composable
fun OvelseIOkt(okt: Okt, indeks: Int, d: Data) {
    val ctx = LocalContext.current.applicationContext
    val oo = okt.ovelser[indeks]
    val ovelse = d.ovelse(oo.ovelseId)
    val forrige = remember(oo.ovelseId, d.ferdigeOkter.size) { sisteSett(d, oo.ovelseId, okt.id) }
    val maal = ovelse?.maal ?: Maal.KG_REPS

    fun endreSett(j: Int, f: (Sett) -> Sett) = Lager.endreOkt(ctx, okt.id) { k ->
        k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks) o else o.copy(sett = o.sett.mapIndexed { jj, s -> if (jj == j) f(s) else s }) })
    }

    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (ovelse != null) OvelseBilde(ovelse, Modifier.size(44.dp))
                Spacer(Modifier.width(10.dp))
                Text(ovelse?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                IconButton(onClick = {
                    val foer = okt.ovelser
                    Lager.endreOkt(ctx, okt.id) { k -> k.copy(ovelser = k.ovelser.filterIndexed { i, _ -> i != indeks }) }
                    Bobler.angre("${ovelse?.navn ?: "Øvelsen"} er tatt ut av økta") { Lager.endreOkt(ctx, okt.id) { it.copy(ovelser = foer) } }
                }) { Icon(Icons.Outlined.Delete, "Ta ${ovelse?.navn ?: "øvelsen"} ut av økta") }
            }
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text("Sett", Modifier.width(36.dp), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("Forrige", Modifier.weight(1f), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                if (maal == Maal.KG_REPS) Text("kg", Modifier.width(72.dp), textAlign = TextAlign.Center, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(if (maal == Maal.TID) "Sek" else "Reps", Modifier.width(64.dp), textAlign = TextAlign.Center, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.width(48.dp))
            }
            oo.sett.forEachIndexed { j, s ->
                val f = forrige.getOrNull(j)
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text("${j + 1}", Modifier.width(36.dp), style = MaterialTheme.typography.bodyLarge)
                    Text(
                        when {
                            f == null -> "–"
                            maal == Maal.KG_REPS -> "${kgTekst(f.kg)} × ${f.reps}"
                            maal == Maal.TID -> sekTekst(f.sek)
                            else -> "${f.reps}"
                        },
                        Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    if (maal == Maal.KG_REPS) TallFelt(
                        verdi = if (s.kg == 0.0) "" else kgTekst(s.kg), hint = f?.let { kgTekst(it.kg) } ?: "kg", desimal = true,
                        beskrivelse = "kg i sett ${j + 1}", modifier = Modifier.width(72.dp),
                    ) { t -> endreSett(j) { it.copy(kg = t.replace(',', '.').toDoubleOrNull() ?: 0.0) } }
                    TallFelt(
                        verdi = if (maal == Maal.TID) (if (s.sek == 0) "" else "${s.sek}") else (if (s.reps == 0) "" else "${s.reps}"),
                        hint = f?.let { if (maal == Maal.TID) "${it.sek}" else "${it.reps}" } ?: if (maal == Maal.TID) "sek" else "reps",
                        desimal = false, beskrivelse = "${if (maal == Maal.TID) "sekunder" else "reps"} i sett ${j + 1}", modifier = Modifier.width(64.dp),
                    ) { t -> endreSett(j) { if (maal == Maal.TID) it.copy(sek = t.toIntOrNull() ?: 0) else it.copy(reps = t.toIntOrNull() ?: 0) } }
                    IconToggleButton(
                        checked = s.ferdig,
                        onCheckedChange = { haket ->
                            // Tomt felt med «forrige» som hint: bruk forrige gang når hun haker av uten å skrive.
                            endreSett(j) { x ->
                                var y = x.copy(ferdig = haket)
                                if (haket && f != null) {
                                    if (y.kg == 0.0 && maal == Maal.KG_REPS) y = y.copy(kg = f.kg)
                                    if (y.reps == 0 && maal != Maal.TID) y = y.copy(reps = f.reps)
                                    if (y.sek == 0 && maal == Maal.TID) y = y.copy(sek = f.sek)
                                }
                                y
                            }
                            if (haket) { Hvile.start(d.innst.hviletid); feirRekorder(ctx, okt.id) }
                        },
                        modifier = Modifier.size(48.dp),
                    ) {
                        Icon(
                            Icons.Filled.Check, if (s.ferdig) "Sett ${j + 1} ferdig" else "Hak av sett ${j + 1}",
                            tint = if (s.ferdig) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outlineVariant,
                        )
                    }
                }
            }
            TextButton(onClick = {
                Lager.endreOkt(ctx, okt.id) { k ->
                    k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks) o else o.copy(sett = o.sett + (o.sett.lastOrNull()?.copy(ferdig = false) ?: Sett())) })
                }
            }) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(4.dp)); Text("Sett") }
        }
    }
}

/** Et lite tallfelt som lagrer mens hun skriver. */
@Composable
fun TallFelt(verdi: String, hint: String, desimal: Boolean, beskrivelse: String, modifier: Modifier = Modifier, onEndre: (String) -> Unit) {
    var tekst by remember { mutableStateOf(verdi) }
    // Endres verdien utenfra (angre, synk fra den andre telefonen), vis den – men ikke midt i «42,» mens hun skriver.
    LaunchedEffect(verdi) {
        val a = tekst.replace(',', '.').toDoubleOrNull() ?: 0.0
        val b = verdi.replace(',', '.').toDoubleOrNull() ?: 0.0
        if (a != b) tekst = verdi
    }
    OutlinedTextField(
        value = tekst,
        onValueChange = { ny ->
            val renset = ny.filter { it.isDigit() || (desimal && (it == ',' || it == '.')) }.take(6)
            tekst = renset; onEndre(renset)
        },
        placeholder = { Text(hint, style = MaterialTheme.typography.bodyMedium) },
        singleLine = true,
        textStyle = MaterialTheme.typography.bodyLarge.copy(textAlign = TextAlign.Center),
        keyboardOptions = KeyboardOptions(keyboardType = if (desimal) KeyboardType.Decimal else KeyboardType.Number),
        modifier = modifier.padding(horizontal = 2.dp).semanticsBeskrivelse(beskrivelse),
    )
}

fun Modifier.semanticsBeskrivelse(t: String): Modifier = this.semantics { contentDescription = t }

/** Sjekker om de avhakede settene i økta gir nye rekorder, og feirer den viktigste. */
fun feirRekorder(ctx: Context, oktId: String) {
    val d = Lager.last(ctx)
    val okt = d.okter.firstOrNull { it.id == oktId } ?: return
    val feiret = ctx.getSharedPreferences("feiret", Context.MODE_PRIVATE)
    val nye = nyeRekorder(d, okt).filter { r -> !feiret.getBoolean("$oktId:${r.ovelseId}:${r.type}:${r.verdi}", false) }
    val r = nye.firstOrNull() ?: return
    nye.forEach { x -> feiret.edit().putBoolean("$oktId:${x.ovelseId}:${x.type}:${x.verdi}", true).apply() }
    val f = d.innst.feiring
    val navn = d.ovelse(r.ovelseId)?.navn?.lowercase(Norsk) ?: "øvelsen"
    Bobler.vis(Boble(rekordTekst(r, navn), if (f.xp) "+$XP_PER_REKORD XP" else null, rekord = true))
    if (f.konfetti) Bobler.konfetti.value = System.currentTimeMillis()
}

/** Arket for å velge øvelse til økta. Søk, eller lag en ny rett herfra (bare navnet trengs). */
@Composable
fun VelgOvelseArk(d: Data, onVelg: (String) -> Unit, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var sok by remember { mutableStateOf("") }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            OutlinedTextField(sok, { sok = it }, label = { Text("Søk eller skriv en ny øvelse") }, singleLine = true, modifier = Modifier.fillMaxWidth())
            val treff = d.synligeOvelser.filter { it.navn.contains(sok.trim(), ignoreCase = true) }
            LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp)) {
                if (sok.isNotBlank() && treff.none { it.navn.equals(sok.trim(), ignoreCase = true) }) item {
                    ListItem(
                        headlineContent = { Text("Ny øvelse: ${sok.trim()}") },
                        leadingContent = { Icon(Icons.Filled.Add, null) },
                        modifier = Modifier.clickable {
                            val ny = Ovelse(navn = sok.trim().replaceFirstChar { it.uppercase() })
                            Lager.lagreOvelse(ctx, ny); onVelg(ny.id)
                        },
                    )
                }
                items(treff, key = { it.id }) { o ->
                    ListItem(
                        headlineContent = { Text(o.navn) },
                        supportingContent = { Text(listOf(o.gruppe, o.utstyr).filter { it.isNotBlank() }.joinToString(" · ")) },
                        leadingContent = { OvelseBilde(o, Modifier.size(40.dp)) },
                        modifier = Modifier.clickable { onVelg(o.id) },
                    )
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

/** En ferdig økt fra historikken. Kan slettes (med angre). */
@Composable
fun VisOktSkjerm(id: String, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val k = d.okter.firstOrNull { it.id == id && !it.slettet } ?: run { LaunchedEffect(Unit) { onTilbake() }; return }
    Scaffold(topBar = {
        TopAppBar(
            title = { Text(k.dato.format(DatoFormat).replaceFirstChar { it.uppercase() }) },
            navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            actions = {
                IconButton(onClick = {
                    Lager.settOktSlettet(ctx, k.id, true); onTilbake()
                    Bobler.angre("Økta er slettet") { Lager.settOktSlettet(ctx, k.id, false) }
                }) { Icon(Icons.Outlined.Delete, "Slett økta") }
            },
        )
    }) { innrykk ->
        LazyColumn(Modifier.padding(innrykk).fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            item { Text("${varighet(k)} · ${tonnTekst(totaltKg(listOf(k)))}", color = MaterialTheme.colorScheme.onSurfaceVariant) }
            items(k.ovelser) { o ->
                val ov = d.ovelse(o.ovelseId)
                Card(Modifier.fillMaxWidth(), shape = RoundedCornerShape(12.dp)) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(ov?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium)
                        o.sett.forEachIndexed { j, s ->
                            Text(
                                "${j + 1}.  " + when (ov?.maal ?: Maal.KG_REPS) {
                                    Maal.KG_REPS -> "${kgTekst(s.kg)} kg × ${s.reps}"
                                    Maal.TID -> sekTekst(s.sek)
                                    Maal.REPS -> "${s.reps} reps"
                                },
                                style = MaterialTheme.typography.bodyLarge,
                            )
                        }
                    }
                }
            }
        }
    }
}
