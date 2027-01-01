@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.e4

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.ClaudeKnapp
import no.sparhell.felles.FlaggermusFlokk
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.LocalPynt
import no.sparhell.felles.Norsk
import no.sparhell.felles.NyttBoble
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter

private val MaanedFormat = DateTimeFormatter.ofPattern("LLLL yyyy", Norsk)
private val DagFormat = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)
fun maanedNavn(m: YearMonth): String = m.format(MaanedFormat).replaceFirstChar { it.titlecase(Norsk) }
fun dagNavn(d: LocalDate, idag: LocalDate): String = when (d) {
    idag -> "I dag"
    idag.minusDays(1) -> "I går"
    else -> d.format(DagFormat).replaceFirstChar { it.titlecase(Norsk) } + if (d.year != idag.year) " ${d.year}" else ""
}

/** Hvordan det ligger an med rammen, i klartekst. */
fun rammeTekst(brukt: Long, ramme: Long): String = when {
    ramme <= 0 -> "Ingen ramme"
    brukt > ramme -> "${kr(brukt - ramme)} over rammen på ${kr(ramme)}"
    brukt == ramme -> "Hele rammen på ${kr(ramme)} er brukt"
    else -> "${kr(ramme - brukt)} igjen av ${kr(ramme)}"
}

/** Temaene med tegning (måne og skog) har bakgrunn som gjør tekst vanskelig å lese: da legges en halvgjennomsiktig boks bak. Andre temaer er uendret. */
@Composable
fun Lesebakgrunn(modifier: Modifier = Modifier, innhold: @Composable () -> Unit) {
    if (LocalPalett.current.tegning) Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surface.copy(alpha = 0.78f), modifier = modifier.testTag("lesebakgrunn")) { innhold() }
    else Box(modifier) { innhold() }
}

@Composable
fun Kort(modifier: Modifier = Modifier, innhold: @Composable ColumnScope.() -> Unit) {
    val tegning = LocalPalett.current.tegning
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer.copy(alpha = if (tegning) 0.84f else 1f), modifier = if (tegning) modifier.testTag("lesebakgrunn") else modifier) { Column(Modifier.fillMaxWidth(), content = innhold) }
}

/** Løs tekst på skjermen, med boks bak i temaene med tegning. */
@Composable
fun LesTekst(tekst: String, modifier: Modifier = Modifier, style: androidx.compose.ui.text.TextStyle = MaterialTheme.typography.bodyLarge, color: Color = Color.Unspecified) =
    Lesebakgrunn(modifier) { Text(tekst, style = style, color = color, modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)) }

@Composable
fun Topp(skjerm: String, onInnstillinger: () -> Unit) = Column {
    Lesebakgrunn(Modifier.fillMaxWidth().padding(top = 12.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.app_navn), style = MaterialTheme.typography.headlineMedium)
                if (LocalPynt.current) FlaggermusFlokk(listOf(22, 15), Modifier.padding(start = 8.dp))
            }
            ClaudeKnapp(skjerm)
            IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
        }
    }
    NyttBoble()
}

@Composable
private fun MaanedVelger(maaned: YearMonth, onBytt: (YearMonth) -> Unit) = Lesebakgrunn(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = { onBytt(maaned.minusMonths(1)) }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, "Forrige måned") }
        Text(maanedNavn(maaned), style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center, modifier = Modifier.weight(1f))
        IconButton(onClick = { onBytt(maaned.plusMonths(1)) }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, "Neste måned") }
    }
}

/** Fyllingen stopper når rammen er brukt opp. Går hun over, skifter streken til den andre fargen i temaet; teksten sier resten. */
@Composable
private fun Strek(brukt: Long, ramme: Long) {
    val p = LocalPalett.current
    val del = if (ramme <= 0) 0f else (brukt.toDouble() / ramme).coerceIn(0.0, 1.0).toFloat()
    Box(Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(p.kort2)) {
        if (del > 0f) Box(Modifier.fillMaxWidth(del).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(if (brukt > ramme) p.aksent else p.aksent2))
    }
}

