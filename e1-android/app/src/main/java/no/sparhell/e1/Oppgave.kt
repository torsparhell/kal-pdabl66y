@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e1

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.EventAvailable
import androidx.compose.material.icons.outlined.NotificationsActive
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PlayArrow
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import no.sparhell.felles.Norsk
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

private val faner = listOf("Status", "Notater", "Endre", "Historikk")
private val dagTid = DateTimeFormatter.ofPattern("d. MMM yyyy, HH:mm", Norsk)

@Composable
fun OppgaveSkjerm(d: Data, o: Oppgave, startFane: Int, idag: LocalDate, onTilbake: () -> Unit, onPerson: () -> Unit) {
    val k = LocalDrakt.current
    var fane by rememberSaveable { mutableIntStateOf(startFane) }
    val rull = faner.map { rememberScrollState() }
    Column(Modifier.fillMaxSize().background(k.papir)) {
        Topp(o.navn, k.papir, k.blekk, d, "Oppgave: ${faner[fane]}", onTilbake, onPerson)
        Row(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 4.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            faner.forEachIndexed { i, t -> Valgknapp(t, fane == i, Modifier.weight(if (i == 0 || i == 2) 0.85f else 1.1f)) { fane = i } }
        }
        Column(Modifier.weight(1f).fillMaxWidth().verticalScroll(rull[fane]).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 80.dp)) {
            when (fane) { 0 -> StatusFane(d, o, idag); 1 -> NotatFane(o); 2 -> EndreFane(d, o, onTilbake); else -> HistorikkFane(d, o, idag) }
        }
    }
}

@Composable
private fun StatusFane(d: Data, o: Oppgave, idag: LocalDate) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val s = d.status(o, idag)
    var velgDag by rememberSaveable { mutableStateOf(false) }
    if (o.harFrist) { Spacer(Modifier.height(10.dp)); DagerSidenGraf(d, o, idag, idag) }
    Row(Modifier.fillMaxWidth().padding(vertical = 14.dp)) {
        Tallfelt("Hvor ofte", Modifier.weight(1f)) { Text(if (o.harFrist) hverTekst(o) else "Når som helst", color = k.blekk, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) }
        if (d.oppsett.innsatsPa) Tallfelt("Innsats", Modifier.weight(1f)) { Hjerter(o.innsats, k.plomme, Modifier.padding(top = 3.dp), av = 3, storrelse = 20.dp) }
        Tallfelt("Frist", Modifier.weight(1f)) { Text(statusTekst(s), color = k.blekk, fontSize = 18.sp, fontWeight = FontWeight.SemiBold) }
    }
    if (s.frist != null && s.tilstand != Tilstand.FERIE) Box(Modifier.fillMaxWidth().clip(LiteBlad).background(k.rose).padding(14.dp)) { Maler(s, Modifier.fillMaxWidth(), 28.dp) }
    Box(Modifier.padding(top = 14.dp).fillMaxWidth().clip(Blad).background(k.plomme).clickable(role = Role.Button) { Handling.gjort(ctx, o.id) }.padding(20.dp), contentAlignment = Alignment.Center) {
        Text("Gjort nå", color = Color.White, fontSize = 23.sp, fontWeight = FontWeight.SemiBold)
    }
    Row(Modifier.padding(top = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Snarvei(Icons.Outlined.EventAvailable, "Gjort før", Modifier.weight(1f)) { velgDag = true }
        if (o.harFrist) {
            Snarvei(if (o.pauseSiden == null) Icons.Outlined.Pause else Icons.Outlined.PlayArrow, if (o.pauseSiden == null) "Pause" else "Fortsett", Modifier.weight(1f)) { Handling.pause(ctx, o.id) }
            Snarvei(Icons.Outlined.NotificationsActive, "Trengs nå", Modifier.weight(1f)) { Handling.trengsNaa(ctx, o.id) }
        }
    }
    Text(hvemTekst(d, o) + if (o.paOmgang) ", på omgang" else "", Modifier.padding(top = 16.dp), color = k.dus, fontSize = 15.sp)
    if (velgDag) DagVelger(idag, bareFortid = true, knapp = "Lagre som gjort", onLukk = { velgDag = false }) { velgDag = false; Handling.gjort(ctx, o.id, it) }
}

@Composable
private fun Tallfelt(navn: String, modifier: Modifier, innhold: @Composable () -> Unit) = Column(modifier) { Text(navn, color = LocalDrakt.current.dus, fontSize = 13.sp); innhold() }

