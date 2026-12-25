@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import no.sparhell.felles.*
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.outlined.ChevronLeft
import androidx.compose.material.icons.outlined.ChevronRight
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.time.Duration
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

private val KortDato = DateTimeFormatter.ofPattern("EEEE d. MMMM yyyy", Norsk)
private val ListeDato = DateTimeFormatter.ofPattern("d. MMM", Norsk)

/** Hvilken del av Økter-fanen som er valgt. Ligger utenfor skjermen, så hun kommer tilbake til samme del etter å ha lagret. */
object OkterValg { val del = mutableIntStateOf(0) }

/**
 * Fanen «Økter» (Tor/Elisabeth 21.12.2026). To deler:
 * «Gjennomførte» – legge inn en økt i etterkant og endre/slette de som er logget,
 * «Bygg økt» – lage økter på forhånd, endre/slette dem og starte dem.
 */
@Composable
fun OkterFane() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    var del by OkterValg.del

    Box(Modifier.fillMaxSize()) {
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 96.dp)) {
            Topp("Økter", skjerm = "Økter")
            SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
                listOf("Gjennomførte", "Bygg økt").forEachIndexed { i, t ->
                    SegmentedButton(
                        selected = del == i, onClick = { del = i },
                        shape = SegmentedButtonDefaults.itemShape(i, 2),
                        colors = SegmentedButtonDefaults.colors(
                            activeContainerColor = p.aksent, activeContentColor = p.paAksent,
                            inactiveContainerColor = p.kort, inactiveContentColor = p.tekst,
                        ),
                    ) { Text(t) }
                }
            }
            Column(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                if (del == 0) {
                    val liste = d.ferdigeOkter.reversed()
                    if (liste.isEmpty()) Text(
                        "Her kan du legge inn økter du ikke fikk logget mens du trente, og rette de du har logget.",
                        style = MaterialTheme.typography.bodyLarge, color = p.dempet, modifier = Modifier.padding(vertical = 12.dp),
                    )
                    liste.forEach { k ->
                        Kort(Modifier.fillMaxWidth(), onClick = { nav.til(Side.Rediger(false, k.id)) }) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(k.visningsnavn, style = MaterialTheme.typography.titleMedium)
                                    Text(
                                        k.dato.format(ListeDato) + " · ${varighet(k)} · ${tonnTekst(totaltKg(listOf(k)))}",
                                        style = MaterialTheme.typography.labelMedium, color = p.dempet,
                                    )
                                }
                                IconButton(onClick = {
                                    Lager.settOktSlettet(ctx, k.id, true)
                                    Bobler.angre("Økta er slettet") { Lager.settOktSlettet(ctx, k.id, false) }
                                }) { Icon(Icons.Outlined.Delete, "Slett ${k.visningsnavn} ${k.dato.format(ListeDato)}", tint = p.dempet) }
                            }
                            Text(k.ovelser.joinToString(", ") { d.ovelse(it.ovelseId)?.navn ?: "Øvelse" }, style = MaterialTheme.typography.bodyMedium, color = p.dempet)
                        }
                    }
                } else {
                    val liste = d.synligeMaler
                    if (liste.isEmpty()) Text(
                        "Bygg en økt på forhånd når du skal gjøre noe spesielt. Den lagres her, og du kan starte den når du vil.",
                        style = MaterialTheme.typography.bodyLarge, color = p.dempet, modifier = Modifier.padding(vertical = 12.dp),
                    )
                    liste.forEach { m ->
                        Kort(Modifier.fillMaxWidth(), onClick = { nav.til(Side.Rediger(true, m.id)) }) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Column(Modifier.weight(1f)) {
                                    Text(m.navn, style = MaterialTheme.typography.titleMedium)
                                    Text("${m.ovelser.size} øvelser · ${m.ovelser.sumOf { it.sett.size }} sett", style = MaterialTheme.typography.labelMedium, color = p.dempet)
                                }
                                IconButton(onClick = {
                                    Lager.settMalSlettet(ctx, m.id, true)
                                    Bobler.angre("«${m.navn}» er slettet") { Lager.settMalSlettet(ctx, m.id, false) }
                                }) { Icon(Icons.Outlined.Delete, "Slett bygd økt ${m.navn}", tint = p.dempet) }
                                FilledTonalButton(
                                    onClick = {
                                        if (Lager.startMal(ctx, m) != null) nav.til(Side.AktivOkt)
                                        else Bobler.vis(Boble("Du har en økt som pågår", "Fullfør eller forkast den først."))
                                    },
                                    colors = ButtonDefaults.filledTonalButtonColors(containerColor = p.kort2, contentColor = p.tekst),
                                ) { Icon(Icons.Filled.PlayArrow, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text("Start") }
                            }
                            Text(m.ovelser.joinToString(", ") { d.ovelse(it.ovelseId)?.navn ?: "Øvelse" }, style = MaterialTheme.typography.bodyMedium, color = p.dempet)
                        }
                    }
                }
            }
        }
        LimeKnapp(
            if (del == 0) "Legg inn økt" else "Bygg ny økt",
            Modifier.align(Alignment.BottomCenter).padding(16.dp), ikon = Icons.Filled.Add,
        ) { nav.til(Side.Rediger(del == 1, null)) }
    }
}

