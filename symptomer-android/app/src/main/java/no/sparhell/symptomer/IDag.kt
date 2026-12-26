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
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import no.sparhell.felles.LocalPalett
import java.time.Duration
import java.time.LocalDate
import java.time.format.DateTimeFormatter

val Kl: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

/** Farge for en styrke 1–10: dempet blå/lilla som blir sterkere (aldri rødt for vondt, Tor 21.12.2026). */
@Composable
fun styrkeFarge(n: Int): Color {
    val p = LocalPalett.current
    return p.aksent2.copy(alpha = 0.18f + 0.082f * n.coerceIn(1, 10))
}

/** Hva arket skal logge: et nytt symptom, eller ny styrke for en pågående episode. */
sealed interface Ark {
    /** [dato] = en tidligere dag hun logger i ettertid fra Kalender (null = nå). */
    data class Ny(val symptomId: String, val dato: String? = null) : Ark
    data class Endre(val hendelseId: String) : Ark
    data object NyttSymptom : Ark
}

/** Startskjermen. Alt hun trenger ligger her – to trykk fra hun åpner appen til noe er logget. */
@Composable
fun IDagSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier, onInnstillinger: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var ark by remember { mutableStateOf<Ark?>(null) }
    val dager = remember(idag) { (13 downTo 0).map { idag.minusDays(it.toLong()) } }

    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                Text("Symptomer", style = MaterialTheme.typography.headlineMedium)
                // Pynt i søt goth/creepy-cute: små flaggermus ved tittelen (kan slås av i Innstillinger).
                if (no.sparhell.felles.LocalPynt.current) no.sparhell.felles.FlaggermusFlokk(listOf(20, 14), Modifier.padding(start = 8.dp))
            }
            no.sparhell.felles.ClaudeKnapp("I dag")
            IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
        }
        no.sparhell.felles.NyttBoble()

        // «Hjalp det?» for det hun tok for over to timer siden.
        d.logget.filter { it.tatt.isNotBlank() && it.virket == null && Duration.between(it.tattTid ?: it.start, Klokke.naa()) >= Oppfolging.ETTER }
            .filter { Duration.between(it.start, Klokke.naa()) < Duration.ofDays(2) }
            .forEach { h -> HjalpKort(h, d.symptom(h.symptomId)?.navn ?: "") }

        val pagaar = d.pagaar()
        if (pagaar.isNotEmpty()) {
            Overskrift("Pågår nå")
            pagaar.forEach { h -> PagaarKort(h, d.symptom(h.symptomId)?.navn ?: "", onEndre = { ark = Ark.Endre(h.id) }) }
        }

        if (d.faste.isNotEmpty()) {
            Overskrift("Faste plager · trykk når de er verre")
            d.faste.forEach { s ->
                FastKort(s, d.maksPerDag(s.id, dager), d.fysioDenneUka(s.id, idag), onTrykk = { ark = Ark.Ny(s.id) })
            }
        }

        if (d.inn.syklusPa) SyklusRad(d, idag)

        Overskrift("Logg noe nytt")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            d.episoder.forEach { s -> AssistChip(onClick = { ark = Ark.Ny(s.id) }, label = { Text(s.navn) }) }
            AssistChip(onClick = { ark = Ark.NyttSymptom }, label = { Text("Nytt") }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) })
            val bra = d.erBraDag(idag)
            FilterChip(selected = bra, onClick = { Handling.braDag(ctx, idag, !bra) }, label = { Text("Bra dag") },
                leadingIcon = { Icon(Icons.Outlined.Spa, null, Modifier.size(18.dp)) })
        }

        val iDag = d.paDag(idag)
        if (iDag.isNotEmpty()) {
            Overskrift("I dag")
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) {
                Column(Modifier.fillMaxWidth().padding(vertical = 4.dp)) {
                    iDag.forEach { h -> LoggRad(h, d.symptom(h.symptomId)?.navn ?: "", onTrykk = { ark = Ark.Endre(h.id) }) }
                }
            }
        }
        Spacer(Modifier.height(80.dp))
    }

    ark?.let { a -> LoggArk(d, a, onLukk = { ark = null }, onByttTil = { ark = it }) }
}

