package no.sparhell.e1

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.itemsIndexed
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.FormatListBulleted
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.outlined.AddCircleOutline
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.TaskAlt
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.launch
import java.time.LocalDate

/** Dra ned for å hente det den andre har gjort. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DraForAaHente(modifier: Modifier = Modifier, innhold: @Composable BoxScope.() -> Unit) {
    val ctx = LocalContext.current.applicationContext; val scope = rememberCoroutineScope()
    var henter by remember { mutableStateOf(false) }
    PullToRefreshBox(henter, { scope.launch { henter = true; try { Lager.hent(ctx) } finally { henter = false } } }, modifier, content = innhold)
}

@Composable
fun HjemSkjerm(d: Data, idag: LocalDate, hentet: Boolean, onRom: (String) -> Unit, onNyttRom: () -> Unit, onGjort: () -> Unit, onAGjore: () -> Unit, onInnstillinger: () -> Unit, onPerson: () -> Unit) {
    val k = LocalDrakt.current
    Column(Modifier.fillMaxSize().background(k.papir)) {
        Topp("Gjøry", k.papir, k.blekk, d, "Hjemme", null, onPerson)
        DraForAaHente(Modifier.weight(1f)) {
            LazyVerticalGrid(GridCells.Fixed(2), Modifier.fillMaxSize(), contentPadding = PaddingValues(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (d.aktiveRom.isEmpty()) item(span = { GridItemSpan(2) }) {
                    Text(if (!hentet) "Henter rommene" else if (d.megSelv == null) "Får ikke hentet rommene. Dra ned for å prøve igjen." else "Ingen rom ennå. Lag det første under.", Modifier.padding(24.dp), color = k.dus, fontSize = 17.sp, textAlign = TextAlign.Center)
                }
                itemsIndexed(d.aktiveRom, key = { _, r -> r.id }) { i, r ->
                    val bor = d.iRom(r.id).count { d.status(it, idag).bor }
                    Column(Modifier.fillMaxWidth().height(148.dp).clip(Blad).background(romFarge(i)).clickable(role = Role.Button) { onRom(r.id) }.padding(start = 12.dp, end = 12.dp, top = 9.dp, bottom = 9.dp)) {
                        Row(Modifier.fillMaxWidth()) {
                            Text(r.navn, Modifier.weight(1f), color = Color.White, fontSize = 18.sp, lineHeight = 21.sp, fontWeight = FontWeight.SemiBold)
                            if (bor > 0) Text("$bor", Modifier.padding(start = 6.dp, end = 8.dp).background(Color(0xFFFFF6F0), Lapp).padding(horizontal = 8.dp, vertical = 1.dp).semantics { contentDescription = "$bor bør gjøres" },
                                color = Color(0xFF4B1D3A), fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
                        }
                        RomTegning(r.type, bor, Modifier.fillMaxWidth().weight(1f).padding(top = 4.dp))
                    }
                }
                if (hentet && d.megSelv != null) item(span = { GridItemSpan(2) }) {
                    TextButton(onClick = onNyttRom) { Icon(Icons.Filled.Add, null, tint = k.plomme); Text(" Nytt rom", color = k.plomme, fontSize = 16.sp) }
                }
            }
        }
        Row(Modifier.fillMaxWidth().background(Color(0xFF3A1F4D)).navigationBarsPadding().padding(vertical = 5.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
            BunnKnapp(Icons.Outlined.TaskAlt, "Gjort", onGjort); BunnKnapp(Icons.AutoMirrored.Outlined.FormatListBulleted, "Å gjøre", onAGjore); BunnKnapp(Icons.Outlined.Settings, "Innstillinger", onInnstillinger)
        }
    }
}

@Composable
private fun BunnKnapp(ikon: androidx.compose.ui.graphics.vector.ImageVector, tekst: String, onKlikk: () -> Unit) =
    Column(Modifier.clip(LiteBlad).clickable(role = Role.Button, onClick = onKlikk).widthIn(min = 92.dp).padding(horizontal = 10.dp, vertical = 5.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Icon(ikon, null, Modifier.size(28.dp), tint = Color(0xFFF7DDEA)); Text(tekst, color = Color(0xFFF7DDEA), fontSize = 12.sp)
    }

/** Mest trengende først. Det som gjøres når som helst, ligger øverst; pause og sesong nederst. */
fun sortert(d: Data, l: List<Oppgave>, idag: LocalDate): List<Pair<Oppgave, Status>> = l.map { it to d.status(it, idag) }.sortedWith(compareBy(
    { when (it.second.tilstand) { Tilstand.NAR_SOM_HELST -> 0; Tilstand.PAUSE, Tilstand.UTENFOR_SESONG -> 2; else -> 1 } }, { -it.second.ruter }, { it.second.dagerIgjen }, { it.first.navn.lowercase() }))

fun gjortIDag(d: Data, idag: LocalDate, med: (Gjort) -> Boolean): Int = d.historikk.filter { it.tid.dato() == idag && med(it) }.sumOf { d.vekt(it.innsats) }

