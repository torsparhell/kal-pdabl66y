@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import no.sparhell.felles.*
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.MilitaryTech
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material.icons.outlined.Pets
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import java.time.Duration
import java.time.Instant
import java.time.format.DateTimeFormatter

private val DatoFormat = DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)

/** Hviletimeren: tidspunktet (millisekunder) hvilen er ferdig. Null = ingen hvile. */
object Hvile {
    val slutt = MutableStateFlow<Long?>(null)
    fun start(sek: Int) { slutt.value = if (sek > 0) System.currentTimeMillis() + sek * 1000L else null }
}

fun varighet(okt: Okt): String {
    val fra = runCatching { Instant.parse(okt.start) }.getOrNull() ?: return ""
    val til = okt.slutt?.let { runCatching { Instant.parse(it) }.getOrNull() } ?: Instant.now()
    val min = Duration.between(fra, til).toMinutes()
    return if (min >= 60) "${min / 60} t ${min % 60} min" else "$min min"
}

fun sekTekst(sek: Int): String = "${sek / 60}:${(sek % 60).toString().padStart(2, '0')}"

/** Økta som pågår: topp med lukk-pil, navn og Ferdig; Tid/Volum/Sett; øvelseskortene; hviletimeren som pille nederst. */
@Composable
fun AktivOktSkjerm() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val okt = d.aktivOkt ?: run { LaunchedEffect(Unit) { nav.hjem() }; return }
    var velgOvelse by remember { mutableStateOf(false) }
    var tid by remember { mutableStateOf(varighet(okt)) }
    LaunchedEffect(okt.id) { while (true) { tid = varighet(okt); delay(30_000) } }
    val ferdigeSett = okt.ovelser.sumOf { o -> o.sett.count { it.ferdig } }

    Box(Modifier.fillMaxSize().background(p.flate)) {
        LazyColumn(
            Modifier.fillMaxSize().statusBarsPadding().imePadding(),
            contentPadding = PaddingValues(start = 12.dp, end = 12.dp, bottom = 120.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            item {
                Row(Modifier.fillMaxWidth().padding(top = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { nav.tilbake() }) { Icon(Icons.Filled.KeyboardArrowDown, "Lukk økta (den fortsetter)") }
                    OktNavn(okt, Modifier.weight(1f))
                    var meny by remember { mutableStateOf(false) }
                    Box {
                        IconButton(onClick = { meny = true }) { Icon(Icons.Outlined.MoreVert, "Flere valg") }
                        DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
                            DropdownMenuItem(
                                text = { Text("Forkast økta") }, leadingIcon = { Icon(Icons.Outlined.Delete, null) },
                                onClick = {
                                    meny = false
                                    Lager.settOktSlettet(ctx, okt.id, true); Hvile.slutt.value = null; nav.hjem()
                                    Bobler.angre("Økta er forkastet") { Lager.settOktSlettet(ctx, okt.id, false) }
                                },
                            )
                        }
                    }
                    Button(
                        onClick = { nav.til(Side.OktFerdig) }, shape = RoundedCornerShape(14.dp),
                        colors = ButtonDefaults.buttonColors(containerColor = p.aksent, contentColor = p.paAksent),
                    ) { Text("Ferdig") }
                }
            }
            item {
                Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp)) {
                    Tall("Tid", tid, Modifier.weight(1f))
                    Tall("Volum", tonnTekst(totaltKg(listOf(okt))), Modifier.weight(1f))
                    Tall("Sett", "$ferdigeSett", Modifier.weight(1f))
                }
            }
            items(okt.ovelser.indices.toList(), key = { "${okt.id}-$it-${okt.ovelser[it].ovelseId}" }) { i -> OvelseIOkt(okt, i, d) }
            item {
                OutlinedButton(
                    onClick = { velgOvelse = true }, shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth().height(52.dp),
                    colors = ButtonDefaults.outlinedButtonColors(contentColor = p.aksent),
                ) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(6.dp)); Text("Øvelse") }
            }
        }
        HvilePille(d.innst.hviletid, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(16.dp))
    }
    if (velgOvelse) VelgOvelseArk(d, onVelg = { id -> velgOvelse = false; Lager.leggTilOvelse(ctx, okt.id, id) }, onLukk = { velgOvelse = false })
}