@Composable
fun Overskrift(tekst: String) {
    Text(tekst, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 18.dp, bottom = 6.dp))
}

@Composable
private fun HjalpKort(h: Hendelse, navn: String) {
    val ctx = LocalContext.current.applicationContext
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, modifier = Modifier.padding(top = 10.dp)) {
        Column(Modifier.fillMaxWidth().padding(14.dp)) {
            Text("Hjalp ${h.tatt}?", style = MaterialTheme.typography.titleMedium)
            Text("Mot ${navn.lowercase()} kl. ${h.start.atZone(Klokke.sone).format(Kl)}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(Modifier.padding(top = 8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = { Handling.virket(ctx, h.id, 2) }) { Text("Ja") }
                FilledTonalButton(onClick = { Handling.virket(ctx, h.id, 1) }) { Text("Litt") }
                FilledTonalButton(onClick = { Handling.virket(ctx, h.id, 0) }) { Text("Nei") }
            }
        }
    }
}

@Composable
private fun PagaarKort(h: Hendelse, navn: String, onEndre: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val varighet = Duration.between(h.start, Klokke.naa()).toMinutes()
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerHigh, modifier = Modifier.padding(bottom = 8.dp)) {
        Column(Modifier.fillMaxWidth().padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.Bolt, null, Modifier.size(18.dp))
                Spacer(Modifier.width(6.dp)); Text("$navn · ${if (varighet < 60) "$varighet min" else "${varighet / 60} t ${varighet % 60} min"}",
                    style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                StyrkeMerke(h.styrke)
            }
            Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(onClick = onEndre) { Text("Bedre") }
                OutlinedButton(onClick = onEndre) { Text("Verre") }
                Button(onClick = { Handling.over(ctx, h.id) }) { Text("Over") }
            }
        }
    }
}

@Composable
fun StyrkeMerke(n: Int) {
    Box(Modifier.size(28.dp).clip(CircleShape).background(styrkeFarge(n)), contentAlignment = Alignment.Center) {
        Text("$n", style = MaterialTheme.typography.labelLarge)
    }
}

