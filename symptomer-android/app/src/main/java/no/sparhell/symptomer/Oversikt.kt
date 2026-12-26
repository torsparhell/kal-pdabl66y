@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.symptomer

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.Norsk
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter

private val MaanedFormat = DateTimeFormatter.ofPattern("MMMM yyyy", Norsk)
private val DagFormat = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)
fun dagTekst(d: LocalDate) = d.format(DagFormat).replaceFirstChar { it.uppercase() }

/** Kalender: én prikk per dag i lilla/blå nyanser etter høyeste styrke, blad for gode dager, dråpe for mens. */
@Composable
fun KalenderSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier) {
    var maaned by rememberSaveable { mutableStateOf(YearMonth.from(idag).toString()) }
    val ym = YearMonth.parse(maaned)
    var valgt by rememberSaveable { mutableStateOf(idag.toString()) }
    val valgtDag = LocalDate.parse(valgt)
    var ark by remember { mutableStateOf<Ark?>(null) }
    val p = LocalPalett.current

    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(ym.format(MaanedFormat).replaceFirstChar { it.uppercase() }, style = MaterialTheme.typography.headlineMedium, modifier = Modifier.weight(1f))
            IconButton(onClick = { maaned = ym.minusMonths(1).toString() }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, "Forrige måned") }
            IconButton(onClick = { maaned = ym.plusMonths(1).toString() }, enabled = ym.isBefore(YearMonth.from(idag))) {
                Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, "Neste måned")
            }
        }
        Row(Modifier.fillMaxWidth().padding(top = 8.dp)) {
            listOf("M", "T", "O", "T", "F", "L", "S").forEach {
                Text(it, Modifier.weight(1f), textAlign = TextAlign.Center, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        val forste = ym.atDay(1)
        val tomme = forste.dayOfWeek.value - 1
        val celler = List(tomme) { null } + (1..ym.lengthOfMonth()).map { ym.atDay(it) }
        celler.chunked(7).forEach { uke ->
            Row(Modifier.fillMaxWidth().padding(top = 4.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                (0 until 7).forEach { i ->
                    val dag = uke.getOrNull(i)
                    Box(Modifier.weight(1f).height(44.dp)) {
                        if (dag != null) {
                            val logget = d.paDag(dag)
                            val mens = d.inn.syklusPa && d.mensDag(dag) != null
                            Column(
                                Modifier.fillMaxSize().clip(RoundedCornerShape(10.dp))
                                    .background(if (mens) p.aksent.copy(alpha = 0.16f) else MaterialTheme.colorScheme.surfaceContainerLow)
                                    .then(if (dag == valgtDag) Modifier.border(1.5.dp, MaterialTheme.colorScheme.primary, RoundedCornerShape(10.dp)) else Modifier)
                                    .clickable(enabled = !dag.isAfter(idag)) { valgt = dag.toString() },
                                horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                            ) {
                                Text("${dag.dayOfMonth}", style = MaterialTheme.typography.labelMedium,
                                    color = if (dag.isAfter(idag)) MaterialTheme.colorScheme.outline else MaterialTheme.colorScheme.onSurface)
                                when {
                                    logget.isNotEmpty() -> Box(Modifier.padding(top = 2.dp).size(8.dp).clip(CircleShape).background(styrkeFarge(logget.maxOf { it.topp })))
                                    d.erBraDag(dag) -> Icon(Icons.Outlined.Spa, "Bra dag", Modifier.size(11.dp), tint = p.aksent2)
                                }
                            }
                        }
                    }
                }
            }
        }
        Text(buildString {
            append("Prikk = logget, sterkere farge = verre")
            append(" · blad = bra dag")
            if (d.inn.syklusPa) append(" · farget dag = mens")
        }, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))

        Overskrift(dagTekst(valgtDag))
        val logget = d.paDag(valgtDag)
        val fakta = dagsfakta(valgtDag)
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
            Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                if (logget.isEmpty()) Text(if (d.erBraDag(valgtDag)) "Merket som bra dag" else "Ingenting logget",
                    style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(14.dp))
                logget.forEach { h -> LoggRad(h, d.symptom(h.symptomId)?.navn ?: "", onTrykk = { ark = Ark.Endre(h.id) }) }
                val linjer = listOfNotNull(
                    fakta.vannMl?.let { "Vann %.1f l".format(it / 1000.0).replace('.', ',') },
                    fakta.kaffe?.let { "kaffe $it" },
                    fakta.sovnMin?.let { "søvn ${it / 60} t ${it % 60} min" },
                    d.mensDag(valgtDag)?.takeIf { d.inn.syklusPa }?.let { "mens dag $it" },
                )
                if (linjer.isNotEmpty()) Text(linjer.joinToString(" · "), style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp))
            }
        }
        if (d.inn.syklusPa) MensKort(d, valgtDag, idag)
        // Logg i ettertid (gk 21.12.2026): en plage eller «Bra dag» for dagen hun har valgt.
        val ctx = LocalContext.current.applicationContext
        FlowRow(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            d.aktive.forEach { s -> AssistChip(onClick = { ark = Ark.Ny(s.id, valgtDag.toString()) }, label = { Text(s.navn) },
                leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) }) }
            val bra = d.erBraDag(valgtDag)
            FilterChip(selected = bra, onClick = { Handling.braDag(ctx, valgtDag, !bra) }, label = { Text("Bra dag") },
                leadingIcon = { Icon(Icons.Outlined.Spa, null, Modifier.size(18.dp)) })
        }
        Spacer(Modifier.height(80.dp))
    }
    ark?.let { a -> LoggArk(d, a, onLukk = { ark = null }, onByttTil = { ark = it }) }
}

