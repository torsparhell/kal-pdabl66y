@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.ui.draw.clip
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import java.time.LocalDate

/** Kortet øverst i Min dag og I dag: poengene hennes. Trykk åpner Belønninger. */
@Composable
fun PoengKort(d: Data, idag: LocalDate, onApne: () -> Unit) {
    Surface(
        shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.tertiaryContainer,
        modifier = Modifier.fillMaxWidth().clickable(onClickLabel = "Åpne belønninger", onClick = onApne),
    ) {
        Row(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("⭐ ${d.dagPoeng(idag)} daglige poeng i dag", style = MaterialTheme.typography.titleSmall)
                Text("${saldoTekst(d.langPoeng())} langtidspoeng" + if (d.langPoeng() < 0) " (poenggjeld)" else "", style = MaterialTheme.typography.bodyMedium)
            }
            Text("Belønninger ›", style = MaterialTheme.typography.labelLarge)
        }
    }
}

/** Siden Belønninger: saldo, belønningene hun har laget (med pris), og hva hun har tjent og brukt. */
@Composable
fun BelonningerSkjerm(d: Data, idag: LocalDate, onTilbake: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var redigerer by remember { mutableStateOf<Belonning?>(null) }
    var ny by remember { mutableStateOf(false) }
    var sorterPris by remember { mutableStateOf(Innstillinger.belonningerSorterPris(ctx)) }
    var gjeldMelding by remember { mutableStateOf<String?>(null) }
    var foldede by remember { mutableStateOf(Innstillinger.foldedeBelonninger(ctx)) }
    val tjent = d.poeng.entries.sortedByDescending { it.value.dato }.take(8)
    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("Belønninger") },
                navigationIcon = { IconButton(onClick = onTilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") } },
            )
        },
    ) { innrykk ->
        LazyColumn(
            Modifier.padding(innrykk).fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 32.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            gjeldMelding?.let { m -> item(key = "gjeldmelding") { Text(m, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.error) } }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    SaldoKort("Daglige poeng", "${d.dagPoeng(idag)}", "Nullstilles hver natt", Modifier.weight(1f))
                    SaldoKort("Langtidspoeng", saldoTekst(d.langPoeng()), if (d.langPoeng() < 0) "Poenggjeld (maks −$MAKS_GJELD)" else "Samles opp", Modifier.weight(1f))
                }
            }
            if (ny || redigerer != null) {
                item(key = "skjema-${redigerer?.id ?: "ny"}") { BelonningSkjema(redigerer, onLukk = { ny = false; redigerer = null }) }
            }
            item { Text("Dine belønninger", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 12.dp)) }
            if (d.belonninger.isEmpty()) {
                item { Text("Ingen belønninger ennå. Lag dem selv og sett prisen du vil.", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant) }
            }
            item(key = "sortering") {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Sorter", style = MaterialTheme.typography.labelLarge)
                    FilterChip(selected = !sorterPris, onClick = { sorterPris = false; Innstillinger.settBelonningerSorterPris(ctx, false) }, label = { Text("Alfabetisk") })
                    FilterChip(selected = sorterPris, onClick = { sorterPris = true; Innstillinger.settBelonningerSorterPris(ctx, true) }, label = { Text("Etter pris") })
                }
            }
            PoengType.entries.forEach { type ->
                val liste = d.belonninger.filter { it.type == type }.let { l ->
                    if (sorterPris) l.sortedWith(compareBy<Belonning> { it.pris }.thenBy { it.navn.lowercase() }) else l.sortedBy { it.navn.lowercase() }
                }
                val folded = type.name in foldede
                item(key = "seksjon-${type.name}") {
                    Row(
                        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp))
                            .clickable(onClickLabel = if (folded) "Vis ${type.tekst}" else "Skjul ${type.tekst}") {
                                foldede = if (folded) foldede - type.name else foldede + type.name
                                Innstillinger.settFoldedeBelonninger(ctx, foldede)
                            }
                            .heightIn(min = 44.dp).padding(horizontal = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(type.tekst, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
                        Text("${liste.size}  ", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Icon(if (folded) Icons.Filled.KeyboardArrowDown else Icons.Filled.KeyboardArrowUp, if (folded) "Foldet sammen" else "Åpen", tint = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                if (!folded) {
                    if (liste.isEmpty()) item(key = "tom-${type.name}") {
                        Text("Ingen belønninger her ennå.", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(start = 4.dp))
                    }
                    items(liste, key = { "b-${it.id}" }) { b ->
                val nok = d.kanBruke(b, idag)
                val paaGjeld = b.type == PoengType.LANG && d.langPoeng() < b.pris
                Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceVariant, modifier = Modifier.fillMaxWidth()) {
                    Row(Modifier.padding(start = 16.dp, top = 8.dp, bottom = 8.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f).clickable(onClickLabel = "Rediger ${b.navn}") { redigerer = b }.padding(vertical = 4.dp)) {
                            Text(b.navn, style = MaterialTheme.typography.titleSmall)
                            Text("${b.pris} ${b.type.tekst.lowercase()}" + if (paaGjeld && nok) " · på forhånd (poenggjeld)" else "", style = MaterialTheme.typography.bodySmall)
                        }
                        Button(
                            onClick = {
                                gjeldMelding = if (Lager.brukBelonning(ctx, b.id, idag)) null
                                else "Grensen for poenggjeld er nådd: langtidspoengene kan ikke gå lavere enn −$MAKS_GJELD. Tjen noen poeng først."
                            },
                            enabled = nok || (b.type == PoengType.LANG),
                            modifier = Modifier.semantics { contentDescription = "Bruk ${b.navn}" },
                        ) { Text("Bruk") }
                    }
                }
            }
                }
            }
            if (!ny && redigerer == null) item {
                OutlinedButton(onClick = { ny = true }, modifier = Modifier.fillMaxWidth()) {
                    Icon(Icons.Filled.Add, null); Spacer(Modifier.width(8.dp)); Text("Ny belønning")
                }
            }
            item { Text("Slik tjener du poeng", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 16.dp)) }
            item {
                Text(
                    "Alt du gjør gir poeng, både vaner, rutiner og oppgaver, og like mange av begge typene.\n" +
                        "• 1 poeng for å gjøre det på dagen (oppgaver gir alltid minst 1 poeng, også etter fristen).\n" +
                        "• +1 for å gjøre en oppgave før fristen eller planlagt dag (vaner gir like mye uansett klokkeslett).\n" +
                        "• 1 poeng per underoppgave, når du har gjort så mange som du har valgt, og for resten når oppgaven er ferdig.\n" +
                        "• Langtidspoeng kan brukes på forhånd: du kan ha opptil −$MAKS_GJELD poeng i gjeld, og nye poeng betaler den ned først.\n" +
                        "• Bonus når rekka når 7, 14, 30, 60, 100 og 365 dager.\n" +
                        "• +${PoengRegler.IGJEN_BONUS} når du endelig gjør noe du ikke har gjort på over en uke.\n" +
                        "• +${PoengRegler.RUTINE_BONUS} når hele rutinen er gjort.\n" +
                        "Teller-vaner uten mål gir ikke poeng. Fjerner du haken, trekkes poengene tilbake.",
                    style = MaterialTheme.typography.bodyMedium,
                )
            }
            if (tjent.isNotEmpty()) {
                item { Text("Sist tjent", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 16.dp)) }
                // Nøkkelen fra dataene: to like linjer (to grupper underoppgaver samme dag) ga samme nøkkel, og siden krasjet (22.12.2026).
                items(tjent, key = { "t-${it.key}" }) { (_, p) ->
                    Text("+${p.p}  ${p.navn} (${p.tekst}) · ${datoTekst(p.dato, idag)}", style = MaterialTheme.typography.bodyMedium)
                }
            }
            if (d.brukt.isNotEmpty()) {
                item { Text("Brukt", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 16.dp)) }
                items(d.brukt.sortedByDescending { it.dato }.take(8), key = { "u-${it.id}" }) { u ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("${u.navn}: −${u.pris} ${u.type.tekst.lowercase()} · ${datoTekst(u.dato, idag)}", style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
                        TextButton(onClick = { Lager.angreBruk(ctx, u.id) }, modifier = Modifier.semantics { contentDescription = "Angre ${u.navn}" }) { Text("Angre") }
                    }
                }
            }
        }
    }
}

