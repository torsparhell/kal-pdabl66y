@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.vaner

import no.sparhell.felles.*
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.KeyboardArrowUp
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.foundation.clickable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.draw.clip
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.zIndex
import java.time.LocalDate

/** Knappen som flytter en vane eller oppgave til en annen blokk den dagen. [naa] er null for oppgaver som ennå ikke
 *  ligger i en blokk. Oppgaver får også valgene for å utsette (Elisabeth 12.12.2026). */
@Composable
fun FlyttKnapp(navn: String, naa: Blokk?, onUtsett: ((LocalDate?) -> Unit)? = null, onVelg: (Blokk) -> Unit) {
    var meny by remember { mutableStateOf(false) }
    var velgDag by remember { mutableStateOf(false) }
    Box {
        IconButton(onClick = { meny = true }, modifier = Modifier.size(48.dp)) {
            Icon(Icons.Filled.MoreVert, contentDescription = "Flytt $navn til en annen del av dagen")
        }
        DropdownMenu(expanded = meny, onDismissRequest = { meny = false }) {
            Blokk.entries.filter { it != naa }.forEach { b ->
                DropdownMenuItem(text = { Text("Flytt til ${b.tekst.lowercase()}") }, onClick = { meny = false; onVelg(b) })
            }
            if (onUtsett != null) {
                HorizontalDivider()
                DropdownMenuItem(text = { Text("Utsett til i morgen") }, onClick = { meny = false; onUtsett(null) })
                DropdownMenuItem(text = { Text("Utsett til en annen dag") }, onClick = { meny = false; velgDag = true })
            }
        }
    }
    if (velgDag && onUtsett != null) {
        val start = LocalDate.now().plusDays(1)
        val tilstand = rememberDatePickerState(
            initialSelectedDateMillis = start.atStartOfDay(java.time.ZoneOffset.UTC).toInstant().toEpochMilli(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) =
                    !java.time.Instant.ofEpochMilli(utcTimeMillis).atZone(java.time.ZoneOffset.UTC).toLocalDate().isBefore(start)
            },
        )
        DatePickerDialog(
            onDismissRequest = { velgDag = false },
            confirmButton = {
                TextButton(onClick = {
                    velgDag = false
                    tilstand.selectedDateMillis?.let { ms ->
                        onUtsett(java.time.Instant.ofEpochMilli(ms).atZone(java.time.ZoneOffset.UTC).toLocalDate())
                    }
                }) { Text("Utsett til denne dagen") }
            },
            dismissButton = { TextButton(onClick = { velgDag = false }) { Text("Avbryt") } },
        ) { DatePicker(state = tilstand) }
    }
}

/** Finner blokken et element slippes i: den siste blokkoverskriften som ligger over slippunktet.
 *  Over den første overskriften (i «Å gjøre i dag») gir null. */
fun blokkVedY(overskrifter: Map<Blokk, Float>, y: Float): Blokk? =
    Blokk.entries.filter { b -> overskrifter[b]?.let { it <= y } == true }.maxByOrNull { overskrifter[it] ?: 0f }

/** Hold inne og dra en vane, rutine eller oppgave opp eller ned til en annen del av dagen (Elisabeth 12.12.2026). */
@Composable
fun Modifier.draTilBlokk(overskrifter: Map<Blokk, Float>, onSlipp: (Blokk) -> Unit): Modifier {
    var forskyv by remember { mutableStateOf(0f) }
    var topp by remember { mutableStateOf(0f) }
    var drar by remember { mutableStateOf(false) }
    val sisteOverskrifter by rememberUpdatedState(overskrifter)
    val sisteSlipp by rememberUpdatedState(onSlipp)
    return this
        .onGloballyPositioned { if (!drar) topp = it.positionInRoot().y + it.size.height / 2f }
        .zIndex(if (drar) 1f else 0f)
        .graphicsLayer { translationY = forskyv; if (drar) { scaleX = 1.03f; scaleY = 1.03f; alpha = 0.9f } }
        .pointerInput(Unit) {
            detectDragGesturesAfterLongPress(
                onDragStart = { drar = true; forskyv = 0f },
                onDrag = { endring, mengde -> endring.consume(); forskyv += mengde.y },
                onDragEnd = {
                    val b = blokkVedY(sisteOverskrifter, topp + forskyv)
                    drar = false; forskyv = 0f
                    if (b != null) sisteSlipp(b)
                },
                onDragCancel = { drar = false; forskyv = 0f },
            )
        }
}