@Composable
private fun FastKort(s: Symptom, maks: List<Int?>, fysioGjort: Int, onTrykk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    Surface(onClick = onTrykk, shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer,
        modifier = Modifier.padding(bottom = 8.dp).semantics { contentDescription = "${s.navn}, logg at den er verre" }) {
        Column(Modifier.fillMaxWidth().padding(14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(s.navn, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                // Liten graf: høyeste nivå per dag de siste 14 dagene. Tom dag = vanlig nivå.
                Row(Modifier.height(18.dp).padding(end = 8.dp), verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(2.dp)) {
                    maks.forEach { v ->
                        Box(Modifier.width(3.dp).fillMaxHeight(((v ?: s.vanlig) / 10f).coerceIn(0.12f, 1f))
                            .background(if (v != null) p.aksent2 else p.aksent2.copy(alpha = 0.3f), RoundedCornerShape(1.dp)))
                    }
                }
                Text("vanlig ${s.vanlig}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (s.fysioPerUke > 0) Row(Modifier.padding(top = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.SelfImprovement, null, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.width(6.dp)); Text("Fysioøvelser $fysioGjort av ${s.fysioPerUke} denne uka", style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                FilledTonalButton(onClick = { Handling.fysioGjort(ctx, s) }, contentPadding = PaddingValues(horizontal = 12.dp)) {
                    Icon(Icons.Outlined.Check, null, Modifier.size(16.dp)); Spacer(Modifier.width(4.dp)); Text("Gjort")
                }
            }
        }
    }
}

@Composable
private fun SyklusRad(d: Data, idag: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    val dag = d.mensDag(idag)
    val aapen = d.aktiveMens().lastOrNull()?.let { it.slutt == null && dag != null } == true
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.padding(top = 8.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Outlined.WaterDrop, null, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            val sist = d.aktiveMens().lastOrNull { !it.start.isAfter(idag) }
            val tekst = when {
                dag != null -> "Mens dag $dag"
                sist != null -> "Syklusdag ${java.time.temporal.ChronoUnit.DAYS.between(sist.start, idag) + 1}"
                else -> "Syklus"
            }
            Spacer(Modifier.width(6.dp)); Text(tekst, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
            if (aapen) TextButton(onClick = { Handling.mensFerdig(ctx, idag) }) { Text("Ferdig") }
            else if (dag == null) TextButton(onClick = { Handling.mensStartet(ctx, idag) }) { Text("Mens startet") }
        }
    }
}

@Composable
fun LoggRad(h: Hendelse, navn: String, onTrykk: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onTrykk).padding(horizontal = 14.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(h.start.atZone(Klokke.sone).format(Kl), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.width(52.dp))
        Column(Modifier.weight(1f)) {
            Text(navn + if (h.pagaar) " · pågår" else "", style = MaterialTheme.typography.bodyLarge)
            val ekstra = listOfNotNull(h.sted.takeIf { it.isNotBlank() }, h.hodeDetaljer().takeIf { it.isNotEmpty() }?.joinToString(", "), h.tatt.takeIf { it.isNotBlank() }?.let { "tok $it" },
                h.slutt?.let { "${Analyse.varighetTekst(Duration.between(h.start, it).toMinutes())}" }).joinToString(" · ")
            if (ekstra.isNotBlank()) Text(ekstra, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        StyrkeMerke(h.topp)
    }
}

/**
 * Loggearket. Ett trykk på et tall lagrer med en gang (angre-boble). Detaljene under kan legges til, men trengs ikke.
 * Lukkes med sveip eller «Ferdig» – alt er allerede lagret.
 */
@Composable
fun LoggArk(d: Data, ark: Ark, onLukk: () -> Unit, onByttTil: (Ark) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val state = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var hendelseId by remember(ark) { mutableStateOf((ark as? Ark.Endre)?.hendelseId) }
    // Angre inne i arket: boblen nederst ligger bak arket mens det er åpent (gk 21.12.2026).
    var angre by remember(ark) { mutableStateOf<(() -> Unit)?>(null) }
    val h = hendelseId?.let { id -> d.logget.firstOrNull { it.id == id } }
    val symptom = when (ark) {
        is Ark.Ny -> d.symptom(ark.symptomId)
        is Ark.Endre -> h?.let { d.symptom(it.symptomId) }
        Ark.NyttSymptom -> null
    }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = state) {
        Column(Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 28.dp)) {
            if (ark == Ark.NyttSymptom) { NyttSymptomInnhold(onLaget = { onByttTil(Ark.Ny(it.id)) }); return@Column }
            if (symptom == null) return@Column
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(symptom.navn, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                angre?.let { a -> TextButton(onClick = { a(); angre = null; no.sparhell.felles.angreBoble.value = null; onLukk() }) { Text("Angre") } }
            }
            Text(if (h == null) "Hvor ille nå?" else "Hvor ille nå? Logget kl. ${h.start.atZone(Klokke.sone).format(Kl)}",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(Modifier.fillMaxWidth().padding(vertical = 14.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                (1..10).forEach { n ->
                    val valgt = h?.styrke == n
                    val vanlig = symptom.type == Type.FAST && symptom.vanlig == n
                    Box(
                        Modifier.size(30.dp).clip(CircleShape)
                            .background(if (valgt) MaterialTheme.colorScheme.primary else styrkeFarge(n))
                            .then(if (vanlig) Modifier.border(1.5.dp, MaterialTheme.colorScheme.outline, CircleShape) else Modifier)
                            .clickable {
                                if (h == null) {
                                    hendelseId = Handling.logg(ctx, symptom, n, (ark as? Ark.Ny)?.dato?.let { LocalDate.parse(it) })
                                    angre = no.sparhell.felles.angreBoble.value?.angre
                                }
                                else if (h.pagaar) Handling.nyStyrke(ctx, h.id, n)
                                else Handling.endre(ctx, h.id) { it.copy(styrke = n, topp = n) }
                            }
                            .semantics { contentDescription = "Styrke $n" },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("$n", style = MaterialTheme.typography.labelLarge, fontWeight = if (valgt) FontWeight.Bold else FontWeight.Normal,
                            color = if (valgt) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface)
                    }
                }
            }
            if (symptom.type == Type.FAST) Text("Ring rundt = vanlig nivå", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            if (h == null) {
                Text("Detaljer kan legges til etterpå, men trengs ikke.", style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp))
                return@Column
            }
            Detaljer(d, symptom, h)
            Row(Modifier.fillMaxWidth().padding(top = 16.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (h.pagaar) OutlinedButton(onClick = { Handling.over(ctx, h.id); onLukk() }) { Text("Over") }
                TextButton(onClick = { Handling.slett(ctx, h.id); onLukk() }) { Icon(Icons.Outlined.Delete, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Slett") }
                Spacer(Modifier.weight(1f))
                Button(onClick = onLukk) { Text("Ferdig") }
            }
        }
    }
}

@Composable
private fun Detaljer(d: Data, s: Symptom, h: Hendelse) {
    val ctx = LocalContext.current.applicationContext
    if (s.navn.contains("hode", true)) {
        Overskrift("Hvor sitter den?")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            STED_HODE.forEach { st -> FilterChip(selected = h.sted == st, onClick = { Handling.endre(ctx, h.id) { it.copy(sted = if (it.sted == st) "" else st) } }, label = { Text(st) }) }
        }
    }
    if (s.navn.contains("hode", true)) {
        Overskrift("Hvilken side av hodet?")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            SIDE_HODE.forEach { si -> FilterChip(selected = h.hodeSide == si, onClick = { Handling.endre(ctx, h.id) { it.copy(hodeSide = if (it.hodeSide == si) "" else si) } }, label = { Text(si) }) }
        }
        Overskrift("Øyne og syn")
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            FilterChip(selected = h.ondtOye, onClick = { Handling.endre(ctx, h.id) { it.copy(ondtOye = !it.ondtOye) } }, label = { Text("Vondt i øyet") })
            FilterChip(selected = h.ondtRundtOye, onClick = { Handling.endre(ctx, h.id) { it.copy(ondtRundtOye = !it.ondtRundtOye) } }, label = { Text("Vondt rundt øyet") })
            FilterChip(selected = h.sparklies, onClick = { Handling.endre(ctx, h.id) { it.copy(sparklies = !it.sparklies) } }, label = { Text("Ser sparklies") })
        }
    }
    TidDetalj(h)
    Overskrift("Tok du noe?")
    var annet by remember(h.id) { mutableStateOf(false) }
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        d.medisiner().take(5).forEach { m -> FilterChip(selected = h.tatt == m, onClick = { Handling.tok(ctx, h.id, if (h.tatt == m) "" else m) }, label = { Text(m) }) }
        FilterChip(selected = annet, onClick = { annet = !annet }, label = { Text("Annet") })
    }
    if (annet) {
        var tekst by remember(h.id) { mutableStateOf("") } // ikke rememberSaveable: teksten kunne dukke opp på en annen logging etter rotering
        OutlinedTextField(tekst, { tekst = it }, label = { Text("Hva tok du?") }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(top = 8.dp),
            trailingIcon = { TextButton(enabled = tekst.isNotBlank(), onClick = { Handling.tok(ctx, h.id, tekst.trim()); annet = false }) { Text("Lagre") } })
    }
    if (h.tatt.isNotBlank()) Text("Appen spør om to timer om det hjalp.", style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 6.dp))

    Overskrift("Kan det henge sammen med noe?")
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        (STANDARD_UTLOSERE + d.logget.flatMap { it.utlosere }).distinct().forEach { u ->
            val pa = u in h.utlosere
            FilterChip(selected = pa, onClick = { Handling.endre(ctx, h.id) { it.copy(utlosere = if (pa) it.utlosere - u else it.utlosere + u) } }, label = { Text(u) })
        }
    }
    Overskrift("Notat")
    var notat by remember(h.id) { mutableStateOf(h.notat) }
    OutlinedTextField(notat, { notat = it; Handling.endre(ctx, h.id) { x -> x.copy(notat = it) } }, modifier = Modifier.fillMaxWidth(), minLines = 2)
}