/** Navnet på økta – trykk og skriv for å endre (lagres med en gang). */
@Composable
private fun OktNavn(okt: Okt, modifier: Modifier) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    var tekst by remember(okt.id) { mutableStateOf(okt.navn) }
    Box(modifier.padding(horizontal = 4.dp)) {
        if (tekst.isEmpty()) Text(okt.visningsnavn, style = MaterialTheme.typography.titleLarge, color = p.tekst)
        BasicTextField(
            value = tekst, onValueChange = { ny -> tekst = ny; Lager.endreOkt(ctx, okt.id) { k -> k.copy(navn = ny.trim()) } },
            singleLine = true, textStyle = MaterialTheme.typography.titleLarge.copy(color = p.tekst),
            cursorBrush = SolidColor(p.aksent),
            keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            modifier = Modifier.fillMaxWidth().semantics { contentDescription = "Navn på økta" },
        )
    }
}

/** Hviletimeren som pille nederst, med −15 og +15. Uten hvile: trykk for å starte en. */
@Composable
fun HvilePille(standard: Int, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    val slutt by Hvile.slutt.collectAsStateWithLifecycle()
    var naa by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(slutt) { while (slutt != null) { naa = System.currentTimeMillis(); delay(500) } }
    val s = slutt
    val igjen = if (s == null) 0 else ((s - naa) / 1000).toInt()
    // Når hvilen er over: vibrasjon (VIBRATE står i manifestet), ikke bare teksten (gk 21.12.2026).
    val ctxV = androidx.compose.ui.platform.LocalContext.current.applicationContext
    val ferdig = s != null && igjen <= 0
    // Bare når den nettopp ble ferdig – ikke hver gang hun åpner økta igjen etterpå (22.12.2026).
    LaunchedEffect(ferdig) { if (ferdig && System.currentTimeMillis() - (s ?: 0L) < 3_000) vibrer(ctxV) }
    Surface(shape = RoundedCornerShape(28.dp), color = p.kort2, contentColor = p.tekst, shadowElevation = 6.dp, modifier = modifier) {
        Row(Modifier.padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            if (s == null) {
                TextButton(onClick = { Hvile.start(standard) }) {
                    Icon(Icons.Outlined.Timer, null, tint = p.aksent); Spacer(Modifier.width(8.dp)); Text("Hvile ${sekTekst(standard)}", color = p.tekst)
                }
            } else {
                TextButton(onClick = { Hvile.slutt.value = (s - 15_000).coerceAtLeast(naa) }) { Text("−15", color = p.dempet) }
                Icon(Icons.Outlined.Timer, null, tint = p.aksent)
                Text(
                    if (igjen > 0) "Hvile ${sekTekst(igjen)}" else "Hvilen er ferdig", style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(horizontal = 8.dp).clickable { Hvile.slutt.value = null },
                )
                TextButton(onClick = { Hvile.slutt.value = s.coerceAtLeast(naa) + 15_000 }) { Text("+15", color = p.dempet) }
            }
        }
    }
}

