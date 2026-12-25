@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.util.UUID

/** Et mål hun jobber mot hver dag (f.eks. «Gå 8000 skritt»). Hun lager så mange hun vil, men velger bare 3 per dag til å ligge øverst. */
data class Maal(val id: String = UUID.randomUUID().toString(), val navn: String, val opprettet: LocalDate = LocalDate.now())

const val MAAL_VALGT = 1
const val MAAL_GJORT = 2
const val MAAL_PER_DAG = 3

/** Statistikk for ett mål i en periode. */
data class MaalStat(val maal: Maal, val gjortDager: Int, val valgtDager: Int, val rekke: Int, val totalt: Int)

private fun Data.flagg(dato: LocalDate, id: String): Int = maalDag["$dato:$id"] ?: 0
fun Data.maalValgt(m: Maal, dato: LocalDate) = flagg(dato, m.id) and MAAL_VALGT != 0
fun Data.maalGjort(m: Maal, dato: LocalDate) = flagg(dato, m.id) and MAAL_GJORT != 0

/** Dagens valgte mål (maks 3), i den rekkefølgen målene ble laget. */
fun Data.valgteMaal(dato: LocalDate): List<Maal> = maal.filter { maalValgt(it, dato) }.take(MAAL_PER_DAG)

/** Målene som ikke er valgt til toppen: de ligger nederst og kan krysses av. */
fun Data.andreMaal(dato: LocalDate): List<Maal> = maal.filterNot { maalValgt(it, dato) }

/** Dager på rad med målet gjort (i dag teller med hvis gjort, ellers telles fra i går). */
fun Data.maalRekke(m: Maal, idag: LocalDate): Int {
    var d = if (maalGjort(m, idag)) idag else idag.minusDays(1)
    var n = 0
    while (maalGjort(m, d)) { n++; d = d.minusDays(1) }
    return n
}

fun Data.maalStat(m: Maal, fra: LocalDate, til: LocalDate, idag: LocalDate): MaalStat {
    val slutt = minOf(til, idag)
    val dager = generateSequence(fra) { it.plusDays(1) }.takeWhile { !it.isAfter(slutt) }.toList()
    return MaalStat(
        m, dager.count { maalGjort(m, it) }, dager.count { maalValgt(m, it) }, maalRekke(m, idag),
        maalDag.count { (k, v) -> k.endsWith(":${m.id}") && v and MAAL_GJORT != 0 },
    )
}

/** Vann- og kaffevanen (teller-vaner med «vann» / «kaffe» i navnet). */
fun Data.vannVane(): Vane? = vaner.firstOrNull { it.type == Type.TELL && it.navn.contains("vann", ignoreCase = true) }
fun Data.kaffeVane(): Vane? = vaner.firstOrNull { it.type == Type.TELL && it.navn.contains("kaffe", ignoreCase = true) }

fun Lager.lagreMaal(ctx: android.content.Context, m: Maal) = endre(ctx) { d ->
    d.copy(maal = if (d.maal.any { it.id == m.id }) d.maal.map { if (it.id == m.id) m else it } else d.maal + m)
}

fun Lager.slettMaal(ctx: android.content.Context, id: String) = endre(ctx) { d ->
    d.copy(maal = d.maal.filterNot { it.id == id }, maalDag = d.maalDag.filterKeys { !it.endsWith(":$id") })
}

private fun Data.medFlagg(dato: LocalDate, id: String, f: Int): Data {
    val k = "$dato:$id"
    return copy(maalDag = if (f == 0) maalDag - k else maalDag + (k to f))
}

/** Legger et mål på toppen av dagen (eller tar det bort). Returnerer false når det allerede ligger tre der. */
fun Lager.velgMaal(ctx: android.content.Context, dato: LocalDate, id: String, valgt: Boolean): Boolean {
    var ok = true
    endre(ctx) { d ->
        val m = d.maal.firstOrNull { it.id == id } ?: return@endre d
        if (valgt && !d.maalValgt(m, dato) && d.valgteMaal(dato).size >= MAAL_PER_DAG) { ok = false; d }
        else {
            val f = d.maalDag["$dato:$id"] ?: 0
            d.medFlagg(dato, id, if (valgt) f or MAAL_VALGT else f and MAAL_VALGT.inv())
        }
    }
    return ok
}

