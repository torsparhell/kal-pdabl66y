@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.hard75

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.LocalPynt
import no.sparhell.felles.PyntFigur
import no.sparhell.felles.Figur

/** Lengste sammenhengende rekke med fullførte dager fram til i dag. */
fun lengsteRekke(d: Data, idag: LocalDate): Int {
    var beste = 0; var naa = 0
    for (dato in d.alleDatoer()) {
        if (dato.isAfter(idag)) break
        if (d.dag(dato).fullfort(d.regler)) { naa++; beste = maxOf(beste, naa) } else naa = 0
    }
    return beste
}

/**
 * Reisen: rutenett med alle dagene (fullført i aksentfarge, i dag med ring, kommende grå, ikke fullført nøytral grå),
 * kortene Lengste rekke og Vann totalt, og bildeserien.
 */
@Composable
fun ReisenSkjerm(d: Data, idag: LocalDate, modifier: Modifier, onDag: (LocalDate) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val pynt = LocalPynt.current
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Row(Modifier.padding(end = 130.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Reisen", style = MaterialTheme.typography.headlineMedium)
            if (pynt) PyntFigur(Figur.SPOKELSE, 22.dp)
        }
        val start = d.start
        if (start == null) {
            Text("Du har ikke startet ennå. Start fra I dag.", color = p.dempet)
            return@Column
        }
        val datoer = d.alleDatoer()
        val fullfort = datoer.count { !it.isAfter(idag) && d.dag(it).fullfort(d.regler) }
        Text("Start ${datoTekst(start).lowercase()} · $fullfort av ${d.regler.dager} dager fullført",
            style = MaterialTheme.typography.bodyMedium, color = p.dempet)

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Tallkort("Lengste rekke", "${lengsteRekke(d, idag)} dager", Modifier.weight(1f))
            val vann = datoer.filter { !it.isAfter(idag) }.sumOf { d.dag(it).vannMl }
            Tallkort("Vann totalt", literTekst(Math.round(vann / 100.0) / 10.0), Modifier.weight(1f))
        }

        Surface(shape = RoundedCornerShape(18.dp), color = p.kort) {
            Column(Modifier.fillMaxWidth().padding(12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                datoer.chunked(7).forEachIndexed { uke, rad ->
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        rad.forEachIndexed { i, dato ->
                            val nr = uke * 7 + i + 1
                            val status = d.status(dato, idag)
                            val (bg, fg) = when (status) {
                                DagStatus.FULLFORT -> p.aksent to p.paAksent
                                DagStatus.I_DAG -> p.kort2 to p.tekst
                                DagStatus.KOMMENDE -> p.kort2 to p.dempet
                                DagStatus.GLIPPET -> p.dempet.copy(alpha = 0.35f) to p.tekst
                            }
                            val navn = when (status) {
                                DagStatus.FULLFORT -> "fullført"; DagStatus.I_DAG -> "i dag"
                                DagStatus.KOMMENDE -> "kommende"; DagStatus.GLIPPET -> "ikke fullført"
                            }
                            Box(
                                Modifier.size(38.dp).clip(RoundedCornerShape(10.dp)).background(bg)
                                    .then(if (dato == idag) Modifier.border(2.dp, if (status == DagStatus.FULLFORT) p.tekst else p.aksent, RoundedCornerShape(10.dp)) else Modifier)
                                    .clickable(enabled = !dato.isAfter(idag)) { onDag(dato) }
                                    .semantics { contentDescription = "Dag $nr, $navn" },
                                contentAlignment = Alignment.Center,
                            ) { Text("$nr", color = fg, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center) }
                        }
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Forklaring(p.aksent, "Fullført")
            Forklaring(p.kort2, "I dag", ring = p.aksent)
            Forklaring(p.dempet.copy(alpha = 0.35f), "Ikke fullført")
        }
        Text("Trykk på en dag for å se eller rette den.", style = MaterialTheme.typography.bodySmall, color = p.dempet)

        LoggKort(d)

        // Bildeserien (opptil 75 bilder): lat rad, filsjekk én gang per endring og bildene leses utenfor hovedtråden (gk 21.12.2026).
        val medBilde = remember(datoer, idag, d.dager) { datoer.filter { !it.isAfter(idag) && Bilder.finnes(ctx, it) } }
        val skjul by no.sparhell.felles.Skjul.aktiv.collectAsStateWithLifecycle()
        if (medBilde.isNotEmpty()) {
            Text("Bildeserie", style = MaterialTheme.typography.titleMedium)
            androidx.compose.foundation.lazy.LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                items(medBilde.size, key = { medBilde[it].toString() }) { i ->
                    val dato = medBilde[i]
                    val bmp by produceState<android.graphics.Bitmap?>(null, dato) {
                        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Bilder.les(ctx, dato, maks = 300) }
                    }
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { onDag(dato) }) {
                        val b = bmp
                        // Skjermbilde til Claude: bildene hennes skjules (de skal aldri ut av telefonen).
                        if (b != null && !skjul) Image(b.asImageBitmap(), "Bilde dag ${d.dagNr(dato)}", contentScale = ContentScale.Crop,
                            modifier = Modifier.size(width = 90.dp, height = 120.dp).clip(RoundedCornerShape(12.dp)))
                        else Box(Modifier.size(width = 90.dp, height = 120.dp).clip(RoundedCornerShape(12.dp)).background(p.kort2))
                        Text("Dag ${d.dagNr(dato)}", style = MaterialTheme.typography.labelSmall, color = p.dempet)
                    }
                }
            }
        }
        if (d.tidligere.isNotEmpty()) Text(
            "Du har startet på nytt ${d.tidligere.size} ${if (d.tidligere.size == 1) "gang" else "ganger"}. Hver start gjør deg sterkere.",
            style = MaterialTheme.typography.bodySmall, color = p.dempet,
        )
    }
}

