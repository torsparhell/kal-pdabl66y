package no.sparhell.hjem

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** «Album til veggen» i Innstillinger: valget, hvor mange bilder som ligger der, og eventuelle feil. */
@Composable
fun VeggValg(hvem: String) {
    val ctx = LocalContext.current
    val s = VeggBilder.status
    var tilgang by remember { mutableStateOf(VeggBilder.tilgang(ctx)) }
    var velger by rememberSaveable { mutableStateOf(false) }
    // Tilgangen kan være endret i telefonens innstillinger mens dialogen sto åpen
    val livslop = LocalLifecycleOwner.current
    LaunchedEffect(livslop) {
        livslop.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) { tilgang = VeggBilder.tilgang(ctx) }
    }
    val spor = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        tilgang = VeggBilder.tilgang(ctx)
        when (tilgang) {
            VeggBilder.Tilgang.ALLE -> {
                if (VeggBilder.status.albumId == null) { velger = true } else { VeggBilder.planlegg(ctx) }
            }
            VeggBilder.Tilgang.UTVALGTE -> {}
            // Avslått for godt: da kommer det ikke noe spørsmål mer, så appens side i innstillingene åpnes
            VeggBilder.Tilgang.INGEN -> if (ctx.aktivitet()?.shouldShowRequestPermissionRationale(VeggBilder.tillatelser()[0]) == false) {
                runCatching { ctx.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", ctx.packageName, null))) }
            }
        }
    }
    val graa = MaterialTheme.colorScheme.onSurfaceVariant
    Text("Veggskjermen", style = MaterialTheme.typography.titleSmall)
    Column(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(role = Role.Button) {
            if (tilgang == VeggBilder.Tilgang.ALLE) velger = true else spor.launch(VeggBilder.tillatelser())
        }.padding(vertical = 4.dp),
    ) {
        Text("Album til veggen", color = MaterialTheme.colorScheme.primary)
        val tekst = when {
            s.albumId == null && s.tommes -> "Tar bildene av veggen"
            s.albumId == null -> "Velg albumet som skal vises"
            else -> "${s.albumNavn}: " + (VeggBilder.framdrift ?: buildString {
                append(if (s.antall == 1) "1 bilde på veggen" else "${s.antall} bilder på veggen")
                if (s.sist > 0) append(", sist ${naar(s.sist)}")
                if (s.iAlbum > 500) append("\nBare de 500 nyeste av ${s.iAlbum} vises")
            })
        }
        Text(tekst, style = MaterialTheme.typography.bodySmall, color = graa)
    }
    when {
        tilgang == VeggBilder.Tilgang.UTVALGTE -> {
            Text("${BuildConfig.NAVN} får bare se utvalgte bilder, så albumet sendes ikke. Velg «Tillat alle».", style = MaterialTheme.typography.bodySmall)
            TextButton(onClick = { spor.launch(VeggBilder.tillatelser()) }) { Text("Gi tilgang til alle bildene") }
        }
        tilgang == VeggBilder.Tilgang.INGEN && s.albumId != null -> {
            Text("${BuildConfig.NAVN} har ikke tilgang til bildene, så albumet sendes ikke.", style = MaterialTheme.typography.bodySmall)
            TextButton(onClick = { spor.launch(VeggBilder.tillatelser()) }) { Text("Gi tilgang til bildene") }
        }
        s.feil != null -> {
            Text("Bilder til veggen (${s.kode}): ${s.feil}", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error)
            TextButton(onClick = { VeggBilder.planlegg(ctx) }) { Text("Prøv igjen") }
        }
    }
    if (velger) AlbumDialog(s.albumId, hvem) { velger = false }
}

@Composable
private fun AlbumDialog(valgt: String?, hvem: String, lukk: () -> Unit) {
    val ctx = LocalContext.current
    var albumer by remember { mutableStateOf<List<VeggBilder.Album>?>(null) }
    var lesefeil by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        try {
            albumer = withContext(Dispatchers.IO) { VeggBilder.albumer(ctx) }
        } catch (e: Exception) {
            lesefeil = true
            Feillogg.logg("vegg.albumer", "Kunne ikke lese albumene (${e.javaClass.simpleName})", null)
        }
    }
    AlertDialog(
        onDismissRequest = lukk,
        confirmButton = { TextButton(onClick = lukk) { Text("Avbryt") } },
        title = { Text("Album til veggen") },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState())) {
                val liste = albumer
                if (lesefeil) Text("Kunne ikke lese albumene. Lukk og prøv igjen.")
                else if (liste == null) Text("Henter albumene")
                else if (liste.isEmpty()) Text("Det ligger ingen album med bilder på telefonen.")
                if (valgt != null) Valg("Ingen: ta bildene av veggen", false) { VeggBilder.taBort(ctx); lukk() }
                liste?.forEach { a ->
                    Valg("${a.navn} (${a.antall})", a.id == valgt) { VeggBilder.velg(ctx, a, hvem); lukk() }
                }
            }
        },
    )
}

@Composable
private fun Valg(tekst: String, valgt: Boolean, velg: () -> Unit) {
    Text(
        if (valgt) "✓  $tekst" else tekst,
        Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = velg).padding(vertical = 14.dp),
        color = if (valgt) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
    )
}

private val KLOKKE = DateTimeFormatter.ofPattern("HH:mm")
private val DATO = DateTimeFormatter.ofPattern("d.M.")

/** «i dag kl. 14:02» eller «25.12. kl. 09:10» */
private fun naar(ms: Long): String {
    val t = Instant.ofEpochMilli(ms).atZone(ZoneId.systemDefault())
    val klokke = t.format(KLOKKE)
    return if (t.toLocalDate() == LocalDate.now()) "i dag kl. $klokke" else "${t.format(DATO)} kl. $klokke"
}
