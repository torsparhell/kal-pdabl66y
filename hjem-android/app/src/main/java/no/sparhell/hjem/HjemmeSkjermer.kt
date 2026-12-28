package no.sparhell.hjem

import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.addPathNodes
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import no.sparhell.hjem.rn.FlisActivity
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

// «Kalenderen» og «Hjemme» på forsiden, og sidene «Huset» og «Sparing» (Tor 22.12.2026: «Og skissene er gode bygg det»).
// Innholdet er det samme som HusetView og SparingView på iPhone (hjem-ios/Hjem/Seksjoner.swift).

private val Gronn = Color(0xFF2E9E4F)
private val Oransje = Color(0xFFFF9500)

/** Dra ned for å oppdatere. Av på veggskjerm og e-ink, som er uendret. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun Oppdaterbar(pa: Boolean, henter: Boolean, oppdater: () -> Unit, innhold: @Composable () -> Unit) {
    if (pa) PullToRefreshBox(isRefreshing = henter, onRefresh = oppdater, modifier = Modifier.fillMaxSize()) { innhold() } else innhold()
}

// ---------- forsiden ----------

@Composable
fun KalenderRader(rader: List<KalenderRad>, aapne: (Hendelse) -> Unit) {
    GliRader(rader, { it.id }, rolig = false) { _, r ->
        val h = r.h
        Row(Modifier.fillMaxWidth().clickable { aapne(h) }.heightIn(min = 52.dp).padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(r.naar, Modifier.widthIn(min = 76.dp).padding(end = 12.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            Box(Modifier.size(4.dp, 26.dp).background(Color(h.farge), RoundedCornerShape(2.dp)))
            Text(h.tittel, Modifier.padding(start = 14.dp).weight(1f))
        }
    }
}

@Composable
fun HjemmeRader(d: HjemmeData, aapne: (String) -> Unit) {
    HjemmeRad("Huset", d.husetStatus) { aapne(HjemmeData.HUSET) }
    HorizontalDivider(Modifier.padding(start = 16.dp))
    HjemmeRad("Sparing", d.sparingStatus) { aapne(HjemmeData.SPARING) }
}

/** Åpner siden der fliser velges, lages og sendes til iPaden (rn/FlisActivity.kt) */
@Composable
fun FliserTilIpaden() {
    val ctx = LocalContext.current
    HjemmeRad("Fliser til iPaden", "") { ctx.startActivity(Intent(ctx, FlisActivity::class.java)) }
}

@Composable
private fun HjemmeRad(navn: String, status: String, aapne: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = aapne).heightIn(min = 56.dp).padding(start = 16.dp, end = 8.dp, top = 8.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(navn, style = MaterialTheme.typography.bodyLarge)
        Text(status, Modifier.weight(1f).padding(start = 16.dp), textAlign = androidx.compose.ui.text.style.TextAlign.End,
            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

// ---------- felles for sidene ----------

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Side(tittel: String, henter: Boolean, oppdater: () -> Unit, lukk: () -> Unit, innhold: LazyListScope.() -> Unit) {
    BackHandler(onBack = lukk)
    Scaffold(topBar = {
        TopAppBar(
            title = { Text(tittel) },
            navigationIcon = { IconButton(onClick = lukk) { Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "Tilbake") } },
        )
    }) { pad ->
        Box(Modifier.padding(pad)) {
            Oppdaterbar(true, henter, oppdater) {
                // Litt luft nederst, så angre-boblen ikke dekker siste rad
                LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 88.dp), content = innhold)
            }
        }
    }
}

private fun LazyListScope.overskrift(tittel: String, knapp: (@Composable () -> Unit)? = null) = item(key = "o-$tittel") {
    Row(Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(tittel, Modifier.weight(1f), style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary)
        knapp?.invoke()
    }
}

@Composable
private fun Kort(innhold: @Composable () -> Unit) = Card(
    Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerHigh),
) { Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) { innhold() } }

