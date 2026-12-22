@file:OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)

package no.sparhell.mat

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import no.sparhell.felles.KiVenter
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.visAngre
import java.time.LocalDate

/** De tre måtene å logge på: Bilde, Skriv og Skann. Brukes både på I dag og på en tidligere dag i Kalender. */
@Composable
fun LoggKnapper(dato: LocalDate?, onTolk: () -> Unit, onSkann: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    var skriv by remember { mutableStateOf(false) }
    val bilde = rememberBildeValg(onNeiKamera = { visAngre("Kameraet er ikke tilgjengelig. Du kan velge et bilde eller skrive.", null) }) { b ->
        if (b == null) visAngre("Bildet kunne ikke leses", null) else { Tolker.start(ctx, null, b, dato); onTolk() }
    }
    val skann = rememberMedKamera(onNei = onSkann, onOk = onSkann)   // uten kamera kan tallene skrives inn
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        StorKnapp("Bilde", Icons.Outlined.PhotoCamera, Modifier.weight(1f), p.aksent, p.paAksent, bilde.kamera)
        StorKnapp("Skriv", Icons.Outlined.Edit, Modifier.weight(1f), p.kort2, p.tekst) { skriv = true }
        StorKnapp("Skann", Icons.Outlined.QrCodeScanner, Modifier.weight(1f), p.kort2, p.tekst, skann)
    }
    TextButton(onClick = bilde.galleri, contentPadding = PaddingValues(horizontal = 4.dp)) {
        Icon(Icons.Outlined.PhotoLibrary, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Velg et bilde fra galleriet")
    }
    if (skriv) SkrivArk(onLukk = { skriv = false }) { t -> skriv = false; Tolker.start(ctx, t, null, dato); onTolk() }
}

@Composable
private fun StorKnapp(tekst: String, ikon: ImageVector, modifier: Modifier, bunn: Color, paa: Color, onClick: () -> Unit) =
    Surface(onClick = onClick, shape = RoundedCornerShape(18.dp), color = bunn, contentColor = paa, modifier = modifier) {
        Column(Modifier.padding(vertical = 14.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Icon(ikon, null, Modifier.size(26.dp)); Text(tekst, style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(top = 4.dp))
        }
    }

@Composable
fun SkrivArk(onLukk: () -> Unit, onLogg: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    var tekst by remember { mutableStateOf(Kladd.les(ctx)) }
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().imePadding().padding(horizontal = 20.dp).padding(bottom = 24.dp)) {
            Text("Hva spiste du?", style = MaterialTheme.typography.titleLarge)
            OutlinedTextField(tekst, { tekst = it; Kladd.lagre(ctx, it) }, label = { Text("Skriv det slik du ville sagt det") },
                placeholder = { Text("to skiver med ost og et glass melk") }, minLines = 2,
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences), modifier = Modifier.fillMaxWidth().padding(top = 12.dp))
            Button(enabled = tekst.isNotBlank(), onClick = { onLogg(tekst.trim()) }, modifier = Modifier.fillMaxWidth().padding(top = 12.dp).height(50.dp)) { Text("Logg maten") }
        }
    }
}

