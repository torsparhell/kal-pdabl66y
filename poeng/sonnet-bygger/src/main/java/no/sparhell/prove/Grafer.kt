package no.sparhell.prove

import android.graphics.Paint
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Card
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import java.time.LocalDate
import java.time.YearMonth

@Composable
fun GrafSkjerm(gjort: List<Gjort>, iDag: LocalDate) {
    var valgt by rememberSaveable { mutableStateOf(YearMonth.from(iDag).toString()) }
    val maaned = YearMonth.parse(valgt)
    val perDag = Regler.perDag(gjort, maaned)
    val samlet = Regler.samlet(gjort, maaned)
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
        Topp("Grafer")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                IconButton(
                    onClick = { valgt = maaned.minusMonths(1).toString() },
                    modifier = Modifier.semantics { contentDescription = "Forrige måned" },
                ) { Pil() }
                Text(
                    "${maanedsnavn(maaned.monthValue)} ${maaned.year}",
                    style = MaterialTheme.typography.titleLarge,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f),
                )
                IconButton(
                    onClick = { valgt = maaned.plusMonths(1).toString() },
                    modifier = Modifier.semantics { contentDescription = "Neste måned" },
                ) { Pil(motHoyre = true) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                Forklaring("Anna ${perDag.sumOf { it.anna }}", Person.ANNA)
                Forklaring("Bjørn ${perDag.sumOf { it.bjorn }}", Person.BJORN)
            }
            Graf("Per dag", perDag)
            Graf("Samlet i måneden", samlet)
        }
    }
}

@Composable
private fun Forklaring(tekst: String, person: Person) {
    val farge = if (person == Person.ANNA) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.tertiary
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Canvas(Modifier.size(14.dp)) { drawRect(farge) }
        Text(tekst, style = MaterialTheme.typography.titleMedium)
    }
}

/** Søyler med Anna nederst og Bjørn oppå. */
@Composable
private fun Graf(tittel: String, dager: List<Dag>) {
    val anna = MaterialTheme.colorScheme.primary
    val bjorn = MaterialTheme.colorScheme.tertiary
    val linje = MaterialTheme.colorScheme.outlineVariant
    val tekst = MaterialTheme.colorScheme.onSurfaceVariant.toArgb()
    val topp = dager.maxOfOrNull { it.anna + it.bjorn } ?: 0
    Card(Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp)) {
            Text(tittel, style = MaterialTheme.typography.titleMedium)
            Text("Høyeste søyle: $topp", style = MaterialTheme.typography.bodySmall)
            Canvas(Modifier.fillMaxWidth().padding(top = 8.dp).height(160.dp)) {
                val bunn = size.height - 18.dp.toPx()
                val enhet = bunn / maxOf(topp, 1)
                val plass = size.width / maxOf(dager.size, 1)
                val bredde = plass * 0.7f
                drawLine(linje, Offset(0f, 0f), Offset(size.width, 0f), 1.dp.toPx())
                drawLine(linje, Offset(0f, bunn), Offset(size.width, bunn), 1.dp.toPx())
                val maling = Paint().apply {
                    color = tekst
                    textSize = 10.sp.toPx()
                    textAlign = Paint.Align.CENTER
                    isAntiAlias = true
                }
                dager.forEachIndexed { i, d ->
                    val x = i * plass + (plass - bredde) / 2
                    val a = d.anna * enhet
                    val b = d.bjorn * enhet
                    if (a > 0) drawRect(anna, Offset(x, bunn - a), Size(bredde, a))
                    if (b > 0) drawRect(bjorn, Offset(x, bunn - a - b), Size(bredde, b))
                    if (d.dag == 1 || d.dag % 5 == 0) {
                        drawIntoCanvas { it.nativeCanvas.drawText(d.dag.toString(), x + bredde / 2, size.height - 4.dp.toPx(), maling) }
                    }
                }
            }
        }
    }
}
