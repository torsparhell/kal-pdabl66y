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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate

/** Reisen: alle dagene i et rutenett (fullført, i dag, kommende, glippet i nøytral grå) og bildeserien. */
@Composable
fun ReisenSkjerm(d: Data, idag: LocalDate, modifier: Modifier, onDag: (LocalDate) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("Reisen", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.padding(end = 130.dp, top = 8.dp))
        val start = d.start
        if (start == null) {
            Text("Du har ikke startet ennå. Start fra I dag.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val datoer = d.alleDatoer()
        val fullfort = datoer.count { !it.isAfter(idag) && d.dag(it).fullfort(d.regler) }
        Text("Start ${datoTekst(start).lowercase()} · $fullfort av ${d.regler.dager} dager fullført",
            style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)

        val farger = MaterialTheme.colorScheme
        datoer.chunked(7).forEachIndexed { uke, rad ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                rad.forEachIndexed { i, dato ->
                    val nr = uke * 7 + i + 1
                    val status = d.status(dato, idag)
                    val (bg, fg) = when (status) {
                        DagStatus.FULLFORT -> farger.primary to farger.onPrimary
                        DagStatus.I_DAG -> farger.tertiaryContainer to farger.onTertiaryContainer
                        DagStatus.KOMMENDE -> farger.surfaceContainerHigh to farger.onSurfaceVariant
                        DagStatus.GLIPPET -> farger.surfaceContainerHighest to farger.outline
                    }
                    val navn = when (status) {
                        DagStatus.FULLFORT -> "fullført"; DagStatus.I_DAG -> "i dag"
                        DagStatus.KOMMENDE -> "kommende"; DagStatus.GLIPPET -> "ikke fullført"
                    }
                    Box(
                        Modifier.size(40.dp).clip(RoundedCornerShape(8.dp)).background(bg)
                            .then(if (status == DagStatus.GLIPPET) Modifier.border(1.dp, farger.outlineVariant, RoundedCornerShape(8.dp)) else Modifier)
                            .clickable(enabled = !dato.isAfter(idag)) { onDag(dato) }
                            .semantics { contentDescription = "Dag $nr, $navn" },
                        contentAlignment = Alignment.Center,
                    ) { Text("$nr", color = fg, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center) }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            Forklaring(farger.primary, "Fullført")
            Forklaring(farger.tertiaryContainer, "I dag")
            Forklaring(farger.surfaceContainerHighest, "Ikke fullført")
        }
        Text("Trykk på en dag for å se eller rette den.", style = MaterialTheme.typography.bodySmall, color = farger.onSurfaceVariant)

        val medBilde = datoer.filter { !it.isAfter(idag) && Bilder.finnes(ctx, it) }
        if (medBilde.isNotEmpty()) {
            Text("Bildeserie", style = MaterialTheme.typography.titleMedium)
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                medBilde.forEach { dato ->
                    val bmp = remember(dato) { Bilder.les(ctx, dato, maks = 300) }
                    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { onDag(dato) }) {
                        if (bmp != null) Image(bmp.asImageBitmap(), "Bilde dag ${d.dagNr(dato)}", contentScale = ContentScale.Crop,
                            modifier = Modifier.size(width = 90.dp, height = 120.dp).clip(RoundedCornerShape(10.dp)))
                        Text("Dag ${d.dagNr(dato)}", style = MaterialTheme.typography.labelSmall)
                    }
                }
            }
        }
        if (d.tidligere.isNotEmpty()) Text(
            "Du har startet på nytt ${d.tidligere.size} ${if (d.tidligere.size == 1) "gang" else "ganger"}. Hver start gjør deg sterkere.",
            style = MaterialTheme.typography.bodySmall, color = farger.onSurfaceVariant,
        )
    }
}

@Composable
private fun Forklaring(farge: Color, tekst: String) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(Modifier.size(12.dp).clip(RoundedCornerShape(3.dp)).background(farge))
        Text(tekst, style = MaterialTheme.typography.labelMedium)
    }
}