@Composable
private fun Tallkort(tittel: String, verdi: String, modifier: Modifier) {
    val p = LocalPalett.current
    Surface(shape = RoundedCornerShape(18.dp), color = p.kort, modifier = modifier) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(tittel, style = MaterialTheme.typography.labelLarge, color = p.dempet)
            Text(verdi, style = MaterialTheme.typography.titleLarge, color = p.tekst)
        }
    }
}

@Composable
private fun Forklaring(farge: Color, tekst: String, ring: Color? = null) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(12.dp).clip(RoundedCornerShape(3.dp)).background(farge)
            .then(if (ring != null) Modifier.border(1.5.dp, ring, RoundedCornerShape(3.dp)) else Modifier))
        Text(tekst, style = MaterialTheme.typography.labelMedium)
    }
}

/** Statistikk fra loggen: leste bøker med dato, dager med lesing, treningstyper med antall og siste dagers logg. */
@Composable
private fun LoggKort(d: Data) {
    val p = LocalPalett.current
    val l = d.logg()
    Surface(shape = RoundedCornerShape(18.dp), color = p.kort) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text("Logg og statistikk", style = MaterialTheme.typography.titleMedium, color = p.tekst)
            Text("Bøker", style = MaterialTheme.typography.labelLarge, color = p.aksent2)
            Text("${l.leseDager} ${if (l.leseDager == 1) "dag" else "dager"} med lesing", color = p.tekst)
            if (l.bøker.isEmpty()) Text("Ingen bøker logget ennå", color = p.dempet)
            l.bøker.forEach { (dato, bok) -> Text("${dato.dayOfMonth}.${dato.monthValue}. $bok", color = p.tekst) }
            Text("Trening", style = MaterialTheme.typography.labelLarge, color = p.aksent2, modifier = Modifier.padding(top = 6.dp))
            if (l.treningstyper.isEmpty()) Text("Ingen treningsøkter logget ennå", color = p.dempet)
            l.treningstyper.forEach { (navn, n) -> Text("$navn: $n ${if (n == 1) "økt" else "økter"}", color = p.tekst) }
            if (l.siste.isNotEmpty()) {
                Text("Siste dager", style = MaterialTheme.typography.labelLarge, color = p.aksent2, modifier = Modifier.padding(top = 6.dp))
                l.siste.forEach { (dato, tekst) -> Text("${dato.dayOfMonth}.${dato.monthValue}. $tekst", color = p.tekst, style = MaterialTheme.typography.bodyMedium) }
            }
        }
    }
}