/** Én øvelse i økta: illustrasjon i liten rute, navn, og settene (# / Forrige / kg / reps / hake). Hakede rader blir grønne. */
@Composable
fun OvelseIOkt(okt: Okt, indeks: Int, d: Data) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val oo = okt.ovelser[indeks]
    val ovelse = d.ovelse(oo.ovelseId)
    val forrige = remember(oo.ovelseId, d.ferdigeOkter.size) { sisteSett(d, oo.ovelseId, okt.id) }
    val maal = ovelse?.maal ?: Maal.KG_REPS

    fun endreSett(j: Int, f: (Sett) -> Sett) = Lager.endreOkt(ctx, okt.id) { k ->
        k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks) o else o.copy(sett = o.sett.mapIndexed { jj, s -> if (jj == j) f(s) else s }) })
    }

    Kort(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (ovelse != null) OvelseBilde(ovelse, Modifier.size(44.dp))
            Spacer(Modifier.width(12.dp))
            Text(ovelse?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium, color = p.aksent, modifier = Modifier.weight(1f))
            IconButton(onClick = {
                // Angre legger bare denne tilbake: sett hun hakte av imens, skal ikke forsvinne (22.12.2026).
                Lager.endreOkt(ctx, okt.id) { k -> k.copy(ovelser = k.ovelser.filterIndexed { i, _ -> i != indeks }) }
                Bobler.angre("${ovelse?.navn ?: "Øvelsen"} er tatt ut av økta") {
                    Lager.endreOkt(ctx, okt.id) { k -> k.copy(ovelser = k.ovelser.toMutableList().apply { add(indeks.coerceAtMost(size), oo) }) }
                }
            }) { Icon(Icons.Outlined.Delete, "Ta ${ovelse?.navn ?: "øvelsen"} ut av økta", tint = p.dempet) }
        }
        Spacer(Modifier.height(8.dp))
        Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Etikett("#", Modifier.width(28.dp))
            Etikett("Forrige", Modifier.weight(1f))
            if (maal == Maal.KG_REPS) Etikett("kg", Modifier.width(70.dp), TextAlign.Center)
            Etikett(if (maal == Maal.TID) "sek" else "reps", Modifier.width(62.dp), TextAlign.Center)
            Spacer(Modifier.width(48.dp))
        }
        oo.sett.forEachIndexed { j, s ->
            val f = forrige.getOrNull(j)
            val rekord = maal == Maal.KG_REPS && erRekordsett(d, okt, oo.ovelseId, s)
            Row(
                Modifier.fillMaxWidth().padding(vertical = 2.dp).clip(RoundedCornerShape(12.dp))
                    .background(if (s.ferdig) p.ferdigRad else p.kort).padding(horizontal = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.width(28.dp)) {
                    if (rekord) Icon(Icons.Outlined.EmojiEvents, "Rekordsett", tint = p.aksent, modifier = Modifier.size(20.dp))
                    else Text("${j + 1}", style = MaterialTheme.typography.titleMedium)
                }
                Text(
                    when {
                        f == null -> "–"
                        maal == Maal.KG_REPS -> "${kgTekst(f.kg)} × ${f.reps}"
                        maal == Maal.TID -> sekTekst(f.sek)
                        else -> "${f.reps}"
                    },
                    Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium, color = p.dempet,
                )
                if (maal == Maal.KG_REPS) TallFelt(
                    verdi = if (s.kg == 0.0) "" else kgTekst(s.kg), hint = f?.let { kgTekst(it.kg) } ?: "0", desimal = true,
                    beskrivelse = "kg i sett ${j + 1}", modifier = Modifier.width(70.dp),
                ) { t -> endreSett(j) { it.copy(kg = t.replace(',', '.').toDoubleOrNull() ?: 0.0) } }
                TallFelt(
                    verdi = if (maal == Maal.TID) (if (s.sek == 0) "" else "${s.sek}") else (if (s.reps == 0) "" else "${s.reps}"),
                    hint = f?.let { if (maal == Maal.TID) "${it.sek}" else "${it.reps}" } ?: "0",
                    desimal = false, beskrivelse = "${if (maal == Maal.TID) "sekunder" else "reps"} i sett ${j + 1}", modifier = Modifier.width(62.dp),
                ) { t -> endreSett(j) { if (maal == Maal.TID) it.copy(sek = t.toIntOrNull() ?: 0) else it.copy(reps = t.toIntOrNull() ?: 0) } }
                IconToggleButton(
                    checked = s.ferdig,
                    onCheckedChange = { haket ->
                        // Tomt felt: bruk forrige gang når hun haker av uten å skrive.
                        endreSett(j) { x ->
                            var y = x.copy(ferdig = haket)
                            if (haket && f != null) {
                                if (y.kg == 0.0 && maal == Maal.KG_REPS) y = y.copy(kg = f.kg)
                                if (y.reps == 0 && maal != Maal.TID) y = y.copy(reps = f.reps)
                                if (y.sek == 0 && maal == Maal.TID) y = y.copy(sek = f.sek)
                            }
                            y
                        }
                        if (haket) { Hvile.start(d.innst.hviletid); feirRekorder(ctx, okt.id) }
                    },
                    modifier = Modifier.size(48.dp),
                ) {
                    Box(
                        Modifier.size(30.dp).clip(RoundedCornerShape(9.dp)).background(if (s.ferdig) p.aksent else p.kort2),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            Icons.Filled.Check, if (s.ferdig) "Sett ${j + 1} ferdig" else "Hak av sett ${j + 1}",
                            tint = if (s.ferdig) p.paAksent else p.dempet, modifier = Modifier.size(20.dp),
                        )
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            // Fjern siste sett (gk 21.12.2026: aktiv økt hadde ingen måte å fjerne et sett på). Angre i boblen.
            if (oo.sett.size > 1) TextButton(
                onClick = {
                    val fjernet = oo.sett.last(); val nr = oo.sett.size
                    Lager.endreOkt(ctx, okt.id) { k -> k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks) o else o.copy(sett = o.sett.dropLast(1)) }) }
                    Bobler.angre("Sett $nr er fjernet") {
                        Lager.endreOkt(ctx, okt.id) { k -> k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks || o.ovelseId != oo.ovelseId) o else o.copy(sett = o.sett + fjernet) }) }
                    }
                },
                colors = ButtonDefaults.textButtonColors(containerColor = p.kort2, contentColor = p.tekst),
                shape = RoundedCornerShape(12.dp),
            ) { Icon(Icons.Filled.Remove, null); Spacer(Modifier.width(4.dp)); Text("Fjern") }
            TextButton(
                onClick = {
                    Lager.endreOkt(ctx, okt.id) { k ->
                        k.copy(ovelser = k.ovelser.mapIndexed { i, o -> if (i != indeks) o else o.copy(sett = o.sett + (o.sett.lastOrNull()?.copy(ferdig = false) ?: Sett())) })
                    }
                },
                modifier = Modifier.weight(1f),
                colors = ButtonDefaults.textButtonColors(containerColor = p.kort2, contentColor = p.tekst),
                shape = RoundedCornerShape(12.dp),
            ) { Icon(Icons.Filled.Add, null); Spacer(Modifier.width(4.dp)); Text("Sett") }
        }
    }
}