/** Krysser av målet for dagen, eller fjerner avkryssingen. */
fun Lager.krysMaal(ctx: android.content.Context, dato: LocalDate, id: String) = endre(ctx) { d ->
    val f = d.maalDag["$dato:$id"] ?: 0
    d.medFlagg(dato, id, f xor MAAL_GJORT)
}

/** Én telling opp (eller ned) for vann/kaffe. Finnes ikke vanen ennå, lages den første gang hun trykker. */
fun tellVannKaffe(ctx: android.content.Context, @Suppress("UNUSED_PARAMETER") vist: Data, kaffe: Boolean, dato: LocalDate, delta: Int) {
    val d = Lager.last(ctx) // det som ligger der nå: to raske trykk telles begge, og lager ikke to vaner
    val v = (if (kaffe) d.kaffeVane() else d.vannVane()) ?: Vane(
        navn = if (kaffe) "Kaffe" else "Vann", ikon = if (kaffe) "kaffe" else "vann", farge = if (kaffe) 3 else 1,
        type = Type.TELL, maal = if (kaffe) 0 else 8, enhet = if (kaffe) "kopper" else "glass",
    ).also { Lager.lagreVane(ctx, it) }
    Lager.settVerdi(ctx, v.id, dato, (d.antall(v, dato) + delta).coerceIn(0, 99))
}

/** Fast teller-boks øverst i Min dag: hvert trykk gir 1 poeng (daglige og langtids), telleren starter på 0 hver dag.
 *  Hvert trykk er en egen poengpost «h:<dato>:<nr>» i [Data.poeng] – følger synken mellom telefonene, og er verken vane eller mål, så den kommer ikke i statistikken. */
const val HUSARB_NAVN = "husarb 20m"
fun Data.husarbAntall(dato: LocalDate): Int = poeng.keys.count { it.startsWith("h:$dato:") }

fun husarbTell(ctx: android.content.Context, dato: LocalDate, delta: Int) {
    Lager.endre(ctx) { d ->
        val n = d.husarbAntall(dato)
        val p = d.poeng.toMutableMap()
        if (delta > 0) p["h:$dato:${n + 1}"] = Poeng(dato, 1, "gjort", HUSARB_NAVN)
        else if (n > 0) p.remove("h:$dato:$n")
        d.copy(poeng = p)
    }
}

/** Raden øverst i Min dag: dagens tre mål pluss Vann og Kaffe, fem bokser ved siden av hverandre. */
@Composable
fun MaalRad(d: Data, dato: LocalDate, onVelg: () -> Unit, onMaal: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val valgte = d.valgteMaal(dato)
    val fremtid = dato.isAfter(LocalDate.now())
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text("Dagens mål", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
            TextButton(onClick = onMaal) { Text("Mine mål ›") }
        }
        BoxWithConstraints(Modifier.fillMaxWidth()) {
        // Seks bokser: får de ikke plass på bredden, sveipes raden sidelengs.
        val bredde = maxOf((maxWidth - 30.dp) / 6, 62.dp)
        Row(Modifier.fillMaxWidth().height(84.dp).horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            for (i in 0 until MAAL_PER_DAG) {
                val m = valgte.getOrNull(i)
                if (m == null) {
                    Boks(Modifier.width(bredde), "Velg", "Velg mål", false, onClick = onVelg)
                } else {
                    val gjort = d.maalGjort(m, dato)
                    Boks(Modifier.width(bredde), m.navn, "Mål ${m.navn}", gjort, enabled = !fremtid, klikk = if (gjort) "Fjern avkryssing" else "Kryss av") {
                        Lager.krysMaal(ctx, dato, m.id)
                    }
                }
            }
            val vann = d.vannVane(); val kaffe = d.kaffeVane()
            TellBoks(Modifier.width(bredde), "Vann", vann?.let { d.antall(it, dato) } ?: 0, !fremtid,
                { tellVannKaffe(ctx, d, false, dato, 1) }, { tellVannKaffe(ctx, d, false, dato, -1) })
            TellBoks(Modifier.width(bredde), "Kaffe", kaffe?.let { d.antall(it, dato) } ?: 0, !fremtid,
                { tellVannKaffe(ctx, d, true, dato, 1) }, { tellVannKaffe(ctx, d, true, dato, -1) })
            TellBoks(Modifier.width(bredde), HUSARB_NAVN, d.husarbAntall(dato), !fremtid,
                { husarbTell(ctx, dato, 1) }, { husarbTell(ctx, dato, -1) }, maxLinjer = 2)
        }
        }
    }
}