@Composable
private fun Overskrift(tekst: String, knapp: String, onKnapp: () -> Unit) = Lesebakgrunn(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 4.dp)) {
    Row(Modifier.fillMaxWidth().padding(start = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(tekst, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
        TextButton(onClick = onKnapp) { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text(knapp) }
    }
}

@Composable
fun Skille() = HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = LocalPalett.current.linje)

@Composable
fun OversiktSkjerm(d: Data, maaned: YearMonth, onMaaned: (YearMonth) -> Unit, modifier: Modifier, onInnstillinger: () -> Unit, onArk: (Ark) -> Unit) {
    val hentet by Sky.forsteHentingFerdig.collectAsStateWithLifecycle()
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 96.dp)) {
        Topp("Oversikt", onInnstillinger)
        if (d.tom) Velkommen(hentet)
        MaanedVelger(maaned, onMaaned)
        Sammendrag(d, maaned)
        Slag.entries.forEach { slag -> KategoriDel(d, maaned, slag, onArk) }
    }
}

/** Første gang: lommeboka fra ikonet, og hva hun kan begynne med. */
@Composable
private fun Velkommen(hentet: Boolean) = Kort(Modifier.padding(vertical = 8.dp)) {
    Row(Modifier.padding(end = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Image(painterResource(R.drawable.ikon_forgrunn), null, Modifier.size(104.dp))
        if (!hentet) Text("Ser etter det du har i kontoen …")
        else Column(Modifier.weight(1f)) {
            Text("Klar når du er", style = MaterialTheme.typography.titleMedium)
            Text("Legg inn en inntekt eller utgift, eller lag en ramme for en kategori.", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Sammendrag(d: Data, m: YearMonth) {
    val inn = d.sum(m, Slag.INNTEKT); val ut = d.sum(m, Slag.UTGIFT)
    val medRamme = d.aktive(Slag.UTGIFT).filter { it.ramme > 0 }
    Kort {
        Column(Modifier.padding(16.dp)) {
            Text(if (inn >= ut) "Igjen av inntektene" else "Brukt mer enn inntektene", color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(kr(kotlin.math.abs(inn - ut)), style = MaterialTheme.typography.headlineMedium)
            Row(Modifier.fillMaxWidth().padding(top = 10.dp)) {
                Column(Modifier.weight(1f)) { Text("Inntekter", color = MaterialTheme.colorScheme.onSurfaceVariant); Text(kr(inn), style = MaterialTheme.typography.titleMedium) }
                Column(Modifier.weight(1f)) { Text("Utgifter", color = MaterialTheme.colorScheme.onSurfaceVariant); Text(kr(ut), style = MaterialTheme.typography.titleMedium) }
            }
            if (medRamme.isNotEmpty()) {
                val brukt = medRamme.sumOf { d.sum(m, it) }; val ramme = medRamme.sumOf { it.ramme }
                Spacer(Modifier.height(14.dp))
                Strek(brukt, ramme)
                Text("Alle rammene: ${rammeTekst(brukt, ramme)}", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(top = 6.dp))
            }
        }
    }
}

@Composable
private fun KategoriDel(d: Data, m: YearMonth, slag: Slag, onArk: (Ark) -> Unit) {
    val utgift = slag == Slag.UTGIFT
    val liste = d.aktive(slag); val uten = d.utenKategori(m, slag)
    Overskrift(if (utgift) "Utgifter og rammer" else "Inntekter per kategori", if (utgift) "Ny utgiftskategori" else "Ny inntektskategori") { onArk(Ark.NyKategori(slag)) }
    if (liste.isEmpty()) {
        LesTekst(if (utgift) "Velg et forslag og sett en ramme, eller lag din egen." else "Velg et forslag, eller lag din egen.", Modifier.padding(bottom = 6.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        Lesebakgrunn(Modifier.fillMaxWidth()) {
            FlowRow(Modifier.padding(8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                d.forslag(slag).forEach { f -> AssistChip(onClick = { onArk(Ark.NyKategori(slag, f.navn)) }, label = { Text(f.navn) }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) }) }
            }
        }
    }
    if (liste.isNotEmpty() || uten > 0) Kort {
        liste.forEachIndexed { i, k ->
            if (i > 0) Skille()
            val sum = d.sum(m, k)
            Column(Modifier.fillMaxWidth().clickable(onClickLabel = "Endre ${k.navn}") { onArk(Ark.EndreKategori(k.id)) }.padding(horizontal = 16.dp, vertical = 12.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(k.navn, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f).padding(end = 12.dp))
                    Text(kr(sum))
                }
                if (utgift) {
                    if (k.ramme > 0) { Spacer(Modifier.height(8.dp)); Strek(sum, k.ramme) }
                    Text(rammeTekst(sum, k.ramme), style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(top = 4.dp),
                        fontWeight = if (k.ramme in 1 until sum) FontWeight.Bold else null, color = if (k.ramme in 1 until sum) MaterialTheme.colorScheme.onSurface else MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        if (uten > 0) {
            if (liste.isNotEmpty()) Skille()
            Row(Modifier.padding(horizontal = 16.dp, vertical = 12.dp)) { Text("Uten kategori", Modifier.weight(1f)); Text(kr(uten)) }
        }
    }
}

/** Alle beløpene i måneden, nyeste dag først. */
@Composable
fun BelopSkjerm(d: Data, maaned: YearMonth, onMaaned: (YearMonth) -> Unit, idag: LocalDate, modifier: Modifier, onInnstillinger: () -> Unit, onArk: (Ark) -> Unit) {
    var bare by rememberSaveable { mutableStateOf<Slag?>(null) }
    val poster = remember(d, maaned, bare) { d.iMaaned(maaned).filter { bare == null || it.slag == bare } }
    val dager = remember(poster) { poster.groupBy { it.dato }.toList() }
    LazyColumn(modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 96.dp)) {
        item(key = "topp") {
            Topp("Alle beløp", onInnstillinger)
            MaanedVelger(maaned, onMaaned)
            Lesebakgrunn(Modifier.fillMaxWidth()) {
                FlowRow(Modifier.padding(8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(null to "Alle", Slag.INNTEKT to "Inntekter", Slag.UTGIFT to "Utgifter").forEach { (s, t) -> FilterChip(selected = bare == s, onClick = { bare = s }, label = { Text(t) }) }
                }
            }
            if (dager.isEmpty()) Kort(Modifier.padding(top = 8.dp)) {
                Text("Ingen beløp i ${maanedNavn(maaned).lowercase(Norsk)}.", Modifier.fillMaxWidth().padding(20.dp), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        items(dager, key = { it.first.toString() }) { (dag, liste) ->
            LesTekst(dagNavn(dag, idag), Modifier.padding(top = 14.dp, bottom = 6.dp), MaterialTheme.typography.labelLarge, MaterialTheme.colorScheme.onSurfaceVariant)
            Kort {
                liste.forEachIndexed { i, p ->
                    if (i > 0) Skille()
                    ListItem(
                        headlineContent = { Text(d.kategori(p.kategoriId)?.navn ?: "Uten kategori") },
                        supportingContent = if (p.notat.isBlank()) null else ({ Text(p.notat) }),
                        trailingContent = { Text((if (p.slag == Slag.INNTEKT) "+" else "−") + kr(p.belop), style = MaterialTheme.typography.titleMedium, color = if (p.slag == Slag.INNTEKT) LocalPalett.current.aksent2 else MaterialTheme.colorScheme.onSurface) },
                        modifier = Modifier.clickable(onClickLabel = "Endre") { onArk(Ark.EndrePost(p.id)) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                    )
                }
            }
        }
    }
}
