package no.sparhell.e1

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.HvaErNyttArk
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import java.time.LocalDate

@Composable
private fun Side(tittel: String, d: Data, onTilbake: () -> Unit, innhold: @Composable ColumnScope.() -> Unit) {
    val k = LocalDrakt.current
    Column(Modifier.fillMaxSize().background(k.papir)) {
        Topp(tittel, k.papir, k.blekk, d, tittel, onTilbake, null)
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).navigationBarsPadding().padding(bottom = 80.dp), content = innhold)
    }
}

@Composable
private fun Linje(tekst: String, verdi: String = "", onKlikk: (() -> Unit)?) {
    val k = LocalDrakt.current
    Column(if (onKlikk != null) Modifier.clickable(role = Role.Button, onClick = onKlikk) else Modifier) {
        Row(Modifier.fillMaxWidth().heightIn(min = 54.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(tekst, Modifier.weight(1f), color = k.blekk, fontSize = 18.sp); Text(verdi, color = k.dus, fontSize = 15.sp)
        }
        HorizontalDivider(color = k.linje)
    }
}

@Composable
fun InnstillingerSkjerm(d: Data, onTilbake: () -> Unit, apne: (String) -> Unit) = Side("Innstillinger", d, onTilbake) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val okt by Konto.innlogget.collectAsStateWithLifecycle(); val mork by Valg.mork.collectAsStateWithLifecycle(); val kl by Valg.varselKl.collectAsStateWithLifecycle()
    var nytt by remember { mutableStateOf(false) }
    val tillat = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ja -> if (!ja) { Valg.settVarsel(ctx, null); no.sparhell.felles.visAngre("Telefonen tillater ikke varsler fra Gjøry", null) } }
    fun varsel(t: Int?) { Valg.settVarsel(ctx, t); if (t != null && Build.VERSION.SDK_INT >= 33) tillat.launch(Manifest.permission.POST_NOTIFICATIONS) }
    Etikett("Oss to"); Linje("Personer", d.personer.joinToString(" og ") { it.navn }) { apne("p") }
    Etikett("Tema"); Rekke { Valgknapp("Dag", !mork) { Valg.settMork(ctx, false) }; Valgknapp("Natt", mork) { Valg.settMork(ctx, true) } }
    Etikett("Hvor nøye"); Rekke { listOf("rolig" to "Rolig", "vanlig" to "Vanlig", "grundig" to "Grundig").forEach { (id, t) -> Valgknapp(t, d.oppsett.noyaktighet == id) { Lager.lagre(ctx, d.oppsett.copy(noyaktighet = id)) } } }
    Text(when (d.oppsett.noyaktighet) { "rolig" -> "Alt kommer en fjerdedel sjeldnere enn dere har satt."; "grundig" -> "Alt kommer en femtedel oftere enn dere har satt."; else -> "Intervallene er slik dere har satt dem." }, Modifier.padding(top = 7.dp), color = k.dus, fontSize = 14.sp)
    Etikett("Innsats"); Rekke { Valgknapp("Vis hjerter", d.oppsett.innsatsPa) { Lager.lagre(ctx, d.oppsett.copy(innsatsPa = true)) }; Valgknapp("Tell bare oppgaver", !d.oppsett.innsatsPa) { Lager.lagre(ctx, d.oppsett.copy(innsatsPa = false)) } }
    Etikett("Daglig påminnelse på denne telefonen"); Rekke { Valgknapp("Av", kl == null) { varsel(null) }; listOf(8, 12, 16, 18, 20).forEach { t -> Valgknapp("Kl. $t", kl == t) { varsel(t) } } }
    Etikett("Widget"); Rekke { Valgknapp("Legg på hjemskjermen", false) { Widget.beOm(ctx) } }
    Etikett("Oppgaver")
    Linje("Rediger alle", "${d.aktive.size}") { apne("re") }
    Linje("Arkiv", "${d.oppgaver.count { it.arkivert } + d.rom.count { it.arkivert }}") { apne("ar") }
    Linje("Ferie", d.oppsett.ferieFra?.let { "${kort(it)} til ${d.oppsett.ferieTil?.let(::kort) ?: ""}" } ?: "Av") { apne("f") }
    Etikett("Appen"); Linje("Hva er nytt", "Versjon ${Oppdatering.versjon(ctx)}") { nytt = true }
    Linje("Logget inn", okt?.epost ?: "", null)
    val loggUt = no.sparhell.felles.rememberLoggUt()
    TextButton(onClick = loggUt) { Text("Logg ut", color = k.plomme, fontSize = 16.sp) }
    if (nytt) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { nytt = false }
}

private fun kort(x: LocalDate) = "${x.dayOfMonth}.${x.monthValue}."
private val farger = listOf("#F0B99F", "#C5B2EE", "#E7A3BD", "#A9CBB0", "#F4DE9C", "#A8BDE6", "#D9C7B8", "#E8B7E0")