/** Min dag: valgt dag delt i Morgen, Formiddag, Ettermiddag, Kveld og Natt, med dagens vaner og planlagte oppgaver og tidssummen i hver blokk. */
@Composable
fun MinDagSkjerm(d: Data, idag: LocalDate, modifier: Modifier, onApne: (String) -> Unit, onOppgave: (String) -> Unit, onBelonninger: () -> Unit = {}, onVelgMaal: () -> Unit = {}, onMaal: () -> Unit = {}) {
    val ctx = LocalContext.current.applicationContext
    var valgt by androidx.compose.runtime.saveable.rememberSaveable(idag) { mutableStateOf(idag) } // huskes ved rotering
    var foldede by remember { mutableStateOf(Innstillinger.foldedeBlokker(ctx)) }
    // Vaner som telles opp (kaffe, vann) hører ikke hjemme i Min dag (Elisabeth 12.12.2026).
    val vaner = d.dagensVaner(valgt).filter { it.type != Type.TELL }
    val oppgaver = d.oppgaverPaa(valgt)
    // Oppgaver uten blokk står øverst til hun flytter dem (Elisabeth 12.12.2026).
    val udelt = oppgaver.filter { d.plassertOppgave(it, valgt) == null && !it.gjort }
    var ferdigeApne by remember { mutableStateOf(Innstillinger.ferdigeApne(ctx)) }
    val ferdigeOppgaver = oppgaver.filter { it.gjort }
    val overskrifter = remember { mutableStateMapOf<Blokk, Float>() }
    // «I morgen» fra en dag som er passert, er i morgen – ikke dagen etter den (22.12.2026).
    fun utsett(o: Oppgave): (LocalDate?) -> Unit = { til -> Lager.utsettOppgave(ctx, o.id, valgt, til ?: maxOf(valgt, idag).plusDays(1)) }
    LazyColumn(
        modifier.fillMaxSize(),
        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 32.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        item {
            Column(Modifier.padding(top = 24.dp, start = 4.dp, bottom = 4.dp, end = 104.dp)) {
                Text(valgt.format(DagFormat).stor(), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text("Min dag", style = MaterialTheme.typography.headlineMedium)
            }
        }
        item { PoengKort(d, idag, onBelonninger) }
        item(key = "maalrad") { MaalRad(d, valgt, onVelgMaal, onMaal) }
        item {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = { valgt = valgt.minusDays(1) }) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowLeft, contentDescription = "Forrige dag") }
                Text(
                    if (valgt == idag) "I dag" else datoTekst(valgt, idag).stor(),
                    style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                )
                if (valgt != idag) TextButton(onClick = { valgt = idag }) { Text("Til i dag") }
                IconButton(onClick = { valgt = valgt.plusDays(1) }) { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = "Neste dag") }
            }
        }
        if (udelt.isNotEmpty()) {
            item(key = "udelt-h") {
                Text(
                    if (valgt == idag) "Å gjøre i dag" else "Å gjøre denne dagen",
                    style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.padding(top = 12.dp, start = 4.dp).heightIn(min = 32.dp),
                )
            }
            items(udelt, key = { "u-${it.id}" }) { opp ->
                Row(
                    Modifier.draTilBlokk(overskrifter) { Lager.flyttTilBlokk(ctx, valgt, "o:${opp.id}", it) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) { OppgaveRad(opp, onRediger = { onOppgave(opp.id) }, minDag = true) }
                    FlyttKnapp(opp.tittel, null, onUtsett = utsett(opp)) { Lager.flyttTilBlokk(ctx, valgt, "o:${opp.id}", it) }
                }
            }
        }
        Blokk.entries.forEach { b ->
            val v = vaner.filter { d.blokkVane(it, valgt) == b }
            val o = oppgaver.filter { o -> (d.plassertOppgave(o, valgt) ?: if (o.gjort) d.blokkOppgave(o, valgt) else null) == b }
            val sum = v.sumMinutter() + o.sumOf { it.estimat }
            val oAktive = o.filter { !it.gjort }
            val folded = b.name in foldede
            // Rutiner med sine vaner samlet, vaner utenfor rutiner, og oppgaver. Det som er ferdig minimeres nederst.
            val rutiner = d.rutinerSortert.filter { r -> d.blokkRutine(r, valgt) == b }
                .map { r -> r to d.vanerI(r).filter { it in v } }.filter { it.second.isNotEmpty() }
            val iRutine = rutiner.flatMap { it.second.map { x -> x.id } }.toSet()
            val enkelt = v.filter { it.id !in iRutine }
            fun ferdig(x: Vane) = d.gjort(x, valgt) || d.hoppet(x, valgt)
            val rutinerAktive = rutiner.filter { (_, g) -> !g.all { ferdig(it) } }
            val rutinerFerdige = rutiner.filter { (_, g) -> g.all { ferdig(it) } }
            val enkeltAktive = enkelt.filterNot { ferdig(it) }
            val enkeltFerdige = enkelt.filter { ferdig(it) }
            val igjen = rutinerAktive.sumOf { (_, g) -> g.count { !ferdig(it) } } + enkeltAktive.size
            item(key = "h-$b") {
                Row(
                    Modifier.fillMaxWidth().onGloballyPositioned { overskrifter[b] = it.positionInRoot().y }
                        .padding(top = 12.dp).clip(RoundedCornerShape(12.dp))
                        .clickable(onClickLabel = if (folded) "Vis ${b.tekst.lowercase()}" else "Skjul ${b.tekst.lowercase()}") {
                            foldede = if (folded) foldede - b.name else foldede + b.name
                            Innstillinger.settFoldedeBlokker(ctx, foldede)
                        }
                        .heightIn(min = 44.dp).padding(horizontal = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text("${b.tekst} · ${b.tidsrom}", style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f))
                    if (folded && igjen > 0) Text("$igjen igjen  ", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Text("Sum: ${varighetTekst(sum)}", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Icon(
                        if (folded) Icons.Filled.KeyboardArrowDown else Icons.Filled.KeyboardArrowUp,
                        contentDescription = if (folded) "Foldet sammen" else "Åpen",
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
            if (folded) return@forEach
            if (v.isEmpty() && oAktive.isEmpty()) item(key = "t-$b") {
                Text("Ingenting her", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.outline, modifier = Modifier.padding(start = 4.dp, bottom = 4.dp))
            }
            rutinerAktive.forEach { (r, g) ->
                item(key = "rg-$b-${r.id}") {
                    Box(Modifier.draTilBlokk(overskrifter) { if (it != b) Lager.flyttTilBlokk(ctx, valgt, "r:${r.id}", it) }) {
                        RutineGruppe(d, r, g, valgt, b, ctx, onApne)
                    }
                }
            }
            items(enkeltAktive, key = { "v-$b-${it.id}" }) { vane ->
                Row(
                    Modifier.draTilBlokk(overskrifter) { if (it != b) Lager.flyttTilBlokk(ctx, valgt, "v:${vane.id}", it) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) { VaneRad(d, vane, valgt, langtrykkMeny = false) { onApne(vane.id) } }
                    FlyttKnapp(vane.navn, b) { Lager.flyttTilBlokk(ctx, valgt, "v:${vane.id}", it) }
                }
            }
            items(oAktive, key = { "o-$b-${it.id}" }) { opp ->
                Row(
                    Modifier.draTilBlokk(overskrifter) { if (it != b) Lager.flyttTilBlokk(ctx, valgt, "o:${opp.id}", it) },
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) { OppgaveRad(opp, onRediger = { onOppgave(opp.id) }, minDag = true) }
                    FlyttKnapp(opp.tittel, b, onUtsett = if (opp.gjort) null else utsett(opp)) { Lager.flyttTilBlokk(ctx, valgt, "o:${opp.id}", it) }
                }
            }
            rutinerFerdige.forEach { (r, g) ->
                item(key = "rf-$b-${r.id}") { FerdigRutine(d, r, g, valgt, b, ctx, onApne) }
            }
            items(enkeltFerdige, key = { "f-$b-${it.id}" }) { vane ->
                FerdigLinje(vane.navn, if (d.hoppet(vane, valgt)) "Hoppet over" else "Ferdig") { onApne(vane.id) }
            }
        }
        if (ferdigeOppgaver.isNotEmpty()) {
            item(key = "ferdige-h") { FerdigeOverskrift(ferdigeOppgaver.size, apne = ferdigeApne) { ferdigeApne = it; Innstillinger.settFerdigeApne(ctx, it) } }
            if (ferdigeApne) items(ferdigeOppgaver, key = { "fo-${it.id}" }) { opp -> OppgaveRad(opp, onRediger = { onOppgave(opp.id) }, minDag = true) }
        }
        item(key = "andre-maal") { AndreMaal(d, valgt) }
        if (vaner.isEmpty() && oppgaver.isEmpty()) item {
            Text(
                "Ingen vaner eller oppgaver denne dagen. Planlegg en oppgave på denne dagen under Oppgaver, så dukker den opp her.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 12.dp),
            )
        }
    }
}

/** En liten, dempet linje for noe som er ferdig, så det som gjenstår står øverst. */
@Composable
fun FerdigLinje(navn: String, status: String, innrykk: Int = 0, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(start = innrykk.dp).clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick)
            .heightIn(min = 44.dp).padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Filled.Check, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(12.dp))
        Text(navn, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f), maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
        Text(status, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.outline)
    }
}

