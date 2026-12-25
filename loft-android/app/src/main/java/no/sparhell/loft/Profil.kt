package no.sparhell.loft

import no.sparhell.felles.*
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/** Profil (tidligere Innstillinger): navn, feiring (seks spillmoduser), ukesmål, hviletid, tema, hva er nytt og konto. */
@Composable
fun ProfilFane() {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val f = d.innst.feiring
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val status by Sky.status.collectAsStateWithLifecycle()
    val tema by Fargetema.valgt.collectAsStateWithLifecycle()
    var visNytt by remember { mutableStateOf(false) }
    var navn by remember { mutableStateOf(Navn.hent(ctx)) }
    fun feiring(ny: (Feiring) -> Feiring) = Lager.endreInnst(ctx) { it.copy(feiring = ny(it.feiring)) }

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
        Topp("Profil")
        Column(Modifier.padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Gruppe("Deg") {
                OutlinedTextField(
                    value = navn, onValueChange = { navn = it; Navn.sett(ctx, it.trim()) }, label = { Text("Navnet ditt på Hjem") },
                    singleLine = true, shape = RoundedCornerShape(14.dp), keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Words),
                    modifier = Modifier.fillMaxWidth().padding(12.dp),
                )
            }
            Gruppe("Feiring") {
                Bryter("Rekordfeiring med konfetti", "Lime kort og konfetti når du slår en rekord", f.konfetti) { v -> feiring { it.copy(konfetti = v) } }
                Bryter("Ukerekke", "Uker på rad der du når ukesmålet", f.rekke) { v -> feiring { it.copy(rekke = v) } }
                Bryter("Nivå og XP", "XP for hvert sett og hver rekord", f.xp) { v -> feiring { it.copy(xp = v) } }
                Bryter("Merker", "Merker å samle under Fremgang", f.merker) { v -> feiring { it.copy(merker = v) } }
                Bryter("«Du har løftet en elefant»", "Hva vekta tilsvarer", f.elefant) { v -> feiring { it.copy(elefant = v) } }
                Bryter("Ukesmål-ring", "Ring som fylles med øktene denne uka", f.ring) { v -> feiring { it.copy(ring = v) } }
            }
            Gruppe("Trening") {
                Teller("Ukesmål", "${d.innst.ukesmaal} økter i uka", minus = { Lager.endreInnst(ctx) { it.copy(ukesmaal = (it.ukesmaal - 1).coerceAtLeast(1)) } },
                    pluss = { Lager.endreInnst(ctx) { it.copy(ukesmaal = (it.ukesmaal + 1).coerceAtMost(14)) } })
                Teller("Hviletid", sekTekst(d.innst.hviletid), minus = { Lager.endreInnst(ctx) { it.copy(hviletid = (it.hviletid - 15).coerceAtLeast(0)) } },
                    pluss = { Lager.endreInnst(ctx) { it.copy(hviletid = (it.hviletid + 15).coerceAtMost(600)) } })
            }
            Gruppe("Tema") {
                Tema.entries.forEach { t ->
                    Rad(t.tekst, t.beskrivelse, onClick = { Fargetema.sett(ctx, t) }) {
                        RadioButton(selected = tema == t, onClick = { Fargetema.sett(ctx, t) }, colors = RadioButtonDefaults.colors(selectedColor = p.aksent))
                    }
                }
                val pynt by Fargetema.pynt.collectAsStateWithLifecycle()
                val likt by FellesTema.paa.collectAsStateWithLifecycle()
                Bryter("Samme tema i alle appene", "Bytter du her, følger de andre etter", likt) { FellesTema.sett(ctx, it) }
                Bryter("Pynt (skaller, flaggermus)", "Små tegninger i søt goth og Creepy-cute", pynt) { Fargetema.settPynt(ctx, it) }
            }
            Gruppe("App-ikon") {
                var ikon by remember { mutableStateOf(AppIkon.valgt(ctx)) }
                Row(Modifier.fillMaxWidth().padding(12.dp), horizontalArrangement = Arrangement.SpaceEvenly) {
                    Ikon.entries.forEach { i ->
                        Column(
                            Modifier.clip(RoundedCornerShape(16.dp)).clickable { AppIkon.velg(ctx, i); ikon = i }.padding(6.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Box(
                                Modifier.size(64.dp).clip(RoundedCornerShape(18.dp))
                                    .border(if (ikon == i) 3.dp else 0.dp, if (ikon == i) p.aksent else Color.Transparent, RoundedCornerShape(18.dp))
                                    .background(Color(i.bakgrunn)),
                                contentAlignment = Alignment.Center,
                            ) {
                                Image(painterResource(i.forgrunn), i.tekst, Modifier.fillMaxSize().graphicsLayer(scaleX = 1.35f, scaleY = 1.35f))
                            }
                            Spacer(Modifier.height(6.dp))
                            Text(i.tekst, style = MaterialTheme.typography.labelMedium, color = if (ikon == i) p.tekst else p.dempet)
                        }
                    }
                }
            }
            Gruppe("Appen") {
                Rad("Hva er nytt i Løft", "Versjon ${Oppdatering.versjon(ctx)}", onClick = { visNytt = true }) { Text("Vis", color = p.aksent) }
                var visEtter by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
                Bryter("Vis hva som er nytt etter oppdateringer", null, visEtter) { visEtter = it; Oppdatering.settVisHvaErNytt(ctx, it) }
            }
            Gruppe("Konto") {
                Rad(okt?.epost ?: "Ikke logget inn", status.ifBlank { "Samme konto som i Vaner" }, onClick = null) {
                    // Logg ut (skisse 1, valg A): valgboks bare når noe ikke er sendt til kontoen.
                    val loggUt = rememberLoggUtValg(
                        antall = { c -> Konto.id(c)?.let { if (Sky.harUlagret(c, it)) -1 else 0 } ?: 0 },
                        send = { c -> Sky.push(c) },
                        loggUt = { c -> Konto.loggUt(c) },
                    )
                    TextButton(onClick = loggUt) { Text("Logg ut", color = p.aksent) }
                }
            }
        }
    }
    if (visNytt) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { visNytt = false }
}

