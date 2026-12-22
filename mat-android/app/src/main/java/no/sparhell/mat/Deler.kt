package no.sparhell.mat

import android.Manifest
import android.content.pm.PackageManager
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import no.sparhell.felles.LocalPalett
import java.time.format.DateTimeFormatter

val Kl: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm")

@Composable
fun Overskrift(tekst: String) = Text(tekst, style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.onSurfaceVariant,
    modifier = Modifier.padding(top = 18.dp, bottom = 6.dp))

@Composable
fun Gruppe(modifier: Modifier = Modifier, innhold: @Composable ColumnScope.() -> Unit) =
    Surface(modifier, shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer) { Column(Modifier.fillMaxWidth(), content = innhold) }

@Composable
fun Bryter(tittel: String, under: String?, pa: Boolean, onEndre: (Boolean) -> Unit) = ListItem(
    headlineContent = { Text(tittel) }, supportingContent = under?.let { { Text(it) } },
    trailingContent = { Switch(checked = pa, onCheckedChange = onEndre) },
    modifier = Modifier.clickable { onEndre(!pa) }, colors = ListItemDefaults.colors(containerColor = Color.Transparent),
)

/**
 * Næringen i et måltid eller en dag: tallet, og en strek bare for det hun har satt et mål på. Streken er den samme rolige
 * fargen uansett om tallet er under eller over målet, og appen sier aldri at det er for mye eller for lite.
 */
@Composable
fun NaeringRad(vises: List<Mal>, sum: (Naering) -> Double, strek: Boolean, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        vises.chunked(4).forEach { rad ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                rad.forEach { m ->
                    val x = sum(m.naering)
                    val tekst = "${tall(x)} ${m.naering.enhet}"
                    Column(Modifier.weight(1f).clearAndSetSemantics { contentDescription = "${m.naering.tekst} $tekst" + (m.tall?.takeIf { strek }?.let { ", mål ${m.retning.tekst.lowercase()} ${tall(it)} ${m.naering.enhet}" } ?: "") },
                        horizontalAlignment = Alignment.CenterHorizontally) {
                        if (strek) Box(Modifier.fillMaxWidth().height(6.dp).clip(RoundedCornerShape(3.dp)).background(if (m.tall != null) MaterialTheme.colorScheme.surfaceContainerHigh else Color.Transparent)) {
                            m.tall?.let { t -> Box(Modifier.fillMaxHeight().fillMaxWidth((x / t).toFloat().coerceIn(0f, 1f)).background(p.aksent2, RoundedCornerShape(3.dp))) }
                        }
                        Text(tekst, style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = if (strek) 4.dp else 0.dp))
                        Text(m.naering.tekst.lowercase(), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
                    }
                }
                repeat(4 - rad.size) { Spacer(Modifier.weight(1f)) }
            }
        }
    }
}

/**
 * Lite ark med ett felt og knappene under. Ark, ikke dialog: en dialog med tekstfelt kan sende Compose i evig løkke (også sett i Vaner 15.12.2026).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FeltArk(onLukk: () -> Unit, lagre: String, kanLagre: Boolean = true, onLagre: () -> Unit, ekstra: @Composable RowScope.() -> Unit = {}, felt: @Composable ColumnScope.() -> Unit) =
    ModalBottomSheet(onDismissRequest = onLukk, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().imePadding().padding(horizontal = 20.dp).padding(bottom = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            felt()
            Row(Modifier.fillMaxWidth().padding(top = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = onLukk) { Text("Avbryt") }; ekstra(); Spacer(Modifier.weight(1f)); Button(enabled = kanLagre, onClick = onLagre) { Text(lagre) }
            }
        }
    }

/** − tall + */
@Composable
fun Teller(tekst: String, hva: String, onMinus: () -> Unit, onPluss: () -> Unit, onTrykk: (() -> Unit)? = null) = Row(verticalAlignment = Alignment.CenterVertically) {
    FilledTonalIconButton(onClick = onMinus) { Icon(Icons.Outlined.Remove, "Mindre $hva") }
    Text(tekst, style = MaterialTheme.typography.titleMedium, textAlign = TextAlign.Center,
        modifier = Modifier.widthIn(min = 72.dp).clip(RoundedCornerShape(8.dp)).then(if (onTrykk != null) Modifier.clickable(onClickLabel = "Skriv tallet", onClick = onTrykk) else Modifier).padding(horizontal = 6.dp, vertical = 10.dp))
    FilledTonalIconButton(onClick = onPluss) { Icon(Icons.Outlined.Add, "Mer $hva") }
}

/** Spør om kameraet første gang det trengs. Sier hun nei, står det en rolig forklaring i [onNei]. */
@Composable
fun rememberMedKamera(onNei: () -> Unit, onOk: () -> Unit): () -> Unit {
    val ctx = LocalContext.current
    val ok by rememberUpdatedState(onOk); val nei by rememberUpdatedState(onNei)
    val spor = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { if (it) ok() else nei() }
    return { if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) ok() else spor.launch(Manifest.permission.CAMERA) }
}

/** Kamera og galleri. [onBilde] får bildet ferdig krympet, null når det ikke kunne leses. */
class BildeValg(val kamera: () -> Unit, val galleri: () -> Unit)

@Composable
fun rememberBildeValg(onNeiKamera: () -> Unit, onBilde: (ByteArray?) -> Unit): BildeValg {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    val ferdig by rememberUpdatedState(onBilde)
    // Husket ved prosessdød: kameraet kan få systemet til å lukke appen imens.
    var uri by rememberSaveable { mutableStateOf<String?>(null) }
    fun les(u: Uri) { scope.launch { ferdig(withContext(Dispatchers.IO) { Bilder.krymp(ctx, u) }) } }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok -> uri?.let { if (ok) les(Uri.parse(it)) } }
    val galleri = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { u -> u?.let(::les) }
    val medKamera = rememberMedKamera(onNeiKamera) {
        val u = Bilder.kameraUri(ctx); uri = u.toString()
        runCatching { kamera.launch(u) }.onFailure { onNeiKamera() }
    }
    return BildeValg(medKamera) { galleri.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
}