@Composable
private fun NyttSymptomInnhold(onLaget: (Symptom) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var navn by remember { mutableStateOf("") }
    var fast by remember { mutableStateOf(false) }
    Text("Nytt symptom", style = MaterialTheme.typography.titleLarge)
    OutlinedTextField(navn, { navn = it }, label = { Text("Hva kjenner du?") }, singleLine = true, modifier = Modifier.fillMaxWidth().padding(top = 12.dp))
    Row(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterChip(selected = !fast, onClick = { fast = false }, label = { Text("Kommer og går") })
        FilterChip(selected = fast, onClick = { fast = true }, label = { Text("Nesten alltid der") })
    }
    Button(enabled = navn.isNotBlank(), onClick = { onLaget(Handling.nyttSymptom(ctx, navn, if (fast) Type.FAST else Type.EPISODE)) },
        modifier = Modifier.fillMaxWidth().padding(top = 16.dp)) { Text("Legg til") }
}

private val DagTid: DateTimeFormatter = DateTimeFormatter.ofPattern("EEE d. MMM 'kl.' HH:mm", java.util.Locale("nb", "NO"))

/** Start og slutt kan rettes i ettertid: trykk på tiden, velg dato og så klokkeslett. Slutt kan legges inn når hun glemte å trykke «Over». */
@Composable
private fun TidDetalj(h: Hendelse) {
    val ctx = LocalContext.current.applicationContext
    var velger by remember(h.id) { mutableStateOf<String?>(null) }
    var feil by remember(h.id) { mutableStateOf<String?>(null) }
    Overskrift("Tid")
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        TidRad("Start", h.start.atZone(Klokke.sone).format(DagTid), "Endre start") { feil = null; velger = "start" }
        TidRad("Slutt", h.slutt?.atZone(Klokke.sone)?.format(DagTid) ?: if (h.pagaar) "Pågår" else "Ikke lagt inn",
            if (h.slutt == null) "Legg inn sluttid" else "Endre slutt") { feil = null; velger = "slutt" }
    }
    feil?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error, modifier = Modifier.padding(top = 4.dp)) }
    velger?.let { hvilken ->
        val start = hvilken == "start"
        TidVelger(tittel = if (start) "Når startet det?" else "Når gikk det over?", start = if (start) h.start else (h.slutt ?: Klokke.naa()),
            onAvbryt = { velger = null },
            onVelg = { t ->
                velger = null
                feil = if (start) Handling.settTid(ctx, h.id, t, h.slutt) else Handling.settTid(ctx, h.id, h.start, t)
            })
    }
}