/** Utkastet mens skjemaet er åpent. Lagres først når hun trykker Lagre. */
private data class Utkast(val navn: String, val dato: LocalDate, val minutter: Int, val ovelser: List<OktOvelse>)

/**
 * Autolagring av skjemaet (gk 21.12.2026): det hun har skrevet, lagres på telefonen mens hun skriver, og kommer tilbake
 * etter Tilbake, rotering eller appbytte. «Avbryt» kaster det (Tors regel: Avbryt betyr avbryt).
 */
private object Kladd {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("okt-kladd", Context.MODE_PRIVATE)
    fun nokkel(mal: Boolean, id: String?) = "${if (mal) "mal" else "okt"}-${id ?: "ny"}"
    fun les(ctx: Context, n: String): Utkast? = prefs(ctx).getString(n, null)?.let { t ->
        runCatching {
            val o = org.json.JSONObject(t)
            Utkast(o.optString("navn"), LocalDate.parse(o.getString("dato")), o.optInt("min"), Lager.ovelserFraJson(o.optJSONArray("ovelser")))
        }.getOrNull()?.takeUnless { it.navn.isBlank() && it.minutter == 0 && it.ovelser.isEmpty() } // tomme utkast fra 0.1.7
    }
    fun lagre(ctx: Context, n: String, u: Utkast) = prefs(ctx).edit().putString(n, org.json.JSONObject()
        .put("navn", u.navn).put("dato", u.dato.toString()).put("min", u.minutter).put("ovelser", Lager.ovelserJson(u.ovelser)).toString()).apply()
    fun kast(ctx: Context, n: String) = prefs(ctx).edit().remove(n).apply()
}

/**
 * Skjemaet for både «legg inn gjennomført økt» og «bygg økt» (samme side, aldri to utgaver).
 * [mal] = false: dato, varighet, øvelser med sett (kg × reps) – lagres som en vanlig ferdig økt.
 * [mal] = true: navn og øvelser med planlagte sett – lagres som en bygd økt som kan startes.
 */