/** Mønstre: bare det loggen viser, med tallene funnet bygger på. Ingen diagnoser. PDF til legen nederst. */
@Composable
fun MonstreSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier) {
    val ctx = LocalContext.current
    val vaner by Vaner.perDag.collectAsState()
    val sovn by Helse.sovn.collectAsState()
    val funn = remember(d, idag, vaner, sovn) { Analyse.funn(d, idag) }
    val p = LocalPalett.current
    val scope = rememberCoroutineScope()

    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp)) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Mønstre", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.weight(1f))
            Text("siste 60 dager", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (funn.isEmpty()) Text("Når du har logget en stund, ser du her hvor lenge plagene varer, hva som hjelper, og om noe henger sammen.",
            style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 12.dp))
        funn.forEach { f ->
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.padding(top = 10.dp)) {
                Column(Modifier.fillMaxWidth().padding(14.dp)) {
                    when (f) {
                        is Analyse.Funn.Sammenheng -> {
                            FunnTittel(ikon(f.ikon), f.tekst)
                            Andel(f.med.toFloat() / f.antallMed, p.aksent2)
                            Text("${f.med} av ${f.antallMed} slike dager · ellers ${f.uten} av ${f.antallUten}", style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        is Analyse.Funn.Varighet -> FunnTittel(Icons.Outlined.Schedule, f.tekst)
                        is Analyse.Funn.Hode -> {
                            FunnTittel(Icons.Outlined.Schedule, "${f.tekst} ${f.antall} av ${f.av} ganger")
                            Andel(f.antall.toFloat() / f.av, p.aksent2)
                        }
                        is Analyse.Funn.Medisin -> {
                            FunnTittel(Icons.Outlined.Medication, "${f.hva} hjalp mot ${f.symptom.lowercase()} ${f.hjalp} av ${f.av} ganger")
                            Andel(f.hjalp.toFloat() / f.av, p.aksent2)
                        }
                        is Analyse.Funn.ForTidlig -> {
                            FunnTittel(Icons.Outlined.HourglassEmpty, "${f.symptom}: for tidlig å se sammenhenger")
                            Text("Har ${f.har} dager, trenger ca. ${f.trenger}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Andel(f.har.toFloat() / f.trenger, p.aksent2.copy(alpha = 0.6f))
                        }
                    }
                }
            }
        }
        Text("Dette er det appen ser i loggen din – ikke en diagnose. Er du bekymret, snakk med legen.",
            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 14.dp))

        Overskrift("Til legen")
        var periode by rememberSaveable { mutableStateOf(3) }
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
            Column(Modifier.fillMaxWidth().padding(14.dp)) {
                Text("PDF med alt du har logget, til å ta med til legen eller fysioterapeuten.", style = MaterialTheme.typography.bodyMedium)
                FlowRow(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf(1 to "1 måned", 3 to "3 måneder", 6 to "6 måneder", 12 to "1 år").forEach { (m, t) ->
                        FilterChip(selected = periode == m, onClick = { periode = m }, label = { Text(t) })
                    }
                }
                var lager by remember { mutableStateOf(false) }
                Button(enabled = !lager, onClick = {
                    lager = true
                    scope.launch {
                        val fil = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
                            runCatching { Rapport.lag(ctx, d, idag.minusMonths(periode.toLong()).plusDays(1), idag) }
                        }
                        lager = false
                        fil.onSuccess { Rapport.del(ctx, it) }.onFailure { e ->
                            no.sparhell.felles.FeilBanner.vis(ctx, "PDF", e.javaClass.simpleName, "PDF-en ble ikke laget.", "Rapport.lag") { }
                        }
                    }
                }, modifier = Modifier.padding(top = 8.dp)) {
                    if (lager) no.sparhell.felles.KiVenter(Modifier.size(18.dp)) else Icon(Icons.Outlined.PictureAsPdf, null, Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp)); Text(if (lager) "Lager PDF" else "Lag PDF")
                }
            }
        }
        Spacer(Modifier.height(80.dp))
    }
}

private fun ikon(navn: String): ImageVector = when (navn) {
    "vann" -> Icons.Outlined.WaterDrop
    "kaffe" -> Icons.Outlined.Coffee
    "sovn" -> Icons.Outlined.Bedtime
    else -> Icons.Outlined.CalendarMonth
}

@Composable
private fun FunnTittel(ikon: ImageVector, tekst: String) {
    Row(verticalAlignment = Alignment.Top) {
        Icon(ikon, null, Modifier.size(20.dp), tint = LocalPalett.current.aksent2)
        Spacer(Modifier.width(6.dp)); Text(tekst, style = MaterialTheme.typography.bodyLarge)
    }
}

@Composable
private fun Andel(andel: Float, farge: androidx.compose.ui.graphics.Color) {
    Box(Modifier.fillMaxWidth().padding(vertical = 8.dp).height(8.dp).clip(RoundedCornerShape(4.dp)).background(MaterialTheme.colorScheme.surfaceContainerHigh)) {
        // Søylen vokser fram i stedet for å hoppe (gk 21.12.2026).
        var vist by remember { mutableStateOf(false) }
        LaunchedEffect(Unit) { vist = true }
        val a by androidx.compose.animation.core.animateFloatAsState(if (vist) andel.coerceIn(0f, 1f) else 0f,
            androidx.compose.animation.core.tween(600), label = "andel")
        Box(Modifier.fillMaxWidth(a).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(farge))
    }
}