@Composable
private fun Snarvei(ikon: ImageVector, tekst: String, modifier: Modifier, onKlikk: () -> Unit) {
    val k = LocalDrakt.current
    Column(modifier.clip(LiteBlad).background(k.kort).clickable(role = Role.Button, onClick = onKlikk).padding(vertical = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(ikon, null, tint = k.plomme); Text(tekst, color = k.blekk, fontSize = 14.sp)
    }
}

@Composable
private fun NotatFane(o: Oppgave) {
    val ctx = LocalContext.current.applicationContext
    Etikett("Notater")
    AutoFelt("notat-${o.id}", o.notat, "Skriv noe det er lurt å huske", flereLinjer = true, maks = 4000, tillatTom = true) { t -> Handling.endre(ctx, o.id) { it.copy(notat = t) } }
}

@Composable
private fun Maneder(valgt: List<Int>, endre: ((Oppgave) -> Oppgave) -> Unit) = Rekke(Modifier.padding(top = 8.dp)) {
    for (i in 1..12) Valgknapp(manedKort(i), i in valgt) {
        endre { x -> val l = x.maneder ?: emptyList(); val ny = if (i in l) l - i else (l + i).sorted(); if (ny.isEmpty()) x else x.copy(maneder = ny) }
    }
}

@Composable
private fun EndreFane(d: Data, o: Oppgave, onBorte: () -> Unit) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    fun endre(f: (Oppgave) -> Oppgave) = Handling.endre(ctx, o.id, f)
    Etikett("Navn"); AutoFelt("navn-${o.id}", o.navn, "Navnet på oppgaven") { t -> endre { it.copy(navn = t) } }
    Etikett("Type"); Rekke { Valgknapp("Fast intervall", o.type == FAST) { endre { if (it.type == FASTE) it.copy(type = FAST, maneder = null) else it.copy(type = FAST) } }
        Valgknapp("Faste måneder", o.type == FASTE) { endre { it.copy(type = FASTE, maneder = it.maneder ?: listOf(Klokke.idag().monthValue)) } }; Valgknapp("Når som helst", o.type == NAR_SOM_HELST) { endre { it.copy(type = NAR_SOM_HELST) } } }
    if (o.type == FAST) {
        Etikett("Hvor ofte")
        Row(verticalAlignment = Alignment.CenterVertically) {
            IkonKnapp(Icons.Outlined.Remove, "Sjeldnere tall", k.plomme) { endre { it.copy(hver = (it.hver - 1).coerceAtLeast(1)) } }
            Text("${o.hver}", Modifier.widthIn(min = 44.dp), color = k.blekk, fontSize = 27.sp, fontWeight = FontWeight.SemiBold, textAlign = androidx.compose.ui.text.style.TextAlign.Center)
            IkonKnapp(Icons.Outlined.Add, "Høyere tall", k.plomme) { endre { it.copy(hver = (it.hver + 1).coerceAtMost(999)) } }
            Rekke(Modifier.padding(start = 8.dp)) { listOf("dager" to "dager", "uker" to "uker", "maneder" to "md.").forEach { (id, t) -> Valgknapp(t, o.enhet == id) { endre { it.copy(enhet = id) } } } }
        }
        Etikett("Sesong")
        val m = LocalDate.now().monthValue
        Rekke { Valgknapp("Hele året", o.maneder == null) { endre { it.copy(maneder = null) } }; Valgknapp("Bare noen måneder", o.maneder != null) { endre { if (it.maneder == null) it.copy(maneder = listOf(m)) else it } } }
        if (o.maneder != null) Maneder(o.maneder, ::endre)
    }
    if (o.type == FASTE) { Etikett("Måneder"); Maneder(o.maneder ?: emptyList(), ::endre) }
    if (d.oppsett.innsatsPa) {
        Etikett("Innsats")
        Row(verticalAlignment = Alignment.CenterVertically) {
            IkonKnapp(Icons.Outlined.Remove, "Mindre innsats", k.plomme) { endre { it.copy(innsats = (it.innsats - 1).coerceAtLeast(0)) } }
            Hjerter(o.innsats, k.plomme, av = 3, storrelse = 28.dp)
            IkonKnapp(Icons.Outlined.Add, "Mer innsats", k.plomme) { endre { it.copy(innsats = (it.innsats + 1).coerceAtMost(3)) } }
        }
    }
    Etikett("Hvem")
    Rekke {
        Valgknapp("Alle", o.hvem.isEmpty()) { endre { it.copy(hvem = emptyList()) } }
        d.personer.forEach { p -> Valgknapp(p.navn, p.id in o.hvem) { endre { it.copy(hvem = listOf(p.id), paOmgang = false) } } }
    }
    if (o.hvem.size != 1) Rekke(Modifier.padding(top = 8.dp)) {
        Valgknapp("På omgang", o.paOmgang) { endre { it.copy(paOmgang = !it.paOmgang) } }
        if (o.paOmgang) d.personer.forEach { p -> Valgknapp("${p.navn} sin tur", o.tur == p.id) { endre { it.copy(tur = p.id) } } }
    }
    Etikett("Rom"); Rekke { d.aktiveRom.forEach { r -> Valgknapp(r.navn, r.id == o.romId) { endre { it.copy(romId = r.id) } } } }
    Etikett("Ferdig med oppgaven?")
    Rekke {
        if (o.arkivert) Valgknapp("Hent tilbake", false) { Handling.arkiver(ctx, o.id, false) } else Valgknapp("Arkiver", false) { Handling.arkiver(ctx, o.id, true); onBorte() }
        Valgknapp("Slett", false) { onBorte(); Handling.slettOppgave(ctx, o.id) }
    }
}

