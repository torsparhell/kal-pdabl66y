@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle

/** Innstillinger: feiring (seks spillmoduser), ukesmål, hviletid, fargetema, hva er nytt og konto. */
@Composable
fun InnstillingerFane() {
    val ctx = LocalContext.current.applicationContext
    val data by Lager.data.collectAsStateWithLifecycle()
    val d = data ?: Lager.last(ctx)
    val f = d.innst.feiring
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val status by Sky.status.collectAsStateWithLifecycle()
    val tema by Fargetema.valgt.collectAsStateWithLifecycle()
    var visNytt by remember { mutableStateOf(false) }
    fun feiring(ny: (Feiring) -> Feiring) = Lager.endreInnst(ctx) { it.copy(feiring = ny(it.feiring)) }

    Scaffold(topBar = { Topp("Innstillinger") }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().verticalScroll(rememberScrollState()).padding(bottom = 32.dp)) {
            Overskrift("Feiring")
            Bryter("Rekordfeiring med konfetti", "Boble og konfetti når du slår en rekord", f.konfetti) { v -> feiring { it.copy(konfetti = v) } }
            Bryter("Ukerekke", "Uker på rad der du når ukesmålet", f.rekke) { v -> feiring { it.copy(rekke = v) } }
            Bryter("Nivå og XP", "XP for hvert sett og hver rekord", f.xp) { v -> feiring { it.copy(xp = v) } }
            Bryter("Merker", "Merker å samle under Fremgang", f.merker) { v -> feiring { it.copy(merker = v) } }
            Bryter("«Du har løftet en elefant»", "Hva vekta denne måneden tilsvarer", f.elefant) { v -> feiring { it.copy(elefant = v) } }
            Bryter("Ukesmål-ring", "Ring som fylles med øktene denne uka", f.ring) { v -> feiring { it.copy(ring = v) } }

            Overskrift("Trening")
            Teller("Ukesmål", "${d.innst.ukesmaal} økter i uka", minus = { Lager.endreInnst(ctx) { it.copy(ukesmaal = (it.ukesmaal - 1).coerceAtLeast(1)) } },
                pluss = { Lager.endreInnst(ctx) { it.copy(ukesmaal = (it.ukesmaal + 1).coerceAtMost(14)) } })
            Teller("Hviletid", sekTekst(d.innst.hviletid), minus = { Lager.endreInnst(ctx) { it.copy(hviletid = (it.hviletid - 15).coerceAtLeast(0)) } },
                pluss = { Lager.endreInnst(ctx) { it.copy(hviletid = (it.hviletid + 15).coerceAtMost(600)) } })

            Overskrift("Utseende")
            Tema.entries.forEach { t ->
                ListItem(
                    headlineContent = { Text(t.tekst) },
                    supportingContent = { Text(t.beskrivelse) },
                    leadingContent = { RadioButton(selected = tema == t, onClick = { Fargetema.sett(ctx, t) }) },
                )
            }

            Overskrift("Appen")
            ListItem(headlineContent = { Text("Hva er nytt i Løft") }, supportingContent = { Text("Versjon ${Oppdatering.versjon(ctx)}") },
                trailingContent = { TextButton(onClick = { visNytt = true }) { Text("Vis") } })
            var visEtter by remember { mutableStateOf(Oppdatering.visHvaErNytt(ctx)) }
            Bryter("Vis hva som er nytt etter oppdateringer", null, visEtter) { visEtter = it; Oppdatering.settVisHvaErNytt(ctx, it) }

            Overskrift("Konto")
            ListItem(
                headlineContent = { Text(okt?.epost ?: "Ikke logget inn") },
                supportingContent = { Text(status.ifBlank { "Samme konto som i Vaner" }) },
                trailingContent = { TextButton(onClick = { Konto.loggUt(ctx) }) { Text("Logg ut") } },
            )
        }
    }
    if (visNytt) HvaErNyttArk(Oppdatering.alleNotater(ctx), visAldri = false) { visNytt = false }
}

@Composable
private fun Overskrift(t: String) =
    Text(t, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(start = 16.dp, top = 20.dp, bottom = 4.dp))

@Composable
private fun Bryter(tittel: String, under: String?, paa: Boolean, onEndre: (Boolean) -> Unit) {
    ListItem(
        headlineContent = { Text(tittel) },
        supportingContent = if (under != null) { { Text(under) } } else null,
        trailingContent = { Switch(checked = paa, onCheckedChange = onEndre) },
        modifier = Modifier.clickable { onEndre(!paa) },
    )
}

@Composable
private fun Teller(tittel: String, verdi: String, minus: () -> Unit, pluss: () -> Unit) {
    ListItem(
        headlineContent = { Text(tittel) },
        supportingContent = { Text(verdi) },
        trailingContent = {
            Row(verticalAlignment = Alignment.CenterVertically) {
                IconButton(onClick = minus) { Icon(Icons.Filled.Remove, "Mindre $tittel".lowercase(Norsk)) }
                IconButton(onClick = pluss) { Icon(Icons.Filled.Add, "Mer $tittel".lowercase(Norsk)) }
            }
        },
    )
}