@Composable
fun RomSkjerm(d: Data, r: Rom, nr: Int, idag: LocalDate, onTilbake: () -> Unit, onOppgave: (String) -> Unit, onEndre: () -> Unit, onNy: (String) -> Unit, onPerson: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val farge = romFarge(nr); val rader = remember(d, r.id, idag) { sortert(d, d.iRom(r.id), idag) }
    var apen by rememberSaveable { mutableStateOf(false) }
    val rull = androidx.compose.foundation.lazy.rememberLazyListState()
    val ider = rader.map { it.first.id }.toSet()
    Column(Modifier.fillMaxSize().background(farge)) {
        Topp(r.navn, farge, Color.White, d, "Rom", onTilbake, onPerson) {
            IkonKnapp(Icons.Outlined.Edit, "Endre rommet", Color.White, onEndre)
            IkonKnapp(Icons.Filled.Add, "Ny oppgave", Color.White) { onNy(Handling.nyOppgave(ctx, r.id)) }
        }
        DraForAaHente(Modifier.weight(1f)) {
            LazyColumn(Modifier.fillMaxSize(), rull) {
                if (rader.isEmpty()) item { Text("Ingen oppgaver her ennå. Trykk på pluss øverst for å lage en.", Modifier.padding(24.dp), color = Color.White, fontSize = 17.sp) }
                items(rader, key = { it.first.id }) { (o, s) -> OppgaveRad(d, o, s, null, { onOppgave(o.id) }) { rull.requestScrollToItem(rull.firstVisibleItemIndex, rull.firstVisibleItemScrollOffset); Handling.gjort(ctx, o.id) } }
            }
        }
        if (apen) RomTegning(r.type, rader.count { it.second.bor }, Modifier.fillMaxWidth().background(mork(farge, 0.92f)).height(190.dp).padding(14.dp))
        Sum(d, gjortIDag(d, idag) { it.oppgaveId in ider }, rader.filter { it.second.bor }.sumOf { d.vekt(it.first.innsats) }, mork(farge)) {
            IkonKnapp(if (apen) Icons.Outlined.KeyboardArrowDown else Icons.Outlined.KeyboardArrowUp, if (apen) "Skjul tegningen" else "Vis tegningen", Color.White) { apen = !apen }
        }
    }
}

/** En rad: trykk på navnet åpner oppgaven, trykk på måleren til høyre krysser den av. */
@Composable
fun OppgaveRad(d: Data, o: Oppgave, s: Status, rom: String?, onApne: () -> Unit, onGjort: () -> Unit) {
    Column(Modifier.padding(horizontal = 14.dp)) {
        Row(Modifier.fillMaxWidth().heightIn(min = 70.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f).clickable(onClickLabel = "Åpne", onClick = onApne).padding(vertical = 9.dp)) {
                Text(o.navn, color = Color.White, fontSize = 19.sp, lineHeight = 23.sp)
                Row(Modifier.padding(top = 3.dp), verticalAlignment = Alignment.CenterVertically) {
                    if (d.oppsett.innsatsPa && o.innsats > 0) Hjerter(o.innsats, Color.White, Modifier.padding(end = 8.dp))
                    Text(listOfNotNull(rom, hvemTekst(d, o)).joinToString(" · "), color = Color.White, fontSize = 13.sp, lineHeight = 16.sp)
                }
            }
            Column(Modifier.width(126.dp).clip(Lapp).clickable(onClickLabel = "Gjort", role = Role.Button, onClick = onGjort).semantics { contentDescription = "Gjort: ${o.navn}" }.padding(vertical = 9.dp, horizontal = 4.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                if (s.tilstand == Tilstand.NAR_SOM_HELST) Icon(Icons.Outlined.AddCircleOutline, null, Modifier.size(30.dp), tint = Color.White) else Maler(s, Modifier.fillMaxWidth())
                Text(statusTekst(s), Modifier.padding(top = 2.dp), color = Color.White, fontSize = 13.sp)
            }
        }
        HorizontalDivider(color = Color.White.copy(alpha = 0.4f))
    }
}

@Composable
fun EndreRomSkjerm(d: Data, r: Rom, onTilbake: () -> Unit, onBorte: () -> Unit) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val naa by rememberUpdatedState(r)
    Column(Modifier.fillMaxSize().background(k.papir)) {
        Topp("Endre rommet", k.papir, k.blekk, d, "Endre rom", onTilbake, null)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 90.dp)) {
            item { Etikett("Navn"); AutoFelt("rom-${r.id}", r.navn, "Navnet på rommet", maks = 60) { t -> Handling.endreRom(ctx, r.id) { it.copy(navn = t) } } }
            item {
                Etikett("Tegning")
                Rekke { RomTyper.forEach { (id, t) -> Valgknapp(t.first, r.type == id) { Handling.endreRom(ctx, r.id) { it.copy(type = id) } } } }
                RomTegning(r.type, 0, Modifier.fillMaxWidth().padding(vertical = 18.dp).height(130.dp), k.plomme)
            }
            item {
                Etikett("Plass på forsiden")
                Rekke {
                    val l = d.aktiveRom; val i = l.indexOfFirst { it.id == r.id }
                    fun flytt(til: Int) { l.toMutableList().apply { add(til, removeAt(i)) }.forEachIndexed { n, x -> if (x.rekkefolge != n) Lager.lagre(ctx, x.copy(rekkefolge = n)) } }
                    if (i > 0) Valgknapp("Flytt fram", false) { flytt(i - 1) }
                    if (i in 0 until l.size - 1) Valgknapp("Flytt bak", false) { flytt(i + 1) }
                }
            }
            item { Etikett("Bruker dere ikke rommet?"); Valgknapp("Arkiver rommet", false) { Handling.arkiverRom(ctx, naa, true); onBorte() } }
        }
    }
}