@Composable
private fun Gruppe(tittel: String, innhold: @Composable ColumnScope.() -> Unit) {
    val p = LocalPalett.current
    Column {
        Text(tittel, style = MaterialTheme.typography.labelLarge, color = p.dempet, modifier = Modifier.padding(start = 4.dp, bottom = 6.dp))
        Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp)).background(p.kort), content = innhold)
    }
}

@Composable
private fun Rad(tittel: String, under: String?, onClick: (() -> Unit)?, hoyre: @Composable () -> Unit) {
    val p = LocalPalett.current
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text(tittel, style = MaterialTheme.typography.bodyLarge)
            if (under != null) Text(under, style = MaterialTheme.typography.bodySmall, color = p.dempet)
        }
        hoyre()
    }
}

@Composable
private fun Bryter(tittel: String, under: String?, paa: Boolean, onEndre: (Boolean) -> Unit) {
    val p = LocalPalett.current
    Rad(tittel, under, onClick = { onEndre(!paa) }) {
        Switch(
            checked = paa, onCheckedChange = onEndre,
            colors = SwitchDefaults.colors(checkedTrackColor = p.aksent, checkedThumbColor = p.paAksent, uncheckedTrackColor = p.kort2),
        )
    }
}

@Composable
private fun Teller(tittel: String, verdi: String, minus: () -> Unit, pluss: () -> Unit) {
    val p = LocalPalett.current
    Rad(tittel, verdi, onClick = null) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = minus) { Icon(Icons.Filled.Remove, "Mindre $tittel".lowercase(Norsk), tint = p.tekst) }
            IconButton(onClick = pluss) { Icon(Icons.Filled.Add, "Mer $tittel".lowercase(Norsk), tint = p.aksent) }
        }
    }
}
