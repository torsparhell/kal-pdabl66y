@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.e4

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.listSaver
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset

/** Arket som er åpent nedenfra. Samme ark for nytt og endring. */
sealed interface Ark {
    data object NyPost : Ark
    data class EndrePost(val id: String) : Ark
    data class NyKategori(val slag: Slag, val navn: String = "") : Ark
    data class EndreKategori(val id: String) : Ark
    data class NyKonto(val type: KontoType) : Ark
    data class EndreKonto(val id: String) : Ark
}

/** Arket huskes ved rotering og når appen kommer tilbake. */
val ArkLagring = listSaver<Ark?, String>(
    save = { a -> when (a) { null -> listOf("-"); Ark.NyPost -> listOf("np"); is Ark.EndrePost -> listOf("p", a.id); is Ark.NyKategori -> listOf("nk", a.slag.name, a.navn); is Ark.EndreKategori -> listOf("k", a.id); is Ark.NyKonto -> listOf("nko", a.type.name); is Ark.EndreKonto -> listOf("ko", a.id) } },
    restore = { l -> when (l[0]) { "np" -> Ark.NyPost; "p" -> Ark.EndrePost(l[1]); "nk" -> Ark.NyKategori(Slag.valueOf(l[1]), l[2]); "k" -> Ark.EndreKategori(l[1]); "nko" -> Ark.NyKonto(KontoType.valueOf(l[1])); "ko" -> Ark.EndreKonto(l[1]); else -> null } },
)

@Composable
fun VisArk(ark: Ark?, d: Data, idag: LocalDate, onLukk: () -> Unit) {
    when (ark) {
        null -> Unit
        Ark.NyPost -> NyPostArk(d, idag, onLukk)
        is Ark.EndrePost -> d.poster.firstOrNull { it.id == ark.id && !it.slettet }?.let { EndrePostArk(d, it, idag, onLukk) }
        is Ark.NyKategori -> NyKategoriArk(ark, onLukk)
        is Ark.EndreKategori -> d.kategori(ark.id)?.let { EndreKategoriArk(it, onLukk) }
        is Ark.NyKonto -> NyKontoArk(ark, onLukk)
        is Ark.EndreKonto -> d.kontoer.firstOrNull { it.id == ark.id && !it.slettet }?.let { EndreKontoArk(it, onLukk) }
    }
}

@Composable
fun Ramme(tittel: String, onLukk: () -> Unit, innhold: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(tittel, style = MaterialTheme.typography.titleLarge)
            innhold()
        }
    }

@Composable
fun BelopFelt(verdi: String, etikett: String, merke: String, feil: Boolean, onEndre: (String) -> Unit) = OutlinedTextField(
    verdi, onEndre, label = { Text(etikett) }, suffix = { Text("kr") }, singleLine = true, isError = feil,
    supportingText = if (feil) ({ Text("Skriv et beløp, for eksempel 250 eller 99,50") }) else null,
    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.fillMaxWidth().testTag(merke),
)

@Composable
private fun SlagValg(slag: Slag, onVelg: (Slag) -> Unit) = Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
    FilterChip(selected = slag == Slag.UTGIFT, onClick = { onVelg(Slag.UTGIFT) }, label = { Text("Utgift") })
    FilterChip(selected = slag == Slag.INNTEKT, onClick = { onVelg(Slag.INNTEKT) }, label = { Text("Inntekt") })
}

