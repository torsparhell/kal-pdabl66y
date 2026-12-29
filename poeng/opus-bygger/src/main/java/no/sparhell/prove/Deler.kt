package no.sparhell.prove

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.clickable
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.IconButton
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate

/** Ikonene er tegnet her, så appen ikke trenger et ikonbibliotek. Punktene går fra 0 til 1. */
enum class Tegn(val streker: List<List<Pair<Float, Float>>>) {
    TILBAKE(listOf(listOf(0.62f to 0.2f, 0.32f to 0.5f, 0.62f to 0.8f))),
    FREM(listOf(listOf(0.38f to 0.2f, 0.68f to 0.5f, 0.38f to 0.8f))),
    PLUSS(listOf(listOf(0.5f to 0.18f, 0.5f to 0.82f), listOf(0.18f to 0.5f, 0.82f to 0.5f))),
    HAKE(listOf(listOf(0.18f to 0.54f, 0.41f to 0.76f, 0.83f to 0.28f))),
    HUS(
        listOf(
            listOf(0.1f to 0.5f, 0.5f to 0.14f, 0.9f to 0.5f),
            listOf(0.22f to 0.42f, 0.22f to 0.86f, 0.78f to 0.86f, 0.78f to 0.42f),
        ),
    ),
    LISTE(
        listOf(
            listOf(0.1f to 0.27f, 0.2f to 0.37f, 0.36f to 0.17f), listOf(0.5f to 0.28f, 0.9f to 0.28f),
            listOf(0.1f to 0.71f, 0.2f to 0.81f, 0.36f to 0.61f), listOf(0.5f to 0.72f, 0.9f to 0.72f),
        ),
    ),
    SOYLER(listOf(listOf(0.2f to 0.85f, 0.2f to 0.55f), listOf(0.5f to 0.85f, 0.5f to 0.15f), listOf(0.8f to 0.85f, 0.8f to 0.38f))),
}

@Composable
fun Ikon(tegn: Tegn, modifier: Modifier = Modifier, farge: Color = LocalContentColor.current) {
    Canvas(modifier.size(24.dp)) { tegnStreker(tegn, farge) }
}

private fun DrawScope.tegnStreker(tegn: Tegn, farge: Color) {
    for (strek in tegn.streker) {
        for ((fra, til) in strek.zipWithNext()) {
            drawLine(
                color = farge,
                start = Offset(fra.first * size.width, fra.second * size.height),
                end = Offset(til.first * size.width, til.second * size.height),
                strokeWidth = 2.2.dp.toPx(),
                cap = StrokeCap.Round,
            )
        }
    }
}

@Composable
fun Ikonknapp(tegn: Tegn, beskrivelse: String, onClick: () -> Unit) {
    IconButton(onClick = onClick, modifier = Modifier.semantics { contentDescription = beskrivelse }) { Ikon(tegn) }
}

@Composable
fun Topp(tittel: String, onTilbake: (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(start = if (onTilbake == null) 20.dp else 4.dp, end = 20.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onTilbake != null) Ikonknapp(Tegn.TILBAKE, "Tilbake", onTilbake)
        Text(
            tittel,
            Modifier.weight(1f).semantics { heading() },
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

@Composable
fun TomListe(tekst: String) {
    Text(
        tekst,
        Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 48.dp),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        textAlign = TextAlign.Center,
    )
}

/** Måler som er full rett etter at oppgaven er gjort, og krymper mot forfall. */
@Composable
fun Maaler(andel: Float?, modifier: Modifier = Modifier) {
    val spor = MaterialTheme.colorScheme.surfaceVariant
    val tom = MaterialTheme.colorScheme.tertiary
    val full = MaterialTheme.colorScheme.primary
    Canvas(modifier.fillMaxWidth().height(6.dp)) {
        val runding = CornerRadius(size.height / 2, size.height / 2)
        drawRoundRect(spor, cornerRadius = runding)
        if (andel != null) {
            // Når tiden er ute, står det igjen en gyllen prikk.
            val bredde = (size.width * andel).coerceAtLeast(size.height)
            drawRoundRect(if (andel <= 0.2f) tom else full, size = Size(bredde, size.height), cornerRadius = runding)
        }
    }
}

@Composable
fun Oppgaverad(o: Oppgave, iDag: LocalDate, romnavn: String?, onAapne: () -> Unit, onGjort: () -> Unit) {
    val farger = MaterialTheme.colorScheme
    val dager = Regler.dagerIgjen(o, iDag)
    val gjortIDag = o.sistGjort == iDag
    Surface(shape = RoundedCornerShape(18.dp), color = farger.surface, modifier = Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).clickable(onClick = onAapne).padding(start = 16.dp, top = 12.dp, bottom = 14.dp, end = 8.dp)) {
                Text(o.navn, style = MaterialTheme.typography.titleMedium)
                Text(
                    Regler.statusTekst(o, iDag),
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.Medium,
                    color = if (dager != null && dager <= 0) farger.tertiary else farger.onSurfaceVariant,
                )
                Text(
                    if (romnavn == null) detaljer(o) else "$romnavn · ${detaljer(o)}",
                    style = MaterialTheme.typography.bodySmall,
                    color = farger.onSurfaceVariant,
                )
                Spacer(Modifier.height(8.dp))
                Maaler(andelIgjen(o, iDag))
            }
            IconButton(
                onClick = onGjort,
                modifier = Modifier.padding(horizontal = 8.dp).size(52.dp).semantics { contentDescription = "Gjort: ${o.navn}" },
            ) {
                Box(
                    Modifier.size(42.dp).clip(CircleShape).background(if (gjortIDag) farger.primary else farger.primaryContainer),
                    contentAlignment = Alignment.Center,
                ) { Ikon(Tegn.HAKE, farge = if (gjortIDag) farger.onPrimary else farger.onPrimaryContainer) }
            }
        }
    }
}

/** En rad der ett av valgene er valgt. */
@Composable
fun <T> Valgrad(valg: List<T>, valgt: T, tekst: (T) -> String, onValgt: (T) -> Unit, modifier: Modifier = Modifier) {
    val farger = MaterialTheme.colorScheme
    Row(
        modifier.fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(farger.surfaceVariant).padding(4.dp).selectableGroup(),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        for (v in valg) {
            val erValgt = v == valgt
            Box(
                Modifier
                    .weight(1f)
                    .heightIn(min = 44.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(if (erValgt) farger.primary else Color.Transparent)
                    .selectable(selected = erValgt, role = Role.RadioButton, onClick = { onValgt(v) })
                    .padding(horizontal = 2.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    tekst(v),
                    style = MaterialTheme.typography.labelLarge,
                    color = if (erValgt) farger.onPrimary else farger.onSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}
