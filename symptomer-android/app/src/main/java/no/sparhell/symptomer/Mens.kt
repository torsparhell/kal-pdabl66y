@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.symptomer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.WaterDrop
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import no.sparhell.felles.Norsk
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

private val MensDato: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d. MMM yyyy", Norsk)

/** Hva mens-arket gjør: legger inn en ny periode, eller retter en som er logget. */
private sealed interface MensArkValg {
    data class Ny(val start: LocalDate) : MensArkValg
    data class Rett(val id: String) : MensArkValg
}

/** Mens i Kalender: de siste periodene kan rettes eller slettes, og en glemt periode kan legges inn på tidligere datoer. */
@Composable
fun MensKort(d: Data, valgtDag: LocalDate, idag: LocalDate) {
    var valg by remember { mutableStateOf<MensArkValg?>(null) }
    val perioder = d.aktiveMens().reversed().take(6)
    Overskrift("Mens")
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
        Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
            if (perioder.isEmpty()) Text("Ingen mens er lagt inn", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(14.dp))
            perioder.forEach { m ->
                Row(Modifier.fillMaxWidth().clickable { valg = MensArkValg.Rett(m.id) }.padding(horizontal = 14.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Outlined.WaterDrop, null, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.width(8.dp))
                    Text(mensTekst(m), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                    Text("Rett", style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
                }
            }
        }
    }
    FilledTonalButton(onClick = { valg = MensArkValg.Ny(valgtDag) }, modifier = Modifier.padding(top = 8.dp)) {
        Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Legg inn mens")
    }
    valg?.let { MensArk(d, it, idag, onLukk = { valg = null }) }
}

private fun mensTekst(m: Mens): String {
    val f = DateTimeFormatter.ofPattern("d. MMM", Norsk)
    return if (m.slutt == null) "Fra ${m.start.format(f)} · ingen slutt" else "${m.start.format(f)} – ${m.slutt.format(f)}"
}

@Composable
private fun MensArk(d: Data, valg: MensArkValg, idag: LocalDate, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val eksisterende = (valg as? MensArkValg.Rett)?.let { v -> d.aktiveMens().firstOrNull { it.id == v.id } }
    var start by remember(valg) { mutableStateOf(eksisterende?.start ?: (valg as MensArkValg.Ny).start) }
    var slutt by remember(valg) { mutableStateOf(eksisterende?.slutt) }
    var feil by remember(valg) { mutableStateOf<String?>(null) }
    var velger by remember(valg) { mutableStateOf<String?>(null) }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 28.dp)) {
            Text(if (eksisterende == null) "Legg inn mens" else "Rett mens", style = MaterialTheme.typography.titleLarge)
            Overskrift("Dato")
            TidRad("Start", start.format(MensDato), "Endre start") { feil = null; velger = "start" }
            TidRad("Slutt", slutt?.format(MensDato) ?: "Ikke lagt inn", if (slutt == null) "Legg inn slutt" else "Endre slutt") { feil = null; velger = "slutt" }
            if (slutt != null) TextButton(onClick = { slutt = null }) { Text("Fjern slutt") }
            feil?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 4.dp)) }
            Button(onClick = {
                val f = if (eksisterende == null) Handling.leggInnMens(ctx, start, slutt) else Handling.settMens(ctx, eksisterende.id, start, slutt)
                if (f == null) onLukk() else feil = f
            }, modifier = Modifier.fillMaxWidth().padding(top = 16.dp)) { Text("Lagre") }
            if (eksisterende != null) TextButton(onClick = { Handling.slettMens(ctx, eksisterende.id); onLukk() }, modifier = Modifier.fillMaxWidth()) {
                Text("Slett mens", color = MaterialTheme.colorScheme.error)
            }
        }
    }
    velger?.let { hvilken ->
        val erStart = hvilken == "start"
        DatoVelger(tittel = if (erStart) "Når startet mensen?" else "Når var mensen ferdig?", dato = (if (erStart) start else slutt) ?: start, idag = idag,
            onAvbryt = { velger = null }, onVelg = { v -> velger = null; if (erStart) start = v else slutt = v })
    }
}

/** Dato uten klokkeslett. Dager fram i tid kan ikke velges. */
@Composable
private fun DatoVelger(tittel: String, dato: LocalDate, idag: LocalDate, onAvbryt: () -> Unit, onVelg: (LocalDate) -> Unit) {
    val ds = rememberDatePickerState(
        initialSelectedDateMillis = dato.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
        selectableDates = object : SelectableDates {
            override fun isSelectableDate(utcTimeMillis: Long) = !Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isAfter(idag)
        },
    )
    DatePickerDialog(onDismissRequest = onAvbryt,
        confirmButton = { TextButton(onClick = { ds.selectedDateMillis?.let { onVelg(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) } }) { Text("Velg") } },
        dismissButton = { TextButton(onClick = onAvbryt) { Text("Avbryt") } }) {
        DatePicker(ds, title = { Text(tittel, modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
    }
}