@Composable
private fun Etikett(t: String, modifier: Modifier, align: TextAlign = TextAlign.Start) =
    Text(t, modifier, style = MaterialTheme.typography.labelMedium, color = LocalPalett.current.dempet, textAlign = align)

/** Et lite tallfelt som lagrer mens hun skriver. */
@Composable
fun TallFelt(verdi: String, hint: String, desimal: Boolean, beskrivelse: String, modifier: Modifier = Modifier, onEndre: (String) -> Unit) {
    val p = LocalPalett.current
    var tekst by remember { mutableStateOf(verdi) }
    // Endres verdien utenfra (angre, synk fra den andre telefonen), vis den – men ikke midt i «42,» mens hun skriver.
    LaunchedEffect(verdi) {
        val a = tekst.replace(',', '.').toDoubleOrNull() ?: 0.0
        val b = verdi.replace(',', '.').toDoubleOrNull() ?: 0.0
        if (a != b) tekst = verdi
    }
    Box(modifier.padding(horizontal = 3.dp).height(40.dp).clip(RoundedCornerShape(10.dp)).background(p.kort2), contentAlignment = Alignment.Center) {
        if (tekst.isEmpty()) Text(hint, style = MaterialTheme.typography.titleMedium, color = p.dempet)
        BasicTextField(
            value = tekst,
            onValueChange = { ny ->
                val renset = ny.filter { it.isDigit() || (desimal && (it == ',' || it == '.')) }.take(6)
                tekst = renset; onEndre(renset)
            },
            singleLine = true,
            textStyle = MaterialTheme.typography.titleMedium.copy(textAlign = TextAlign.Center, color = p.tekst),
            cursorBrush = SolidColor(p.aksent),
            keyboardOptions = KeyboardOptions(keyboardType = if (desimal) KeyboardType.Decimal else KeyboardType.Number),
            modifier = Modifier.fillMaxWidth().semantics { contentDescription = beskrivelse },
        )
    }
}

