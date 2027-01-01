@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e4

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

/** Saldo: tomt felt eller 0 er 0 kr. Null når det ikke kan leses. */
fun lesSaldo(tekst: String): Long? = if (tekst.isBlank() || tekst.trim() == "0") 0L else lesBelop(tekst)

/** Alle kontoene, gruppert etter type. Saldoen legger hun inn selv. */
@Composable
fun KontoSkjerm(d: Data, modifier: Modifier, onInnstillinger: () -> Unit, onArk: (Ark) -> Unit) {
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 96.dp)) {
        Topp("Kontoer", onInnstillinger)
        if (d.aktiveKontoer().isEmpty()) Kort(Modifier.padding(top = 8.dp)) {
            Text("Ingen kontoer ennå. Legg til en brukskonto, en sparekonto eller en gjeld, og skriv inn saldoen selv.", Modifier.fillMaxWidth().padding(20.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        KontoType.entries.forEach { t ->
            val liste = d.kontoer(t)
            Lesebakgrunn(Modifier.fillMaxWidth().padding(top = 14.dp, bottom = 6.dp)) {
                Row(Modifier.fillMaxWidth().padding(start = 12.dp), verticalAlignment = androidx.compose.ui.Alignment.CenterVertically) {
                    Text(t.tekst, style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                    TextButton(onClick = { onArk(Ark.NyKonto(t)) }) { Text("Ny ${t.tekst.lowercase()}") }
                }
            }
            if (liste.isNotEmpty()) Kort {
                liste.forEachIndexed { i, k ->
                    if (i > 0) Skille()
                    Row(Modifier.fillMaxWidth().clickable(onClickLabel = "Endre ${k.navn}") { onArk(Ark.EndreKonto(k.id)) }.padding(horizontal = 16.dp, vertical = 14.dp)) {
                        Text(k.navn, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f).padding(end = 12.dp))
                        Text(kr(k.saldo))
                    }
                }
            }
        }
    }
}

/** Én total: brukskonto + sparing − gjeld, med oppdeling per type under. */
@Composable
fun RapportSkjerm(d: Data, modifier: Modifier, onInnstillinger: () -> Unit) {
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 96.dp)) {
        Topp("Rapport", onInnstillinger)
        Kort(Modifier.padding(top = 8.dp)) {
            Column(Modifier.padding(16.dp)) {
                Text("Totalt (beholdning minus gjeld)", color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(kr(d.beholdning()), style = MaterialTheme.typography.headlineMedium)
            }
        }
        LesTekst("Oppdeling", Modifier.padding(top = 14.dp, bottom = 6.dp), MaterialTheme.typography.titleMedium)
        Kort {
            KontoType.entries.forEachIndexed { i, t ->
                if (i > 0) Skille()
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 14.dp)) {
                    Text(t.tekst, Modifier.weight(1f))
                    Text(if (t == KontoType.GJELD && d.kontoSum(t) > 0) "−" + kr(d.kontoSum(t)) else kr(d.kontoSum(t)))
                }
            }
        }
    }
}

@Composable
private fun TypeValg(type: KontoType, onVelg: (KontoType) -> Unit) = Lesebakgrunn(Modifier.fillMaxWidth()) {
    Row(Modifier.padding(8.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        KontoType.entries.forEach { t -> FilterChip(selected = t == type, onClick = { onVelg(t) }, label = { Text(t.tekst) }) }
    }
}

@Composable
fun NyKontoArk(a: Ark.NyKonto, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var navn by rememberSaveable(a) { mutableStateOf("") }
    var type by rememberSaveable(a) { mutableStateOf(a.type) }
    var saldo by rememberSaveable(a) { mutableStateOf("") }
    val feil = saldo.isNotBlank() && lesSaldo(saldo) == null
    Ramme("Ny konto", onLukk) {
        NavnFelt(navn) { navn = it }
        TypeValg(type) { type = it }
        BelopFelt(saldo, if (type == KontoType.GJELD) "Gjeld nå" else "Saldo nå", "saldo", feil) { saldo = it }
        Row(Modifier.fillMaxWidth()) {
            TextButton(onClick = onLukk) { Text("Avbryt") }
            Spacer(Modifier.weight(1f))
            Button(enabled = navn.isNotBlank() && !feil, onClick = { Handling.nyKonto(ctx, navn, type, lesSaldo(saldo) ?: 0); onLukk() }) { Text("Lagre kontoen") }
        }
    }
}

/** Alt lagres mens hun endrer. En saldo som ikke kan leses, lagres ikke. */
@Composable
fun EndreKontoArk(k: Konto, onLukk: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var navn by rememberSaveable(k.id) { mutableStateOf(k.navn) }
    var saldo by rememberSaveable(k.id) { mutableStateOf(feltBelop(k.saldo)) }
    Ramme("Endre kontoen", onLukk) {
        NavnFelt(navn) { n -> navn = n; if (n.isNotBlank()) Handling.endreKonto(ctx, k.id) { it.copy(navn = n.trim()) } }
        TypeValg(k.type) { t -> Handling.endreKonto(ctx, k.id) { it.copy(type = t) } }
        BelopFelt(saldo, if (k.type == KontoType.GJELD) "Gjeld nå" else "Saldo nå", "saldo", lesSaldo(saldo) == null) { s ->
            saldo = s; lesSaldo(s)?.let { ore -> Handling.endreKonto(ctx, k.id) { it.copy(saldo = ore) } }
        }
        SlettOgFerdig("Slett kontoen", { Handling.slettKonto(ctx, k); onLukk() }, onLukk)
    }
}