@Composable
private fun SaldoKort(tittel: String, poeng: String, under: String, modifier: Modifier) {
    Surface(shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.tertiaryContainer, modifier = modifier) {
        Column(Modifier.padding(16.dp)) {
            Text(tittel, style = MaterialTheme.typography.labelMedium)
            Text("$poeng", style = MaterialTheme.typography.headlineMedium)
            Text(under, style = MaterialTheme.typography.bodySmall)
        }
    }
}

/** Ny eller rediger belønning: navn, pris og hvilken type poeng den koster. Står som et kort øverst i lista (tekstfelt i en dialog fikk Compose til å gå i løkke). */
@Composable
private fun BelonningSkjema(eksisterende: Belonning?, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    // Ikke rememberSaveable: skjemaet ligger i en LazyColumn, og neste «Ny belønning» ville fått teksten fra den forrige.
    val start = remember { eksisterende ?: Belonning(navn = "", pris = 1) } // samme id ved dobbelttrykk på Lagre
    var navn by remember { mutableStateOf(eksisterende?.navn ?: "") }
    var pris by remember { mutableStateOf(eksisterende?.pris?.toString() ?: "") }
    var type by remember { mutableStateOf(eksisterende?.type ?: PoengType.DAG) }
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceVariant, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(if (eksisterende == null) "Ny belønning" else "Rediger belønning", style = MaterialTheme.typography.titleMedium)
            OutlinedTextField(
                navn, { navn = it }, label = { Text("Navn (f.eks. Pusling, Sushi)") }, singleLine = true,
                modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            )
            OutlinedTextField(
                pris, { pris = it.filter(Char::isDigit).take(5) }, label = { Text("Pris i poeng") }, singleLine = true,
                modifier = Modifier.fillMaxWidth(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                PoengType.entries.forEach { t ->
                    FilterChip(selected = type == t, onClick = { type = t }, label = { Text(t.tekst) })
                }
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
                if (eksisterende != null) TextButton(onClick = { Lager.slettBelonning(ctx, eksisterende.id); onLukk() }) { Text("Slett") }
                TextButton(onClick = onLukk) { Text("Avbryt") }
                TextButton(
                    enabled = navn.isNotBlank() && (pris.toIntOrNull() ?: 0) > 0,
                    onClick = {
                        Lager.lagreBelonning(ctx, start.copy(navn = navn.trim(), pris = pris.toInt(), type = type))
                        onLukk()
                    },
                ) { Text("Lagre") }
            }
        }
    }
}
