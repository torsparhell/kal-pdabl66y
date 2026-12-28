package no.sparhell.e1

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import no.sparhell.felles.Norsk
import java.time.LocalDate
import java.time.format.DateTimeFormatter

private val dagNavn = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)
private val klokke = DateTimeFormatter.ofPattern("HH:mm", Norsk)
fun dagTekst(d: LocalDate) = dagNavn.format(d).replaceFirstChar { it.uppercase() }

@Composable
private fun PersonValg(d: Data, valgt: String?, onValgt: (String?) -> Unit) { Valgknapp("Alle", valgt == null) { onValgt(null) }; d.personer.forEach { p -> Valgknapp(p.navn, valgt == p.id) { onValgt(p.id) } } }

@Composable
private fun Gruppetopp(tekst: String, d: Data, n: Int) = Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 14.dp, top = 14.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
    Text(tekst, Modifier.weight(1f), color = Color.White, fontSize = 18.sp, fontWeight = FontWeight.SemiBold)
    Text("$n ", color = Color.White, fontSize = 17.sp); if (d.oppsett.innsatsPa) Hjerter(1, Color.White)
}

@Composable
fun AGjoreSkjerm(d: Data, idag: LocalDate, onTilbake: () -> Unit, onOppgave: (String) -> Unit, onPerson: () -> Unit) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    var innen by rememberSaveable { mutableIntStateOf(0) }
    var alle by rememberSaveable { mutableStateOf(false) }
    var valgt by rememberSaveable { mutableStateOf<String?>(null) }
    var orden by rememberSaveable { mutableIntStateOf(0) }
    val rull = androidx.compose.foundation.lazy.rememberLazyListState()
    val person = if (alle) null else valgt ?: Valg.hvem(d)
    val rader = remember(d, idag, innen, person) {
        sortert(d, d.aktive.filter { d.gjelder(it, person) }, idag).filter { (_, s) -> (s.bor || s.tilstand == Tilstand.VENTER) && s.dagerIgjen <= innen }
    }
    fun vekt(l: List<Pair<Oppgave, Status>>) = l.sumOf { d.vekt(it.first.innsats) }
    val grupper: List<Pair<String, List<Pair<Oppgave, Status>>>> = when (orden) {
        1 -> d.aktiveRom.mapNotNull { r -> rader.filter { it.first.romId == r.id }.takeIf { it.isNotEmpty() }?.let { r.navn to it } }
        2 -> listOf(3 to "Tunge", 2 to "Middels", 1 to "Lette", 0 to "Uten innsats").mapNotNull { (n, t) -> rader.filter { it.first.innsats == n }.takeIf { it.isNotEmpty() }?.let { t to it } }
        else -> rader.groupBy { maxOf(it.second.frist ?: idag, idag) }.toSortedMap().map { dagTekst(it.key) to it.value }
    }
    Column(Modifier.fillMaxSize().background(k.liste)) {
        Topp("Å gjøre", k.liste, Color.White, d, "Å gjøre", onTilbake, onPerson)
        Column(Modifier.fillMaxWidth().background(k.papir).padding(horizontal = 12.dp, vertical = 9.dp), verticalArrangement = Arrangement.spacedBy(7.dp)) {
            Rekke { listOf(0 to "I dag", 1 to "1 dag", 2 to "2 dager", 7 to "1 uke", 30 to "1 md.").forEach { (n, t) -> Valgknapp(t, innen == n) { innen = n } } }
            Rekke { PersonValg(d, person) { alle = it == null; valgt = it }; val navn = listOf("Dato", "Rom", "Innsats"); Valgknapp("Sortert: ${navn[orden]}", false) { orden = (orden + 1) % 3 } }
        }
        DraForAaHente(Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), rull) {
                if (rader.isEmpty()) item { Text("Ingenting som må gjøres her nå. Så fint.", Modifier.padding(24.dp), color = Color.White, fontSize = 18.sp) }
                grupper.forEachIndexed { nr, (navn, l) ->
                    item(key = "g$nr") { Gruppetopp(navn, d, vekt(l)) }
                    items(l, key = { it.first.id }) { (o, s) -> OppgaveRad(d, o, s, d.romFor(o)?.navn, { onOppgave(o.id) }) { rull.requestScrollToItem(rull.firstVisibleItemIndex, rull.firstVisibleItemScrollOffset); Handling.gjort(ctx, o.id) } }
                }
            }
        }
        Sum(d, gjortIDag(d, idag) { person == null || it.person == person }, vekt(rader), k.listeBunn)
    }
}