/** Feltene i et beløp. De samme når hun legger inn og når hun endrer. */
@Composable
private fun PostFelter(d: Data, slag: Slag, belop: String, kategoriId: String, dato: LocalDate, notat: String, idag: LocalDate, feil: Boolean,
                       onSlag: (Slag) -> Unit, onBelop: (String) -> Unit, onKategori: (String) -> Unit, onDato: (LocalDate) -> Unit, onNotat: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var nyKategori by rememberSaveable { mutableStateOf<String?>(null) }
    var velgDato by rememberSaveable { mutableStateOf(false) }
    SlagValg(slag) { if (it != slag) { nyKategori = null; onSlag(it) } }
    BelopFelt(belop, "Beløp", "belop", feil, onBelop)
    Text("Kategori", style = MaterialTheme.typography.labelLarge)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        d.aktive(slag).forEach { k -> FilterChip(selected = k.id == kategoriId, onClick = { onKategori(if (k.id == kategoriId) "" else k.id) }, label = { Text(k.navn) }) }
        d.forslag(slag).forEach { k ->
            FilterChip(selected = k.id == kategoriId, onClick = { onKategori(if (k.id == kategoriId) "" else k.id) }, label = { Text(k.navn) }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(16.dp)) })
        }
        FilterChip(selected = nyKategori != null, onClick = { nyKategori = if (nyKategori == null) "" else null }, label = { Text("Egen kategori") })
    }
    nyKategori?.let { navn ->
        OutlinedTextField(navn, { nyKategori = it }, label = { Text("Navn på kategorien") }, singleLine = true, keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
            trailingIcon = { TextButton(enabled = navn.isNotBlank(), onClick = { onKategori(Handling.nyKategori(ctx, navn, slag)); nyKategori = null }) { Text("Legg til") } },
            modifier = Modifier.fillMaxWidth().testTag("egen-kategori"))
    }
    Text("Dato", style = MaterialTheme.typography.labelLarge)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterChip(selected = dato == idag, onClick = { onDato(idag) }, label = { Text("I dag") })
        FilterChip(selected = dato == idag.minusDays(1), onClick = { onDato(idag.minusDays(1)) }, label = { Text("I går") })
        val annen = dato != idag && dato != idag.minusDays(1)
        FilterChip(selected = annen, onClick = { velgDato = true }, label = { Text(if (annen) dagNavn(dato, idag) else "Annen dag") }, leadingIcon = { Icon(Icons.Outlined.CalendarMonth, null, Modifier.size(16.dp)) })
    }
    OutlinedTextField(notat, onNotat, label = { Text("Notat (valgfritt)") }, keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth().testTag("notat"))
    if (velgDato) {
        val valg = rememberDatePickerState(initialSelectedDateMillis = dato.atStartOfDay(ZoneOffset.UTC).toInstant().toEpochMilli())
        DatePickerDialog(onDismissRequest = { velgDato = false }, dismissButton = { TextButton(onClick = { velgDato = false }) { Text("Avbryt") } },
            confirmButton = { TextButton(onClick = { valg.selectedDateMillis?.let { onDato(Instant.ofEpochMilli(it).atZone(ZoneOffset.UTC).toLocalDate()) }; velgDato = false }) { Text("Velg datoen") } }) {
            DatePicker(valg, showModeToggle = false)
        }
    }
}

@Composable
private fun NyPostArk(d: Data, idag: LocalDate, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val k by Handling.kladd.collectAsStateWithLifecycle()
    val belop = lesBelop(k.belop); val dato = k.dato ?: idag
    fun endre(f: (Kladd) -> Kladd) { Handling.kladd.value = f(Handling.kladd.value) }
    // Trykker hun to ganger fort, kommer det andre trykket før arket er borte. Det skal ikke bli to beløp av det.
    var lagret by remember { mutableStateOf(false) }
    Ramme("Nytt beløp", onLukk) {
        PostFelter(d, k.slag, k.belop, k.kategoriId, dato, k.notat, idag, k.belop.isNotBlank() && belop == null,
            { s -> endre { it.copy(slag = s, kategoriId = "") } }, { b -> endre { it.copy(belop = b) } }, { i -> endre { it.copy(kategoriId = i) } },
            { x -> endre { it.copy(dato = x) } }, { n -> endre { it.copy(notat = n) } })
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { Handling.kladd.value = Kladd(); onLukk() }) { Text("Avbryt") }
            Spacer(Modifier.weight(1f))
            Button(enabled = belop != null, onClick = {
                if (!lagret) belop?.let { lagret = true; Handling.nyPost(ctx, k.slag, it, k.kategoriId, dato, k.notat); Handling.kladd.value = Kladd(); onLukk() }
            }) { Text("Lagre beløpet") }
        }
    }
}

