package no.sparhell.prove

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth

private val Grafhoyde = 150.dp
private val Aksebredde = 30.dp

@Composable
fun GrafSkjerm(gjort: List<Gjort>, iDag: LocalDate) {
    var forskyvning by rememberSaveable { mutableStateOf(0) }
    val maaned = YearMonth.from(iDag).plusMonths(forskyvning.toLong())
    val perDag = remember(gjort, maaned) { Regler.perDag(gjort, maaned) }
    val samlet = remember(gjort, maaned) { Regler.samlet(gjort, maaned) }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Ikonknapp(Tegn.TILBAKE, "Forrige måned") { forskyvning-- }
            Text(
                maanedsnavn(maaned),
                Modifier.weight(1f),
                style = MaterialTheme.typography.headlineSmall,
                fontWeight = FontWeight.SemiBold,
                textAlign = TextAlign.Center,
            )
            Ikonknapp(Tegn.FREM, "Neste måned") { forskyvning++ }
        }
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(start = 16.dp, end = 16.dp, bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp), modifier = Modifier.padding(horizontal = 4.dp)) {
                Antall(Person.ANNA, samlet.last().anna)
                Antall(Person.BJORN, samlet.last().bjorn)
            }
            Grafkort("Per dag", perDag) { dager, topp, anna, bjorn -> tegnSoyler(dager, topp, anna, bjorn) }
            Grafkort("Samlet i måneden", samlet) { dager, topp, anna, bjorn -> tegnFlater(dager, topp, anna, bjorn) }
        }
    }
}

@Composable
private fun Antall(person: Person, antall: Int) {
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(12.dp).clip(CircleShape).background(person.farge()))
        Text("${person.navn} $antall", style = MaterialTheme.typography.titleMedium)
    }
}

@Composable
private fun Grafkort(tittel: String, dager: List<Dag>, tegn: DrawScope.(List<Dag>, Int, Color, Color) -> Unit) {
    val anna = Person.ANNA.farge()
    val bjorn = Person.BJORN.farge()
    val linje = MaterialTheme.colorScheme.outlineVariant
    val topp = aksetopp(dager)
    Surface(shape = RoundedCornerShape(18.dp), color = MaterialTheme.colorScheme.surface, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp)) {
            Text(tittel, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(bottom = 12.dp))
            Row {
                Column(Modifier.width(Aksebredde).height(Grafhoyde), verticalArrangement = Arrangement.SpaceBetween) {
                    Aksetekst("$topp")
                    Aksetekst("${topp / 2}")
                    Aksetekst("0")
                }
                Canvas(
                    Modifier.weight(1f).height(Grafhoyde).semantics { contentDescription = "Graf: $tittel, Anna nederst og Bjørn oppå" },
                ) {
                    for (del in 0..2) {
                        val y = size.height * del / 2f
                        drawLine(linje, Offset(0f, y), Offset(size.width, y), strokeWidth = 1.dp.toPx())
                    }
                    tegn(dager, topp, anna, bjorn)
                }
            }
            Row(Modifier.padding(start = Aksebredde, top = 4.dp).fillMaxWidth()) {
                for (d in dager) {
                    // Tallet er bredere enn dagen sin, så det får stikke ut på sidene.
                    Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
                        if (d.dag % 7 == 1) Aksetekst("${d.dag}", Modifier.wrapContentWidth(unbounded = true))
                    }
                }
            }
        }
    }
}

@Composable
private fun Aksetekst(tekst: String, modifier: Modifier = Modifier) {
    Text(
        tekst, modifier,
        style = MaterialTheme.typography.labelSmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        softWrap = false,
        maxLines = 1,
    )
}

/** Minste partall som rommer den høyeste summen, så midtlinjen også blir et helt tall. */
internal fun aksetopp(dager: List<Dag>): Int {
    val hoyest = dager.maxOfOrNull { it.anna + it.bjorn } ?: 0
    return maxOf(2, hoyest + hoyest % 2)
}

private fun DrawScope.tegnSoyler(dager: List<Dag>, topp: Int, anna: Color, bjorn: Color) {
    val steg = size.width / dager.size
    val bredde = steg * 0.7f
    dager.forEachIndexed { i, d ->
        val x = steg * i + (steg - bredde) / 2
        val annaHoyde = size.height * d.anna / topp
        val bjornHoyde = size.height * d.bjorn / topp
        if (d.anna > 0) drawRect(anna, Offset(x, size.height - annaHoyde), Size(bredde, annaHoyde))
        if (d.bjorn > 0) drawRect(bjorn, Offset(x, size.height - annaHoyde - bjornHoyde), Size(bredde, bjornHoyde))
    }
}

private fun DrawScope.tegnFlater(dager: List<Dag>, topp: Int, anna: Color, bjorn: Color) {
    val steg = size.width / dager.size
    fun punkter(verdi: (Dag) -> Int): List<Offset> =
        dager.mapIndexed { i, d -> Offset(steg * (i + 0.5f), size.height - size.height * verdi(d) / topp) }

    val bunn = punkter { 0 }
    val annaTopp = punkter { it.anna }
    val sum = punkter { it.anna + it.bjorn }
    drawPath(flate(bunn, annaTopp), anna)
    drawPath(flate(annaTopp, sum), bjorn)
}

private fun flate(under: List<Offset>, over: List<Offset>): Path = Path().apply {
    (over + under.reversed()).forEachIndexed { i, p -> if (i == 0) moveTo(p.x, p.y) else lineTo(p.x, p.y) }
    close()
}