@Composable
fun IDagSkjerm(d: Data, idag: LocalDate, modifier: Modifier = Modifier, onInnstillinger: () -> Unit, onNaering: () -> Unit, onTolk: () -> Unit, onSkann: () -> Unit, onMaltid: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val drikke by Kilder.drikke.collectAsStateWithLifecycle()
    val tolker by Tolker.tilstand.collectAsStateWithLifecycle()
    Column(modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp).padding(bottom = 24.dp)) {
        Row(Modifier.fillMaxWidth().padding(top = 16.dp, bottom = 10.dp), verticalAlignment = Alignment.CenterVertically) {
            Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                Text("Mat", style = MaterialTheme.typography.headlineMedium)
                if (no.sparhell.felles.LocalPynt.current) no.sparhell.felles.FlaggermusFlokk(listOf(22, 15), Modifier.padding(start = 8.dp))
            }
            no.sparhell.felles.ClaudeKnapp("I dag")
            IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
        }
        no.sparhell.felles.NyttBoble()
        LoggKnapper(null, onTolk, onSkann)
        TolkerKort(tolker, onTolk)

        val vises = d.inn.vises()
        if (vises.isNotEmpty()) Gruppe(Modifier.padding(top = 4.dp).clickable(onClickLabel = "Næring og mål", onClick = onNaering)) {
            NaeringRad(vises, { d.sum(idag, it) }, strek = true, modifier = Modifier.padding(14.dp))
        }

        val ofte = remember(d.maltider, idag) { d.ofte(idag) }
        if (ofte.isNotEmpty()) {
            Overskrift("Spiser du ofte")
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ofte.forEach { (m, _) -> AssistChip(onClick = { Handling.igjen(ctx, m) }, label = { Text(m.tittel) }, leadingIcon = { Icon(Icons.Outlined.Add, null, Modifier.size(18.dp)) }) }
            }
        }

        Overskrift("I dag")
        MaltidListe(d, idag, "Ingenting logget ennå. Ta et bilde, skriv eller skann når det passer deg.", onMaltid)

        if (drikke.isNotEmpty()) Gruppe(Modifier.padding(top = 10.dp)) {
            val x = drikke[idag]
            val tekst = listOfNotNull(x?.vannMl?.let { "${tall(it / 1000.0)} l vann" }, x?.kaffe?.let { if (it == 1) "1 kopp kaffe" else "$it kopper kaffe" }).joinToString(" · ")
            ListItem(leadingContent = { Icon(Icons.Outlined.WaterDrop, null, tint = LocalPalett.current.aksent2) },
                headlineContent = { Text(tekst.ifBlank { "Vann og kaffe" }) }, supportingContent = { Text("Hentes fra Vaner") },
                colors = ListItemDefaults.colors(containerColor = Color.Transparent))
        }
    }
}

/** Når hun har gått videre mens Claude jobber, eller noe stoppet: et rolig kort på I dag. */
@Composable
private fun TolkerKort(t: Tolker.Tilstand, onTolk: () -> Unit) {
    if (t !is Tolker.Tilstand.Venter && t !is Tolker.Tilstand.Feilet) return
    Gruppe(Modifier.padding(bottom = 10.dp).clickable(onClick = onTolk)) {
        Row(Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
            if (t is Tolker.Tilstand.Venter) { KiVenter(Modifier.size(26.dp)); Spacer(Modifier.width(12.dp)); Text("Claude kjenner igjen maten. Den lagres av seg selv.") }
            else { Icon(Icons.Outlined.CloudOff, null); Spacer(Modifier.width(12.dp)); Text("Et måltid venter på deg. Trykk for å prøve igjen.") }
        }
    }
}

@Composable
fun MaltidListe(d: Data, dag: LocalDate, tom: String, onMaltid: (String) -> Unit) {
    val liste = d.paDag(dag)
    val forste = d.inn.vises().firstOrNull()?.naering
    Gruppe {
        if (liste.isEmpty()) Text(tom, Modifier.fillMaxWidth().padding(18.dp), textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant)
        liste.forEachIndexed { i, m ->
            if (i > 0) HorizontalDivider(Modifier.padding(horizontal = 16.dp), color = LocalPalett.current.linje)
            ListItem(
                headlineContent = { Text(m.tittel) },
                supportingContent = { Text(listOfNotNull(m.tid.atZone(Klokke.sone).format(Kl), forste?.let { "${tall(m.sum(it))} ${it.enhet}${if (it == Naering.KCAL) "" else " " + it.tekst.lowercase()}" }).joinToString(" · ")) },
                trailingContent = { Icon(Icons.Outlined.ChevronRight, null) },
                modifier = Modifier.clickable { onMaltid(m.id) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent),
            )
        }
    }
}