@Composable
internal fun TidRad(navn: String, verdi: String, knapp: String, onTrykk: () -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Text(navn, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(56.dp))
        Text(verdi, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        TextButton(onClick = onTrykk) { Text(knapp) }
    }
}

/** Først dato, så klokkeslett. */
@Composable
private fun TidVelger(tittel: String, start: java.time.Instant, onAvbryt: () -> Unit, onVelg: (java.time.Instant) -> Unit) {
    val lokal = start.atZone(Klokke.sone)
    var dato by remember { mutableStateOf<LocalDate?>(null) }
    if (dato == null) {
        val ds = rememberDatePickerState(initialSelectedDateMillis = lokal.toLocalDate().atStartOfDay(java.time.ZoneOffset.UTC).toInstant().toEpochMilli())
        DatePickerDialog(onDismissRequest = onAvbryt,
            confirmButton = { TextButton(onClick = { ds.selectedDateMillis?.let { dato = java.time.Instant.ofEpochMilli(it).atZone(java.time.ZoneOffset.UTC).toLocalDate() } }) { Text("Neste") } },
            dismissButton = { TextButton(onClick = onAvbryt) { Text("Avbryt") } }) {
            DatePicker(ds, title = { Text(tittel, modifier = Modifier.padding(start = 24.dp, top = 16.dp)) })
        }
    } else {
        val ts = rememberTimePickerState(lokal.hour, lokal.minute, is24Hour = true)
        AlertDialog(onDismissRequest = onAvbryt, title = { Text("Klokkeslett") },
            text = { TimePicker(ts) },
            confirmButton = { TextButton(onClick = { onVelg(dato!!.atTime(ts.hour, ts.minute).atZone(Klokke.sone).toInstant()) }) { Text("Lagre") } },
            dismissButton = { TextButton(onClick = onAvbryt) { Text("Avbryt") } })
    }
}