@Composable
fun PersonSkjerm(d: Data, onTilbake: () -> Unit) = Side("Personer", d, onTilbake) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val p = d.person(Valg.hvem(d)) ?: return@Side
    val naa by rememberUpdatedState(p)
    Etikett("Bruker appen nå"); Rekke { d.personer.forEach { x -> Valgknapp(x.navn, x.id == p.id) { Valg.settPerson(ctx, x.id) } } }
    Text("Det som krysses av, føres på ${p.navn}.", Modifier.padding(top = 7.dp), color = k.dus, fontSize = 14.sp)
    Box(Modifier.padding(top = 22.dp).size(96.dp).clip(Blad).background(hexFarge(p.farge)), contentAlignment = Alignment.Center) { Figur(p.figur, Color(0xFF3A1730), 58.dp) }
    Etikett("Navn"); AutoFelt("person-${p.id}", p.navn, "Navn", maks = 40) { Lager.lagre(ctx, naa.copy(navn = it)) }
    Etikett("Figur")
    Rekke { Figurer.forEach { (id, f) -> Box(Modifier.size(54.dp).clip(LiteBlad).background(k.kort).border(2.dp, if (id == p.figur) k.plomme else Color.Transparent, LiteBlad).clickable(role = Role.Button) { Lager.lagre(ctx, naa.copy(figur = id)) }, contentAlignment = Alignment.Center) { Figur(id, k.plomme, 32.dp, f.first) } } }
    Etikett("Farge")
    Rekke { farger.forEachIndexed { i, f -> Box(Modifier.size(48.dp).clip(LiteBlad).background(hexFarge(f)).border(3.dp, if (f.equals(p.farge, true)) k.plomme else Color.Transparent, LiteBlad).semantics { contentDescription = "Farge ${i + 1}" }.clickable(role = Role.Button) { Lager.lagre(ctx, naa.copy(farge = f)) }) } }
}

@Composable
fun RedigerAlleSkjerm(d: Data, onTilbake: () -> Unit, onOppgave: (String) -> Unit) {
    val k = LocalDrakt.current
    Column(Modifier.fillMaxSize().background(k.papir)) {
        Topp("Rediger alle", k.papir, k.blekk, d, "Rediger alle", onTilbake, null)
        LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(start = 16.dp, end = 16.dp, bottom = 80.dp)) {
            d.aktiveRom.forEach { r ->
                item(key = r.id) { Text(r.navn, Modifier.padding(top = 20.dp, bottom = 4.dp), color = k.rose, fontSize = 19.sp, fontWeight = FontWeight.SemiBold) }
                items(d.iRom(r.id).sortedBy { it.navn.lowercase() }, key = { it.id }) { o -> Linje(o.navn, if (o.type == FAST) hverTekst(o) else "Når som helst") { onOppgave(o.id) } }
            }
        }
    }
}

@Composable
fun ArkivSkjerm(d: Data, onTilbake: () -> Unit) = Side("Arkiv", d, onTilbake) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current
    val rom = d.rom.filter { it.arkivert }; val l = d.oppgaver.filter { it.arkivert }
    if (rom.isEmpty() && l.isEmpty()) Text("Arkivet er tomt. Oppgaver og rom dere arkiverer, kan hentes tilbake herfra.", Modifier.padding(top = 20.dp), color = k.dus, fontSize = 16.sp)
    if (rom.isNotEmpty()) { Etikett("Rom"); rom.forEach { r -> Linje(r.navn, "Hent tilbake") { Handling.arkiverRom(ctx, r, false) } } }
    if (l.isNotEmpty()) { Etikett("Oppgaver"); l.forEach { o -> Linje("${o.navn}, ${d.romFor(o)?.navn ?: "uten rom"}", "Hent tilbake") { Handling.arkiver(ctx, o.id, false) } } }
}

/** Feriedagene som har vært, huskes når ferien tas bort eller byttes, så ikke alt forfaller på én gang. */
fun avsluttet(o: Oppsett, idag: LocalDate): Oppsett {
    val fra = o.ferieFra; val til = o.ferieTil
    val brukt = if (fra != null && til != null && fra < idag) listOf(Ferie(fra, minOf(til, idag.minusDays(1)))) else emptyList()
    return o.copy(ferieFra = null, ferieTil = null, ferier = (o.ferier + brukt).distinct().takeLast(12))
}

@Composable
fun FerieSkjerm(d: Data, onTilbake: () -> Unit) = Side("Ferie", d, onTilbake) {
    val ctx = LocalContext.current.applicationContext; val k = LocalDrakt.current; val idag = Klokke.idag(); val o = d.oppsett
    var velger by rememberSaveable { mutableIntStateOf(0) }
    Text("I ferien hviler alle fristene. Dagene legges til etterpå, så dere ikke kommer hjem til en haug.", Modifier.padding(top = 10.dp), color = k.blekk, fontSize = 16.sp)
    Spacer(Modifier.height(10.dp))
    Linje("Første dag", o.ferieFra?.let { dagTekst(it) } ?: "Velg") { velger = 1 }
    if (o.ferieFra != null) { Linje("Siste dag", o.ferieTil?.let { dagTekst(it) } ?: "Velg") { velger = 2 }; Spacer(Modifier.height(12.dp)); Valgknapp("Ta bort ferien", false) { Lager.lagre(ctx, avsluttet(o, idag)) } }
    if (velger != 0) DagVelger((if (velger == 1) o.ferieFra else o.ferieTil) ?: idag, false, if (velger == 1) "Lagre første dag" else "Lagre siste dag", { velger = 0 }) { dag ->
        Lager.lagre(ctx, if (velger == 1) (if (o.ferieTil != null && o.ferieTil < idag) avsluttet(o, idag) else o).let { x -> x.copy(ferieFra = dag, ferieTil = maxOf(x.ferieTil ?: dag.plusDays(6), dag)) } else o.copy(ferieFra = minOf(o.ferieFra ?: dag, dag), ferieTil = dag)); velger = 0
    }
}