@Composable
private fun HistorikkFane(d: Data, o: Oppgave, idag: LocalDate) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val l = d.gjort(o.id)
    var vis by rememberSaveable { mutableIntStateOf(30) }
    var maned by rememberSaveable { mutableStateOf(idag.withDayOfMonth(1).toString()) }
    val m = LocalDate.parse(maned)
    ManedVelger(m, idag, l.lastOrNull()?.tid?.dato() ?: idag) { maned = it.toString() }
    if (o.harFrist) DagerSidenGraf(d, o, if (m.plusMonths(1).isAfter(idag)) idag else m.plusMonths(1).minusDays(1), idag)
    else DagGraf(remember(l, maned) { perDag(d.copy(historikk = l), m, d.personerI(l)) }, d.personerI(l).map { mork(hexFarge(it.farge), 0.92f) })
    val snitt = d.snitt(o.id)
    if (snitt != null) Column(Modifier.padding(top = 12.dp).fillMaxWidth().clip(LiteBlad).background(k.rose).padding(horizontal = 16.dp, vertical = 11.dp)) {
        Text(if (snitt <= 1) "I snitt hver dag" else "I snitt hver $snitt. dag", color = Color.White, fontSize = 19.sp, fontWeight = FontWeight.SemiBold)
        if (o.type == FAST) Text(if (d.intervall(o) == 1) "Målet er hver dag" else "Målet er hver ${d.intervall(o)}. dag", color = Color.White, fontSize = 14.sp)
    }
    if (l.isEmpty()) Text("Ikke gjort ennå. Neste gang havner her.", Modifier.padding(top = 20.dp), color = k.dus, fontSize = 16.sp)
    l.take(vis).forEach { g ->
        Row(Modifier.fillMaxWidth().heightIn(min = 52.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(dagTid.format(g.tid.atZone(Klokke.sone)), Modifier.weight(1f), color = k.blekk, fontSize = 16.sp)
            d.person(g.person)?.let { PersonLapp(it) }
            IkonKnapp(Icons.Outlined.DeleteOutline, "Ta bort", k.dus) { Handling.slettGjort(ctx, g) }
        }
        HorizontalDivider(color = k.linje)
    }
    if (l.size > vis) TextButton(onClick = { vis += 100 }) { Text("Se flere, ${l.size - vis} til", color = k.plomme, fontSize = 16.sp) }
}

@Composable
fun DagVelger(start: LocalDate, bareFortid: Boolean, knapp: String, onLukk: () -> Unit, onValgt: (LocalDate) -> Unit) {
    val idag = Klokke.idag()
    val s = rememberDatePickerState(start.atStartOfDay().toInstant(ZoneOffset.UTC).toEpochMilli(), selectableDates = object : SelectableDates {
        override fun isSelectableDate(utcTimeMillis: Long) = !bareFortid || !java.time.Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate().isAfter(idag)
    })
    DatePickerDialog(onDismissRequest = onLukk, dismissButton = { TextButton(onClick = onLukk) { Text("Avbryt") } },
        confirmButton = { TextButton(onClick = { s.selectedDateMillis?.let { onValgt(java.time.Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) } }) { Text(knapp) } }) { DatePicker(s) }
}