@Composable
fun GjortSkjerm(d: Data, idag: LocalDate, onTilbake: () -> Unit, onOppgave: (String) -> Unit, onPerson: () -> Unit) {
    val k = LocalDrakt.current
    var oversikt by rememberSaveable { mutableStateOf(false) }
    var maned by rememberSaveable { mutableStateOf(idag.withDayOfMonth(1).toString()) }
    var person by rememberSaveable { mutableStateOf<String?>(null) }
    var orden by rememberSaveable { mutableIntStateOf(0) }
    val m = LocalDate.parse(maned)
    val rader = remember(d.historikk, maned, person) { d.historikk.filter { g -> val t = g.tid.dato(); t.year == m.year && t.month == m.month && (person == null || g.person == person) }.sortedByDescending { it.tid } }
    val forste = remember(d.historikk) { d.historikk.minOfOrNull { it.tid }?.dato() ?: idag }
    Column(Modifier.fillMaxSize().background(if (oversikt) k.papir else k.liste)) {
        Topp("Gjort", k.liste, Color.White, d, "Gjort", onTilbake, onPerson)
        Column(Modifier.fillMaxWidth().background(k.papir).padding(start = 12.dp, end = 12.dp, bottom = 9.dp)) {
            ManedVelger(m, idag, forste) { maned = it.toString() }
            Rekke { PersonValg(d, person) { person = it }; if (!oversikt) { val navn = listOf("Dato", "Rom", "Person"); Valgknapp("Sortert: ${navn[orden]}", false) { orden = (orden + 1) % 3 } } }
        }
        if (oversikt) Oversikt(d, m, idag, person, Modifier.weight(1f)) else {
            fun vekt(l: List<Gjort>) = l.sumOf { d.vekt(it.innsats) }
            val grupper: List<Pair<String, List<Gjort>>> = when (orden) {
                1 -> rader.groupBy { g -> d.oppgave(g.oppgaveId)?.let { d.romFor(it)?.navn } ?: "Uten rom" }.toSortedMap().toList()
                2 -> rader.groupBy { (d.person(it.person) ?: UKJENT).navn }.toSortedMap().toList()
                else -> rader.groupBy { it.tid.dato() }.map { dagTekst(it.key) to it.value }
            }
            LazyColumn(Modifier.weight(1f).fillMaxWidth()) {
                if (rader.isEmpty()) item { Text("Ingenting er krysset av i ${manedNavn(m).lowercase()}.", Modifier.padding(24.dp), color = Color.White, fontSize = 17.sp) }
                grupper.forEachIndexed { nr, (navn, l) ->
                    item(key = "g$nr") { Gruppetopp(navn, d, vekt(l)) }
                    items(l, key = { it.id }) { g ->
                        val o = d.oppgave(g.oppgaveId)
                        Column(Modifier.clickable { onOppgave(g.oppgaveId) }.padding(horizontal = 14.dp)) {
                            Row(Modifier.fillMaxWidth().heightIn(min = 60.dp).padding(vertical = 7.dp), verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(o?.navn ?: "", color = Color.White, fontSize = 18.sp, lineHeight = 22.sp)
                                    val tid = g.tid.atZone(Klokke.sone)
                                    Text(listOfNotNull(o?.let { d.romFor(it)?.navn }, if (orden == 0) null else DateTimeFormatter.ofPattern("d. MMM", Norsk).format(tid), klokke.format(tid)).joinToString(" · "), color = Color.White.copy(alpha = 0.85f), fontSize = 13.sp)
                                }
                                if (d.oppsett.innsatsPa) Hjerter(g.innsats, Color.White, Modifier.padding(end = 10.dp))
                                d.person(g.person)?.let { PersonLapp(it) }
                            }
                            HorizontalDivider(color = Color.White.copy(alpha = 0.35f))
                        }
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth().background(k.listeBunn).navigationBarsPadding().padding(8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
            listOf("Liste" to false, "Oversikt" to true).forEach { (t, v) ->
                Box(Modifier.clip(LiteBlad).background(if (oversikt == v) Color(0xFFF7DDEA) else Color.Transparent).clickable { oversikt = v }.padding(horizontal = 26.dp, vertical = 10.dp)) {
                    Text(t, color = if (oversikt == v) Color(0xFF4B1D3A) else Color.White, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
    }
}

@Composable
private fun Oversikt(d: Data, m: LocalDate, idag: LocalDate, person: String?, modifier: Modifier) {
    val k = LocalDrakt.current
    val med = remember(d.historikk, d.personer, m, person) { if (person != null) d.personer.filter { it.id == person } else d.personerI(d.historikk.filter { g -> val t = g.tid.dato(); t.year == m.year && t.month == m.month }) }
    val verdier = remember(d.historikk, d.oppsett, m, med) { perDag(d, m, med) }
    val farger = med.map { mork(hexFarge(it.farge), 0.92f) }
    val sum = verdier.sumOf { it.sum() }
    val til = if (m.year == idag.year && m.month == idag.month) idag.dayOfMonth else m.lengthOfMonth()
    Column(modifier.fillMaxWidth().background(k.papir).verticalScroll(rememberScrollState()).padding(horizontal = 14.dp).padding(bottom = 24.dp)) {
        Etikett("Hver dag"); DagGraf(verdier, farger)
        Row(Modifier.padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            med.forEachIndexed { i, p ->
                val n = verdier[i].sum()
                Column(Modifier.weight(1f).clip(LiteBlad).background(hexFarge(p.farge)).padding(horizontal = 14.dp, vertical = 9.dp)) {
                    Text(p.navn, color = Color(0xFF3A1730), fontSize = 14.sp)
                    Text(if (med.size > 1 && sum > 0) "$n · ${Math.round(n * 100.0 / sum)} %" else "$n", color = Color(0xFF3A1730), fontSize = 20.sp, fontWeight = FontWeight.SemiBold)
                }
            }
        }
        Etikett("Samlet i måneden"); SamletGraf(verdier, farger, til)
        Text("$sum ${if (d.oppsett.innsatsPa) "hjerter" else "oppgaver"} i ${manedNavn(m).lowercase()}", Modifier.padding(top = 8.dp), color = k.blekk, fontSize = 16.sp, fontWeight = FontWeight.Medium)
    }
}