/** Alt lagres mens hun endrer. Et beløp som ikke kan leses, lagres ikke: da står det gamle. */
@Composable
private fun EndrePostArk(d: Data, p: Post, idag: LocalDate, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var belop by rememberSaveable(p.id) { mutableStateOf(feltBelop(p.belop)) }
    var notat by rememberSaveable(p.id) { mutableStateOf(p.notat) }
    fun endre(f: (Post) -> Post) = Handling.endrePost(ctx, p.id, f)
    Ramme("Endre beløpet", onLukk) {
        PostFelter(d, p.slag, belop, p.kategoriId, p.dato, notat, idag, lesBelop(belop) == null,
            { s -> endre { it.copy(slag = s, kategoriId = "") } }, { b -> belop = b; lesBelop(b)?.let { ore -> endre { it.copy(belop = ore) } } },
            { i -> endre { it.copy(kategoriId = i) } }, { x -> endre { it.copy(dato = x) } }, { n -> notat = n; endre { it.copy(notat = n) } })
        SlettOgFerdig("Slett beløpet", { Handling.slettPost(ctx, p.id); onLukk() }, onLukk)
    }
}

@Composable
fun SlettOgFerdig(slett: String, onSlett: () -> Unit, onFerdig: () -> Unit) = Row(Modifier.fillMaxWidth()) {
    TextButton(onClick = onSlett) { Icon(Icons.Outlined.Delete, null, Modifier.size(18.dp)); Spacer(Modifier.width(4.dp)); Text(slett) }
    Spacer(Modifier.weight(1f))
    Button(onClick = onFerdig) { Text("Ferdig") }
}

@Composable
fun NavnFelt(navn: String, onEndre: (String) -> Unit) = OutlinedTextField(navn, onEndre, label = { Text("Navn") }, singleLine = true,
    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth().testTag("navn"))

@Composable
private fun NyKategoriArk(a: Ark.NyKategori, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var navn by rememberSaveable(a) { mutableStateOf(a.navn) }
    var ramme by rememberSaveable(a) { mutableStateOf("") }
    val feil = ramme.isNotBlank() && lesBelop(ramme) == null
    Ramme(if (a.slag == Slag.UTGIFT) "Ny kategori for utgifter" else "Ny kategori for inntekter", onLukk) {
        NavnFelt(navn) { navn = it }
        if (a.slag == Slag.UTGIFT) BelopFelt(ramme, "Ramme per måned (valgfritt)", "ramme", feil) { ramme = it }
        Row(Modifier.fillMaxWidth()) {
            TextButton(onClick = onLukk) { Text("Avbryt") }
            Spacer(Modifier.weight(1f))
            Button(enabled = navn.isNotBlank() && !feil, onClick = { Handling.nyKategori(ctx, navn, a.slag, lesBelop(ramme) ?: 0); onLukk() }) { Text("Lagre kategorien") }
        }
    }
}

@Composable
private fun EndreKategoriArk(k: Kategori, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var navn by rememberSaveable(k.id) { mutableStateOf(k.navn) }
    var ramme by rememberSaveable(k.id) { mutableStateOf(feltBelop(k.ramme)) }
    Ramme("Endre kategorien", onLukk) {
        NavnFelt(navn) { n -> navn = n; if (n.isNotBlank()) Handling.endreKategori(ctx, k.id) { it.copy(navn = n.trim()) } }
        // Tomt felt = ingen ramme. Kan det ikke leses, står den gamle rammen.
        if (k.slag == Slag.UTGIFT) BelopFelt(ramme, "Ramme per måned (tom = ingen ramme)", "ramme", ramme.isNotBlank() && lesBelop(ramme) == null) { r ->
            ramme = r
            (if (r.isBlank()) 0L else lesBelop(r))?.let { ore -> Handling.endreKategori(ctx, k.id) { it.copy(ramme = ore) } }
        }
        SlettOgFerdig("Fjern kategorien", { Handling.slettKategori(ctx, k); onLukk() }, onLukk)
    }
}