/** En rutine med vanene sine samlet. Flytt-knappen flytter hele rutinen. Ferdige vaner minimeres nederst i gruppen. */
@Composable
fun RutineGruppe(d: Data, r: Rutine, g: List<Vane>, dato: LocalDate, b: Blokk, ctx: android.content.Context, onApne: (String) -> Unit) {
    val tellende = g.filter { d.telles(it, dato) }
    val ferdig = tellende.count { d.gjort(it, dato) }
    Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth().padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                "${r.navn} · ${r.tid.format(java.time.format.DateTimeFormatter.ofPattern("HH:mm"))}" +
                    igjenTekst(g.sumMinutter(), tellende.filter { !d.gjort(it, dato) }),
                style = MaterialTheme.typography.titleSmall, modifier = Modifier.weight(1f),
            )
            if (tellende.isNotEmpty()) Text("$ferdig av ${tellende.size}", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            FlyttKnapp(r.navn, b) { Lager.flyttTilBlokk(ctx, dato, "r:${r.id}", it) }
        }
        val (klare, ferdige) = g.partition { !(d.gjort(it, dato) || d.hoppet(it, dato)) }
        klare.forEach { v -> Box(Modifier.padding(start = 12.dp, end = 48.dp)) { VaneRad(d, v, dato, langtrykkMeny = false) { onApne(v.id) } } }
        ferdige.forEach { v -> FerdigLinje(v.navn, if (d.hoppet(v, dato)) "Hoppet over" else "Ferdig", innrykk = 12) { onApne(v.id) } }
    }
}

/** En rutine der alt er gjort: én liten linje. Trykk for å se vanene. */
@Composable
fun FerdigRutine(d: Data, r: Rutine, g: List<Vane>, dato: LocalDate, b: Blokk, ctx: android.content.Context, onApne: (String) -> Unit) {
    var apen by remember { mutableStateOf(false) }
    if (apen) RutineGruppe(d, r, g, dato, b, ctx, onApne)
    else FerdigLinje(r.navn, "Ferdig · ${g.size} vaner") { apen = true }
}