/** Sjekker om de avhakede settene gir nye rekorder, og viser rekordkortet for den viktigste (med konfetti hvis den er på). */
fun feirRekorder(ctx: Context, oktId: String) {
    val d = Lager.last(ctx)
    val okt = d.okter.firstOrNull { it.id == oktId } ?: return
    val feiret = ctx.getSharedPreferences("feiret", Context.MODE_PRIVATE)
    val nye = nyeRekorder(d, okt).filter { r -> !feiret.getBoolean("$oktId:${r.ovelseId}:${r.type}:${r.verdi}", false) }
    val r = nye.firstOrNull() ?: return
    nye.forEach { x -> feiret.edit().putBoolean("$oktId:${x.ovelseId}:${x.type}:${x.verdi}", true).apply() }
    val f = d.innst.feiring
    val navn = d.ovelse(r.ovelseId)?.navn ?: "Øvelsen"
    val foer = beste(d.ferdigeOkter.filter { it.id != oktId })[r.ovelseId to r.type]
    val brikker = mutableListOf<String>()
    if (foer != null) brikker += when (r.type) {
        RekordType.KG -> "+${kgTekst(r.kg - foer.kg)} kg"
        RekordType.RM -> "+${kgTekst(Math.round((r.verdi - foer.verdi) * 10) / 10.0)} kg"
        RekordType.REPS -> "+${r.reps - foer.reps} reps"
        RekordType.VOLUM -> "+${tonnTekst(r.verdi - foer.verdi)}"
    }
    if (f.xp) brikker += "+$XP_PER_REKORD XP · nivå ${nivaa(xp(d) + XP_PER_REKORD).first}"
    val stort = when (r.type) {
        RekordType.KG -> "${kgTekst(r.kg)} kg"
        RekordType.RM -> "${kgTekst(Math.round(r.verdi * 10) / 10.0)} kg"
        RekordType.REPS -> "${r.reps} reps"
        RekordType.VOLUM -> tonnTekst(r.verdi)
    }
    val ovelseTekst = when (r.type) {
        RekordType.KG -> navn
        RekordType.RM -> "$navn · estimert 1RM"
        RekordType.REPS -> "$navn · på ${kgTekst(r.kg)} kg"
        RekordType.VOLUM -> "$navn · volum"
    }
    Bobler.vis(Boble("NY PERSONLIG REKORD", rekord = RekordVisning(stort, ovelseTekst, brikker)))
    if (f.konfetti) Bobler.startKonfetti()
}