/** Rolig beskjed øverst på siden når henting feilet. Det som sto der, blir stående under. */
private fun LazyListScope.hentefeil(tittel: String, tekst: String?, prov: () -> Unit) {
    if (tekst == null) return
    item(key = "feil") {
        Card(Modifier.fillMaxWidth(), colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceVariant)) {
            Row(Modifier.padding(start = 16.dp, end = 4.dp, top = 8.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(tittel, style = MaterialTheme.typography.titleSmall)
                    Text(tekst, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                TextButton(onClick = prov) { Text("Prøv igjen") }
            }
        }
    }
}

private fun LazyListScope.henter(tekst: String) = item(key = "henter") {
    Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
        Text(tekst, Modifier.padding(start = 12.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

// ---------- Huset ----------

@Composable
fun HusetSkjerm(d: HjemmeData, lukk: () -> Unit) {
    LaunchedEffect(Unit) { d.hentSide(HjemmeData.HUSET) }   // ferske lys hver gang siden åpnes
    BoxWithConstraints {
        val kolonner = (maxWidth / 200.dp).toInt().coerceIn(2, 5)
        Side("Huset", d.drar, { d.dra(HjemmeData.HUSET) }, lukk) {
            hentefeil("Får ikke kontakt med Home Assistant", d.haFeil) { d.dra(HjemmeData.HUSET) }
            if (d.haIkkeOppsatt) {
                item { Text("Home Assistant er ikke koblet til.", Modifier.padding(16.dp), color = MaterialTheme.colorScheme.onSurfaceVariant) }
            } else if (d.ha == null) {
                if (d.haFeil == null) henter("Henter huset")
            } else {
                overskrift("Lys") {
                    TextButton(onClick = { d.alleLysAv() }, enabled = d.lys.any { it.pa }) { Text("Alle av") }
                }
                if (d.lys.isEmpty()) item(key = "ingen-lys") { Kort { Text("Fant ingen lys.", color = MaterialTheme.colorScheme.onSurfaceVariant) } }
                d.lys.chunked(kolonner).forEach { rad ->
                    item(key = "lys-" + rad.first().id) {
                        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min).padding(bottom = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            rad.forEach { x -> LysKnapp(x, Modifier.weight(1f).fillMaxHeight()) { d.veksleLys(x) } }
                            repeat(kolonner - rad.size) { Spacer(Modifier.weight(1f)) }
                        }
                    }
                }
                overskrift("Støvsuger")
                item(key = "stovsuger") { Kort { Stovsuger(d) } }
                overskrift("Musikk")
                item(key = "musikk") { Kort { Musikk(d) } }
            }
        }
    }
}

@Composable
private fun LysKnapp(x: HAEntitet, modifier: Modifier, veksle: () -> Unit) {
    val haptikk = LocalHapticFeedback.current
    val lyst = MaterialTheme.colorScheme.surface.luminance() > 0.5f
    val bakgrunn = when {
        !x.pa -> MaterialTheme.colorScheme.surfaceContainerHigh
        lyst -> Color(0xFFFBE9B0)
        else -> Color(0xFF4F431C)
    }
    Surface(
        modifier.heightIn(min = 92.dp).toggleable(value = x.pa, enabled = !x.utilgjengelig, role = Role.Switch) {
            haptikk.performHapticFeedback(HapticFeedbackType.LongPress); veksle()
        }.semantics { stateDescription = lysTekst(x) },
        shape = RoundedCornerShape(12.dp), color = bakgrunn,
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(if (x.pa) Ikoner.LysPaa else Ikoner.LysAv, null, tint = if (x.pa) Color(0xFFF0B429) else MaterialTheme.colorScheme.onSurfaceVariant)
            Text(x.navn, fontWeight = FontWeight.Medium, color = MaterialTheme.colorScheme.onSurface)
            Text(lysTekst(x), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Stovsuger(d: HjemmeData) {
    val v = d.stovsuger
    if (v == null) { Text("Støvsugeren er ikke lagt inn i Home Assistant.", color = MaterialTheme.colorScheme.onSurfaceVariant); return }
    val aktiv = stovAktiv(v.state)
    val kan = !v.utilgjengelig && "vacuum" !in d.iGang
    Text(stovTekst(v))
    FlowRow(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Button(onClick = { d.stovsuger(if (aktiv) "return_to_base" else "start") }, enabled = kan) { Text(if (aktiv) "Send hjem" else "Start") }
        if (v.state == "cleaning") OutlinedButton(onClick = { d.stovsuger("pause") }, enabled = kan) { Text("Pause") }
        OutlinedButton(onClick = { d.stovsuger("locate") }, enabled = kan) { Text("Finn den") }
    }
}

@Composable
private fun Musikk(d: HjemmeData) {
    val m = d.musikk
    if (m == null) { Text("Fant ingen høyttaler.", color = MaterialTheme.colorScheme.onSurfaceVariant); return }
    val spiller = m.state == "playing"
    val iBruk = spiller || m.state == "paused"
    val kan = !m.utilgjengelig && "media_player" !in d.iGang
    Row(verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(m.tekst("media_title") ?: m.navn)
            Text(
                m.tekst("media_artist") ?: when { m.utilgjengelig -> "Svarer ikke"; spiller -> "Spiller"; m.state == "paused" -> "Pause"; else -> "Ingenting spilles" },
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (iBruk) IconButton(onClick = { d.musikk("media_previous_track") }, enabled = kan) { Icon(Ikoner.Forrige, "Forrige") }
        FilledTonalIconButton(onClick = { d.musikk("media_play_pause") }, enabled = kan, modifier = Modifier.size(48.dp)) {
            Icon(if (spiller) Ikoner.Pause else Icons.Filled.PlayArrow, if (spiller) "Pause" else "Spill av")
        }
        if (iBruk) IconButton(onClick = { d.musikk("media_next_track") }, enabled = kan) { Icon(Ikoner.Neste, "Neste") }
    }
    if (iBruk) {
        val fra = (m.tall("volume_level") ?: 0.3).toFloat()
        var volum by remember(m.id, fra) { mutableStateOf(fra) }
        Row(Modifier.padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Volum", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Slider(volum, { volum = it }, Modifier.weight(1f).padding(start = 12.dp).semantics { contentDescription = "Volum" }, enabled = !m.utilgjengelig,
                onValueChangeFinished = { d.musikk("volume_set", volum.toDouble()) })
        }
    }
}

// ---------- Sparing ----------

@Composable
fun SparingSkjerm(d: HjemmeData, slett: (Sparemal) -> Unit, lukk: () -> Unit) {
    LaunchedEffect(Unit) { if (d.sparing == null) d.hentSide(HjemmeData.SPARING) }
    var visSkjema by rememberSaveable { mutableStateOf(false) }
    val aapne = { m: Sparemal? ->
        // Et utkast til det samme målet tas fram igjen
        val u = d.malUtkast
        if (u == null || (if (m == null) !u.ny else u.id != m.id)) {
            d.malUtkast = if (m == null) MalUtkast(java.util.UUID.randomUUID().toString(), true, "", "alle", "", null)
            else MalUtkast(m.id, false, m.navn, m.konto, belopTekst(m.belop), m.dato)
        }
        visSkjema = true
    }
    Side("Sparing", d.drar, { d.dra(HjemmeData.SPARING) }, lukk) {
        hentefeil("Fikk ikke hentet sparingen", d.sparingFeil) { d.dra(HjemmeData.SPARING) }
        val s = d.sparing
        if (s == null) {
            if (d.sparingFeil == null) henter("Henter sparingen")
        } else {
            item(key = "sum") {
                Column(Modifier.padding(start = 4.dp, bottom = 8.dp)) {
                    Text(Penger.kr(s.total), style = MaterialTheme.typography.headlineLarge, fontWeight = FontWeight.Bold)
                    val mnd = s.sisteManed
                    Text("Sparekontoene · ${if (mnd >= 0) "+" else ""}${Penger.kort(mnd)} siste måned", color = if (mnd >= 0) Gronn else Oransje)
                }
            }
            if (s.historikk.size > 1) {
                overskrift("Siste år")
                item(key = "graf") { Kort { SparingGraf(s.historikk) } }
            }
            overskrift("Kontoer")
            item(key = "kontoer") {
                Kort {
                    if (s.kontoer.isEmpty()) Text("Ingen sparekontoer.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    s.kontoer.forEach { k ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
                            Text(k.navn, Modifier.weight(1f).padding(end = 12.dp))
                            Text(Penger.kr(k.saldo), fontWeight = FontWeight.SemiBold)
                        }
                    }
                }
            }
            overskrift("Sparemål") {
                TextButton(onClick = { aapne(null) }) { Icon(Icons.Filled.Add, null, Modifier.size(18.dp)); Text("Nytt", Modifier.padding(start = 6.dp)) }
            }
            item(key = "mal") {
                Kort {
                    if (d.mal.isEmpty()) Text("Ingen sparemål ennå.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    d.mal.forEachIndexed { i, m ->
                        if (i > 0) HorizontalDivider(Modifier.padding(vertical = 10.dp))
                        MalRad(m, s, endre = { aapne(m) }, slett = { slett(m) })
                    }
                }
            }
        }
    }
    if (visSkjema && d.malUtkast != null) MalArk(d) { visSkjema = false }
}

@Composable
private fun MalRad(m: Sparemal, s: SparingData, endre: () -> Unit, slett: () -> Unit) {
    val naa = s.saldo(m.konto)
    val v = vurder(m, naa, s.trend(m.konto), LocalDate.now())
    Column(Modifier.fillMaxWidth().clickable(onClickLabel = "Endre sparemålet", onClick = endre)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(m.visNavn, fontWeight = FontWeight.SemiBold)
                Text("${Penger.kort(naa)} av ${Penger.kort(m.belop)}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            IconButton(onClick = endre) { Icon(Icons.Filled.Edit, "Endre ${m.visNavn}", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
            IconButton(onClick = slett) { Icon(Icons.Filled.Delete, "Slett ${m.visNavn}", tint = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
        LinearProgressIndicator(progress = { andel(m, naa) }, modifier = Modifier.fillMaxWidth().padding(vertical = 6.dp), color = if (v.iRute) Gronn else Oransje)
        Text(v.tekst, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun SparingGraf(h: List<Sparepunkt>) {
    val min = h.minOf { it.sum }; val maks = h.maxOf { it.sum }
    val forst = h.first().dag.toEpochDay(); val sist = h.last().dag.toEpochDay()
    val graa = MaterialTheme.colorScheme.onSurfaceVariant
    val linje = MaterialTheme.colorScheme.outlineVariant
    val liten = MaterialTheme.typography.labelMedium
    val mnd = DateTimeFormatter.ofPattern("MMM yyyy", Dato.norsk)
    Text(Penger.kort(maks), style = liten, color = graa)
    Canvas(Modifier.fillMaxWidth().height(180.dp).padding(vertical = 4.dp).semantics {
        contentDescription = "Graf over sparingen siste år, fra ${Penger.kr(h.first().sum)} til ${Penger.kr(h.last().sum)}"
    }) {
        val spenn = (maks - min).takeIf { it > 0 } ?: 1.0
        val x = { p: Sparepunkt -> size.width * (p.dag.toEpochDay() - forst) / maxOf(1L, sist - forst) }
        val y = { p: Sparepunkt -> (size.height * (1 - (p.sum - min) / spenn)).toFloat() }
        drawLine(linje, Offset(0f, 0f), Offset(size.width, 0f)); drawLine(linje, Offset(0f, size.height), Offset(size.width, size.height))
        val strek = Path().apply { h.forEachIndexed { i, p -> if (i == 0) moveTo(x(p), y(p)) else lineTo(x(p), y(p)) } }
        val flate = Path().apply { addPath(strek); lineTo(size.width, size.height); lineTo(0f, size.height); close() }
        drawPath(flate, Gronn.copy(alpha = 0.18f))
        drawPath(strek, Gronn, style = Stroke(width = 2.5.dp.toPx(), cap = StrokeCap.Round))
    }
    Text(Penger.kort(min), style = liten, color = graa)
    Row(Modifier.fillMaxWidth().padding(top = 4.dp)) {
        Text(h.first().dag.format(mnd), Modifier.weight(1f), style = liten, color = graa)
        Text(h.last().dag.format(mnd), style = liten, color = graa)
    }
}

private fun belopTekst(v: Double) = if (v % 1.0 == 0.0) v.toLong().toString() else v.toString().replace('.', ',')

/** Nytt eller endret sparemål. «Avbryt» kaster det som er skrevet; Tilbake og sveip beholder utkastet til neste gang. */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
@Composable
private fun MalArk(d: HjemmeData, lukk: () -> Unit) {
    val u = d.malUtkast ?: return
    var velgDato by rememberSaveable { mutableStateOf(false) }
    val belop = lesBelop(u.belop)
    ModalBottomSheet(onDismissRequest = lukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp).navigationBarsPadding(),
            verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (u.ny) "Nytt sparemål" else "Endre sparemål", style = MaterialTheme.typography.titleLarge)
            OutlinedTextField(u.navn, { d.malUtkast = u.copy(navn = it) }, label = { Text("Navn") }, placeholder = { Text("For eksempel Platting") }, modifier = Modifier.fillMaxWidth())
            OutlinedTextField(u.belop, { d.malUtkast = u.copy(belop = it) }, label = { Text("Målbeløp (kr)") }, singleLine = true,
                isError = u.belop.isNotBlank() && belop == null, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth())
            Text("Konto", style = MaterialTheme.typography.titleSmall)
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                (listOf("alle" to "Alle sparekontoene") + d.sparing?.kontoer.orEmpty().map { it.id to it.navn }).forEach { (id, navn) ->
                    FilterChip(selected = u.konto == id, onClick = { d.malUtkast = u.copy(konto = id) }, label = { Text(navn) })
                }
            }
            Row(
                Modifier.fillMaxWidth().heightIn(min = 48.dp).toggleable(value = u.dato != null, role = Role.Switch) {
                    d.malUtkast = u.copy(dato = if (it) LocalDate.now().plusDays(180).toString() else null)
                },
                verticalAlignment = Alignment.CenterVertically,
            ) { Text("Har en dato", Modifier.weight(1f)); Switch(checked = u.dato != null, onCheckedChange = null) }
            val dato = u.dato?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
            if (dato != null) OutlinedButton(onClick = { velgDato = true }) {
                Text("Innen " + dato.format(DateTimeFormatter.ofPattern("d. MMMM yyyy", Dato.norsk)))
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                TextButton(onClick = { lukk(); d.malUtkast = null }) { Text("Avbryt") }
                Spacer(Modifier.width(8.dp))
                Button(enabled = belop != null && belop > 0, onClick = {
                    d.lagreMal(Sparemal(u.id, u.navn.trim(), u.konto, belop ?: 0.0, u.dato)); lukk(); d.malUtkast = null
                }) { Text("Lagre") }
            }
            if (velgDato && dato != null) {
                val valg = rememberDatePickerState(initialSelectedDateMillis = dato.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
                DatePickerDialog(
                    onDismissRequest = { velgDato = false },
                    confirmButton = {
                        TextButton(onClick = {
                            valg.selectedDateMillis?.let { d.malUtkast = u.copy(dato = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate().toString()) }
                            velgDato = false
                        }) { Text("Velg datoen") }
                    },
                    dismissButton = { TextButton(onClick = { velgDato = false }) { Text("Avbryt") } },
                ) { DatePicker(valg) }
            }
        }
    }
}

// ---------- ikoner som ikke er med i det lille ikonsettet (Googles Material-ikoner) ----------

private object Ikoner {
    private const val PAERE = "M9,21c0,0.55 0.45,1 1,1h4c0.55,0 1,-0.45 1,-1v-1L9,20v1zM12,2C8.14,2 5,5.14 5,9c0,2.38 1.19,4.47 3,5.74L8,17c0,0.55 0.45,1 1,1h6c0.55,0 1,-0.45 1,-1v-2.26c1.81,-1.27 3,-3.36 3,-5.74 0,-3.86 -3.14,-7 -7,-7z"
    private fun ikon(navn: String, sti: String) = ImageVector.Builder(navn, 24.dp, 24.dp, 24f, 24f)
        .addPath(addPathNodes(sti), pathFillType = PathFillType.EvenOdd, fill = SolidColor(Color.Black)).build()
    val LysPaa by lazy { ikon("LysPaa", PAERE) }
    val LysAv by lazy { ikon("LysAv", PAERE + "M14.85,13.1l-0.85,0.6L14,16h-4v-2.3l-0.85,-0.6C7.8,12.16 7,10.63 7,9c0,-2.76 2.24,-5 5,-5s5,2.24 5,5c0,1.63 -0.8,3.16 -2.15,4.1z") }
    val Pause by lazy { ikon("Pause", "M6,19h4L10,5L6,5v14zM14,5v14h4L18,5h-4z") }
    val Neste by lazy { ikon("Neste", "M6,18l8.5,-6L6,6v12zM16,6v12h2L18,6h-2z") }
    val Forrige by lazy { ikon("Forrige", "M6,6h2v12L6,18zM9.5,12l8.5,6L18,6z") }
}