@Composable
fun OktRedigerSkjerm(mal: Boolean, id: String?) {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    // Følger dataene: en ny øvelse hun lager herfra, fikk ellers verken navn, bilde eller riktig måling i skjemaet (22.12.2026).
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val gammelOkt = remember { if (!mal && id != null) d.okter.firstOrNull { it.id == id } else null }
    val gammelMal = remember { if (mal && id != null) d.maler.firstOrNull { it.id == id } else null }
    val kladdNokkel = Kladd.nokkel(mal, id)
    val start = remember {
            when {
                gammelOkt != null -> Utkast(
                    gammelOkt.navn, gammelOkt.dato,
                    runCatching { Duration.between(Instant.parse(gammelOkt.start), Instant.parse(gammelOkt.slutt!!)).toMinutes().toInt() }.getOrDefault(0),
                    gammelOkt.ovelser,
                )
                gammelMal != null -> Utkast(gammelMal.navn, LocalDate.now(), 0, gammelMal.ovelser)
                else -> Utkast("", LocalDate.now(), 0, emptyList())
            }
    }
    var u by remember { mutableStateOf(Kladd.les(ctx, kladdNokkel) ?: start) }
    // Bare det hun har endret, huskes: et urørt skjema tok ellers med seg gårsdagens dato til neste gang (22.12.2026).
    fun lagreKladd() = if (u == start) Kladd.kast(ctx, kladdNokkel) else Kladd.lagre(ctx, kladdNokkel, u)
    var forkastet by remember { mutableStateOf(false) }
    LaunchedEffect(u) { kotlinx.coroutines.delay(300); if (!forkastet) lagreKladd() }
    // Også det siste hun skrev rett før hun gikk tilbake eller roterte telefonen.
    DisposableEffect(Unit) { onDispose { if (!forkastet) lagreKladd() } }
    var velgOvelse by remember { mutableStateOf(false) }
    var velgDato by remember { mutableStateOf(false) }
    val idag = LocalDate.now()
    val tittel = when { mal && id == null -> "Bygg økt"; mal -> "Rediger bygd økt"; id == null -> "Legg inn økt"; else -> "Rediger økt" }

    fun endreSett(i: Int, j: Int, f: (Sett) -> Sett) {
        u = u.copy(ovelser = u.ovelser.mapIndexed { a, o -> if (a != i) o else o.copy(sett = o.sett.mapIndexed { b, s -> if (b == j) f(s) else s }) })
    }

    Box(Modifier.fillMaxSize().background(p.flate)) {
        Column(Modifier.fillMaxSize().statusBarsPadding().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp).padding(bottom = 110.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { lagreKladd(); nav.tilbake() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") }
                Text(tittel, style = MaterialTheme.typography.titleLarge, modifier = Modifier.weight(1f))
                TextButton(onClick = { forkastet = true; Kladd.kast(ctx, kladdNokkel); nav.tilbake() }) { Text("Avbryt", color = p.dempet) }
            }
            OutlinedTextField(
                u.navn, { u = u.copy(navn = it) }, label = { Text(if (mal) "Navn på økta" else "Navn på økta (valgfritt)") },
                singleLine = true, modifier = Modifier.fillMaxWidth().semantics { contentDescription = "Navn på økta" }, shape = androidx.compose.foundation.shape.RoundedCornerShape(14.dp),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
            if (!mal) {
                Kort(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        IconButton(onClick = { u = u.copy(dato = u.dato.minusDays(1)) }) { Icon(Icons.Outlined.ChevronLeft, "Dagen før") }
                        TextButton(onClick = { velgDato = true }, modifier = Modifier.weight(1f)) {
                            Text(u.dato.format(KortDato).replaceFirstChar { it.uppercase() }, color = p.tekst, style = MaterialTheme.typography.titleMedium)
                        }
                        IconButton(onClick = { if (u.dato < idag) u = u.copy(dato = u.dato.plusDays(1)) }, enabled = u.dato < idag) { Icon(Icons.Outlined.ChevronRight, "Dagen etter") }
                    }
                    Spacer(Modifier.height(6.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("Varighet (minutter)", Modifier.weight(1f), style = MaterialTheme.typography.bodyLarge)
                        TallFelt(
                            verdi = if (u.minutter == 0) "" else "${u.minutter}", hint = "0", desimal = false,
                            beskrivelse = "Varighet i minutter", modifier = Modifier.width(80.dp),
                        ) { t -> u = u.copy(minutter = t.toIntOrNull() ?: 0) }
                    }
                }
            }
            u.ovelser.forEachIndexed { i, oo ->
                val ov = d.ovelse(oo.ovelseId)
                val maal = ov?.maal ?: Maal.KG_REPS
                val navn = ov?.navn ?: "øvelsen"
                Kort(Modifier.fillMaxWidth()) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        if (ov != null) OvelseBilde(ov, Modifier.size(44.dp))
                        Spacer(Modifier.width(12.dp))
                        Text(navn, style = MaterialTheme.typography.titleMedium, color = p.aksent, modifier = Modifier.weight(1f))
                        IconButton(onClick = { u = u.copy(ovelser = u.ovelser.filterIndexed { a, _ -> a != i }) }) {
                            Icon(Icons.Outlined.Delete, "Ta $navn ut av økta", tint = p.dempet)
                        }
                    }
                    oo.sett.forEachIndexed { j, s ->
                        Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("${j + 1}", Modifier.width(28.dp), style = MaterialTheme.typography.titleMedium)
                            Spacer(Modifier.weight(1f))
                            if (maal == Maal.KG_REPS) TallFelt(
                                verdi = if (s.kg == 0.0) "" else kgTekst(s.kg), hint = "kg", desimal = true,
                                beskrivelse = "kg, $navn, sett ${j + 1}", modifier = Modifier.width(80.dp),
                            ) { t -> endreSett(i, j) { it.copy(kg = t.replace(',', '.').toDoubleOrNull() ?: 0.0) } }
                            TallFelt(
                                verdi = if (maal == Maal.TID) (if (s.sek == 0) "" else "${s.sek}") else (if (s.reps == 0) "" else "${s.reps}"),
                                hint = if (maal == Maal.TID) "sek" else "reps", desimal = false,
                                beskrivelse = "${if (maal == Maal.TID) "sekunder" else "reps"}, $navn, sett ${j + 1}", modifier = Modifier.width(80.dp),
                            ) { t -> endreSett(i, j) { if (maal == Maal.TID) it.copy(sek = t.toIntOrNull() ?: 0) else it.copy(reps = t.toIntOrNull() ?: 0) } }
                            IconButton(onClick = {
                                u = u.copy(ovelser = u.ovelser.mapIndexed { a, o -> if (a != i) o else o.copy(sett = o.sett.filterIndexed { b, _ -> b != j }) })
                            }) { Icon(Icons.Outlined.Close, "Fjern sett ${j + 1} i $navn", tint = p.dempet) }
                        }
                    }
                    TextButton(
                        onClick = {
                            u = u.copy(ovelser = u.ovelser.mapIndexed { a, o -> if (a != i) o else o.copy(sett = o.sett + (o.sett.lastOrNull()?.copy(ferdig = false) ?: Sett())) })
                        },
                        modifier = Modifier.fillMaxWidth(),
                        colors = ButtonDefaults.textButtonColors(containerColor = p.kort2, contentColor = p.tekst),
                        shape = androidx.compose.foundation.shape.RoundedCornerShape(12.dp),
                    ) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(4.dp)); Text("Sett") }
                }
            }
            OutlinedButton(
                onClick = { velgOvelse = true }, shape = androidx.compose.foundation.shape.RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth().height(52.dp),
                colors = ButtonDefaults.outlinedButtonColors(contentColor = p.aksent),
            ) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(6.dp)); Text("Øvelse") }
        }
        LimeKnapp("Lagre", Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(16.dp), ikon = Icons.Filled.Check) {
            val ryddet = u.ovelser.mapNotNull { o ->
                val maal = d.ovelse(o.ovelseId)?.maal ?: Maal.KG_REPS
                val sett = if (mal) o.sett.map { it.copy(ferdig = false) }
                else o.sett.filter { if (maal == Maal.TID) it.sek > 0 else it.reps > 0 }.map { it.copy(ferdig = true) }
                if (sett.isEmpty()) null else o.copy(sett = sett)
            }
            if (ryddet.isEmpty()) {
                Bobler.vis(Boble("Legg til minst én øvelse med sett", if (mal) null else "Skriv inn reps (eller sekunder) i settene."))
                return@LimeKnapp
            }
            if (mal) {
                Lager.lagreMal(ctx, Mal(gammelMal?.id ?: java.util.UUID.randomUUID().toString(), u.navn.trim().ifBlank { "Bygd økt" }, ryddet))
                Bobler.vis(Boble("Økta er lagret", "Du finner den under Bygg økt."))
            } else {
                val start = if (gammelOkt != null && gammelOkt.dato == u.dato) Instant.parse(gammelOkt.start)
                else u.dato.atTime(if (u.dato == idag) LocalTime.now().withNano(0) else LocalTime.NOON).atZone(ZoneId.systemDefault()).toInstant()
                val slutt = start.plus(Duration.ofMinutes(u.minutter.toLong()))
                Lager.lagreGjennomfort(ctx, Okt(gammelOkt?.id ?: java.util.UUID.randomUUID().toString(), start.toString(), slutt.toString(), ryddet, false, u.navn.trim()))
                Bobler.vis(Boble("Økta er lagret", "${ryddet.sumOf { it.sett.size }} sett · ${tonnTekst(totaltKg(listOf(Okt(ovelser = ryddet))))}"))
            }
            forkastet = true; Kladd.kast(ctx, kladdNokkel)
            nav.tilbake()
        }
    }
    if (velgOvelse) VelgOvelseArk(Lager.last(ctx), onVelg = { oid -> velgOvelse = false; u = u.copy(ovelser = u.ovelser + OktOvelse(oid, listOf(Sett()))) }, onLukk = { velgOvelse = false })
    if (velgDato) {
        val state = rememberDatePickerState(
            initialSelectedDateMillis = u.dato.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) = Instant.ofEpochMilli(utcTimeMillis).atZone(ZoneOffset.UTC).toLocalDate() <= idag
            },
        )
        DatePickerDialog(
            onDismissRequest = { velgDato = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { u = u.copy(dato = Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }
                    velgDato = false
                }) { Text("Velg dato") }
            },
            dismissButton = { TextButton(onClick = { velgDato = false }) { Text("Avbryt") } },
        ) { DatePicker(state) }
    }
}