/** Oppsummeringen når hun trykker Ferdig: Tid/Volum, elefanten, rekorder i dag, nye merker og «Lagre økta». */
@Composable
fun OktFerdigSkjerm() {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val okt = d.aktivOkt ?: run { LaunchedEffect(Unit) { nav.hjem() }; return }
    val o = remember(okt) { oppsummer(d, okt, varighet(okt)) }
    val f = d.innst.feiring

    Box(Modifier.fillMaxSize().background(p.flate)) {
        LazyColumn(Modifier.fillMaxSize().statusBarsPadding(), contentPadding = PaddingValues(16.dp, 8.dp, 16.dp, 110.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { nav.tilbake() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake til økta") }
                    Text("Bra jobba!", style = MaterialTheme.typography.headlineMedium)
                }
                Text(okt.visningsnavn, style = MaterialTheme.typography.titleMedium, color = p.dempet, modifier = Modifier.padding(start = 12.dp))
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Kort(Modifier.weight(1f)) { Tall("Tid", o.tid) }
                    Kort(Modifier.weight(1f)) { Tall("Volum", tonnTekst(o.kg)) }
                    Kort(Modifier.weight(1f)) { Tall("Sett", "${o.sett}") }
                }
            }
            val elefant = o.elefant
            if (f.elefant && elefant != null) item {
                Kort(Modifier.fillMaxWidth(), farge = p.kort2) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Icon(Icons.Outlined.Pets, null, tint = p.aksent, modifier = Modifier.size(32.dp))
                        Spacer(Modifier.width(12.dp))
                        Text(elefant, style = MaterialTheme.typography.titleMedium)
                    }
                }
            }
            if (o.rekorder.isNotEmpty()) {
                item { Text("Rekorder i dag", style = MaterialTheme.typography.titleLarge) }
                items(o.rekorder) { r ->
                    Kort(Modifier.fillMaxWidth()) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.EmojiEvents, null, tint = p.aksent)
                            Spacer(Modifier.width(12.dp))
                            Text(rekordTekst(r, d.ovelse(r.ovelseId)?.navn?.lowercase(Norsk) ?: "øvelsen"), style = MaterialTheme.typography.bodyLarge)
                        }
                    }
                }
            }
            if (f.merker && o.nyeMerker.isNotEmpty()) {
                item { Text("Nye merker", style = MaterialTheme.typography.titleLarge) }
                items(o.nyeMerker) { m ->
                    Kort(Modifier.fillMaxWidth()) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Outlined.MilitaryTech, null, tint = p.aksent)
                            Spacer(Modifier.width(12.dp))
                            Column { Text(m.navn, style = MaterialTheme.typography.titleMedium); Text(m.tekst, style = MaterialTheme.typography.bodySmall, color = p.dempet) }
                        }
                    }
                }
            }
        }
        LimeKnapp("Lagre økta", Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(16.dp), ikon = Icons.Filled.Check) {
            // Uten ett eneste avhaket sett lagres ikke økta (den ville telt i ukemål og rekke) – med angre (gk 21.12.2026).
            val tom = okt.ovelser.none { ov -> ov.sett.any { it.ferdig } }
            if (tom) {
                Lager.settOktSlettet(ctx, okt.id, true)
                Hvile.slutt.value = null
                nav.hjem()
                Bobler.angre("Økta hadde ingen avhakede sett og ble ikke lagret") { Lager.settOktSlettet(ctx, okt.id, false) }
                return@LimeKnapp
            }
            Lager.ferdigOkt(ctx, okt.id)
            Hvile.slutt.value = null
            nav.hjem()
            Bobler.vis(Boble("Økta er lagret", "${o.sett} sett · ${tonnTekst(o.kg)}"))
        }
    }
}