@Composable
private fun Boks(modifier: Modifier, tekst: String, beskrivelse: String, gjort: Boolean, enabled: Boolean = true, klikk: String? = null, onClick: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = if (gjort) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
        modifier = modifier.fillMaxHeight().semantics { contentDescription = beskrivelse + if (gjort) ", gjort" else "" }
            .clickable(enabled = enabled, onClickLabel = klikk, onClick = onClick),
    ) {
        Column(Modifier.fillMaxSize().padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            if (gjort) Icon(Icons.Filled.Check, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp))
            Text(tekst, style = MaterialTheme.typography.labelMedium, textAlign = TextAlign.Center, maxLines = 3, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun TellBoks(modifier: Modifier, navn: String, antall: Int, enabled: Boolean, onPluss: () -> Unit, onMinus: () -> Unit, maxLinjer: Int = 1) {
    Surface(
        shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.secondaryContainer,
        modifier = modifier.fillMaxHeight().semantics { contentDescription = "$navn, $antall i dag" }
            .combinedClickable(enabled = enabled, onClickLabel = "Legg til én $navn", onLongClickLabel = "Fjern én $navn", onLongClick = onMinus, onClick = onPluss),
    ) {
        Column(Modifier.fillMaxSize().padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Text("$antall", style = MaterialTheme.typography.titleLarge)
            Text(navn, style = MaterialTheme.typography.labelMedium, maxLines = maxLinjer, textAlign = TextAlign.Center)
        }
    }
}

/** Målene som ikke ligger på toppen i dag: nederst på I dag og Min dag, så hun kan krysse av om hun gjør dem. */
@Composable
fun AndreMaal(d: Data, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    val andre = d.andreMaal(dato)
    if (andre.isEmpty()) return
    val fremtid = dato.isAfter(LocalDate.now())
    var utfoldet by remember { mutableStateOf(Innstillinger.andreMaalApne(ctx)) }
    Column(Modifier.fillMaxWidth().padding(top = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier.fillMaxWidth().heightIn(min = 48.dp)
                .clickable(onClickLabel = if (utfoldet) "Fold ut andre mål" else "Fold sammen andre mål") { utfoldet = !utfoldet; Innstillinger.settAndreMaalApne(ctx, utfoldet) }
                .semantics { contentDescription = "Andre mål, " + if (utfoldet) "utfoldet" else "sammenfoldet" },
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text("Andre mål", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 4.dp).weight(1f))
            Icon(if (utfoldet) Icons.Filled.KeyboardArrowUp else Icons.Filled.KeyboardArrowDown, null, tint = MaterialTheme.colorScheme.primary)
        }
        if (utfoldet) andre.forEach { m ->
            val gjort = d.maalGjort(m, dato)
            Surface(
                shape = RoundedCornerShape(16.dp), color = if (gjort) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = "Annet mål ${m.navn}" + if (gjort) ", gjort" else "" }
                    .clickable(enabled = !fremtid, onClickLabel = if (gjort) "Fjern avkryssing" else "Kryss av") { Lager.krysMaal(ctx, dato, m.id) },
            ) {
                Row(Modifier.heightIn(min = 52.dp).padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(m.navn, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                    if (gjort) Icon(Icons.Filled.Check, null, tint = MaterialTheme.colorScheme.primary)
                }
            }
        }
    }
}

/** Velg dagens mål (maks 3) blant alle målene. Brukes både i morgenspørsmålet og på siden Mål. Her kan hun også lage nye. */
@Composable
fun MaalVelger(d: Data, dato: LocalDate, modifier: Modifier = Modifier, medNytt: Boolean = true) {
    val ctx = LocalContext.current.applicationContext
    var tekst by remember { mutableStateOf("") }
    var full by remember { mutableStateOf(false) }
    Column(modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text("${d.valgteMaal(dato).size} av $MAAL_PER_DAG valgt", style = MaterialTheme.typography.labelLarge)
        if (full) Text("Du kan bare ha tre mål på toppen. Fjern ett først.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error)
        if (d.maal.isEmpty()) Text("Du har ingen mål ennå. Lag det første i feltet «Nytt mål».", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        d.maal.forEach { m ->
            val valgt = d.maalValgt(m, dato)
            Row(
                Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(onClickLabel = if (valgt) "Fjern ${m.navn} fra toppen" else "Legg ${m.navn} på toppen") {
                    full = !Lager.velgMaal(ctx, dato, m.id, !valgt)
                }.semantics { contentDescription = "Velg ${m.navn}" + if (valgt) ", valgt" else "" },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Checkbox(checked = valgt, onCheckedChange = null)
                Spacer(Modifier.width(12.dp))
                Text(m.navn, style = MaterialTheme.typography.bodyLarge)
            }
        }
        if (medNytt) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                tekst, { tekst = it }, modifier = Modifier.weight(1f), singleLine = true, label = { Text("Nytt mål") },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
            FilledTonalIconButton(onClick = {
                if (tekst.isNotBlank()) { Lager.lagreMaal(ctx, Maal(navn = tekst.trim())); tekst = "" }
            }, modifier = Modifier.semantics { contentDescription = "Legg til mål" }) { Icon(Icons.Filled.Add, null) }
        }
    }
}

/** Spørsmålet første gang hun åpner appen hver dag: hvilke mål har du i dag? */
@Composable
fun MaalMorgenDialog(d: Data, dato: LocalDate, onFerdig: () -> Unit) {
    AlertDialog(
        onDismissRequest = onFerdig,
        title = { Text("Hvilke mål har du i dag?") },
        text = { Column { Text("Velg opptil tre. De ligger øverst i Min dag.", style = MaterialTheme.typography.bodyMedium); MaalVelger(d, dato, Modifier.padding(top = 8.dp), medNytt = false) } },
        confirmButton = { TextButton(onClick = onFerdig) { Text("Ferdig") } },
        dismissButton = { TextButton(onClick = onFerdig) { Text("Ikke nå") } },
    )
}

/** Siden Mål: velg dagens tre, lag nye, endre navn og slett. */
@Composable
fun MaalSkjerm(d: Data, idag: LocalDate, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var redigerer by remember { mutableStateOf<Maal?>(null) }
    var nyttNavn by remember { mutableStateOf("") }
    Scaffold(topBar = {
        TopAppBar(title = { Text("Mine mål") }, navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } })
    }) { innrykk ->
        LazyColumn(Modifier.padding(innrykk).fillMaxSize(), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            item { Text("Velg hvilke tre som ligger øverst i dag", style = MaterialTheme.typography.titleMedium) }
            item { MaalVelger(d, idag) }
            if (d.maal.isNotEmpty()) item { Text("Endre og slett", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 12.dp)) }
            items(d.maal, key = { "m-${it.id}" }) { m ->
                if (redigerer?.id == m.id) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(nyttNavn, { nyttNavn = it }, modifier = Modifier.weight(1f), singleLine = true, label = { Text("Navn på målet") })
                        TextButton(onClick = {
                            if (nyttNavn.isNotBlank()) Lager.lagreMaal(ctx, m.copy(navn = nyttNavn.trim()))
                            redigerer = null
                        }) { Text("Lagre navn") }
                    }
                } else {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(m.navn, Modifier.weight(1f).clickable(onClickLabel = "Endre ${m.navn}") { redigerer = m; nyttNavn = m.navn }.padding(vertical = 12.dp), style = MaterialTheme.typography.bodyLarge)
                        IconButton(onClick = { Lager.slettMaal(ctx, m.id) }, modifier = Modifier.semantics { contentDescription = "Slett ${m.navn}" }) { Icon(Icons.Filled.Delete, null) }
                    }
                }
            }
        }
    }
}