/** Arket for å velge øvelse til økta. Søk, eller lag en ny (samme ark som under Øvelser). */
@Composable
fun VelgOvelseArk(d: Data, onVelg: (String) -> Unit, onLukk: () -> Unit) {
    val nyArk = LocalOvelseArk.current
    val p = LocalPalett.current
    var sok by remember { mutableStateOf("") }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true), containerColor = p.kort) {
        Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp)) {
            OutlinedTextField(sok, { sok = it }, label = { Text("Søk etter øvelse") }, singleLine = true, modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(14.dp))
            val treff = d.synligeOvelser.filter { it.navn.contains(sok.trim(), ignoreCase = true) }
            LazyColumn(Modifier.fillMaxWidth().heightIn(max = 480.dp)) {
                item {
                    ListItem(
                        headlineContent = { Text(if (sok.isBlank()) "Ny øvelse" else "Ny øvelse: ${sok.trim()}", color = p.aksent) },
                        leadingContent = { Icon(Icons.Filled.Add, null, tint = p.aksent) },
                        colors = ListItemDefaults.colors(containerColor = p.kort),
                        modifier = Modifier.clickable {
                            onLukk()
                            nyArk(OvelseArkValg(null, sok.trim().replaceFirstChar { it.uppercase() }) { id -> onVelg(id) })
                        },
                    )
                }
                items(treff, key = { it.id }) { o ->
                    ListItem(
                        headlineContent = { Text(o.navn) },
                        supportingContent = { Text(listOf(o.gruppe, o.utstyr).filter { it.isNotBlank() }.joinToString(" · "), color = p.dempet) },
                        leadingContent = { OvelseBilde(o, Modifier.size(44.dp)) },
                        colors = ListItemDefaults.colors(containerColor = p.kort),
                        modifier = Modifier.clickable { onVelg(o.id) },
                    )
                }
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

/** En ferdig økt fra historikken. Kan gjentas eller slettes (med angre). */
@Composable
fun VisOktSkjerm(id: String) {
    val ctx = LocalContext.current.applicationContext
    val nav = LocalNav.current
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val k = d.okter.firstOrNull { it.id == id && !it.slettet } ?: run { LaunchedEffect(Unit) { nav.tilbake() }; return }
    LazyColumn(Modifier.fillMaxSize().background(p.flate).statusBarsPadding(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { nav.tilbake() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") }
                Column(Modifier.weight(1f)) {
                    Text(k.visningsnavn, style = MaterialTheme.typography.titleLarge)
                    Text(k.dato.format(DatoFormat).replaceFirstChar { it.uppercase() }, style = MaterialTheme.typography.labelMedium, color = p.dempet)
                }
                IconButton(onClick = {
                    Lager.settOktSlettet(ctx, k.id, true); nav.tilbake()
                    Bobler.angre("Økta er slettet") { Lager.settOktSlettet(ctx, k.id, false) }
                }) { Icon(Icons.Outlined.Delete, "Slett økta") }
            }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Kort(Modifier.weight(1f)) { Tall("Tid", varighet(k)) }
                Kort(Modifier.weight(1f)) { Tall("Volum", tonnTekst(totaltKg(listOf(k)))) }
            }
        }
        items(k.ovelser) { o ->
            val ov = d.ovelse(o.ovelseId)
            Kort(Modifier.fillMaxWidth()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (ov != null) OvelseBilde(ov, Modifier.size(40.dp))
                    Spacer(Modifier.width(10.dp))
                    Text(ov?.navn ?: "Øvelse", style = MaterialTheme.typography.titleMedium, color = p.aksent)
                }
                Spacer(Modifier.height(6.dp))
                o.sett.forEachIndexed { j, s ->
                    Text(
                        "${j + 1}.  " + when (ov?.maal ?: Maal.KG_REPS) {
                            Maal.KG_REPS -> "${kgTekst(s.kg)} kg × ${s.reps}"
                            Maal.TID -> sekTekst(s.sek)
                            Maal.REPS -> "${s.reps} reps"
                        },
                        style = MaterialTheme.typography.bodyLarge,
                    )
                }
            }
        }
        item { LimeKnapp("Gjenta økta") { Lager.startOkt(ctx, k); nav.til(Side.AktivOkt) } }
    }
}


/** To korte dunk når hvilen er over. */
fun vibrer(ctx: android.content.Context) {
    runCatching {
        val v = if (android.os.Build.VERSION.SDK_INT >= 31)
            ctx.getSystemService(android.os.VibratorManager::class.java).defaultVibrator
        else @Suppress("DEPRECATION") ctx.getSystemService(android.os.Vibrator::class.java)
        v.vibrate(android.os.VibrationEffect.createWaveform(longArrayOf(0, 180, 120, 180), -1))
    }
}
