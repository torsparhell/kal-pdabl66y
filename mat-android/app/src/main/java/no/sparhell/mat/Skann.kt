@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.mat

import android.Manifest
import android.content.pm.PackageManager
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.PhotoCamera
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.google.zxing.BarcodeFormat
import com.google.zxing.BinaryBitmap
import com.google.zxing.DecodeHintType
import com.google.zxing.MultiFormatReader
import com.google.zxing.PlanarYUVLuminanceSource
import com.google.zxing.common.HybridBinarizer
import kotlinx.coroutines.launch
import no.sparhell.felles.Feillogg
import no.sparhell.felles.KiVenter
import java.time.LocalDate
import java.util.concurrent.Executors

/** Leser strekkoden på telefonen med ZXing. Ingenting sendes før tallene er lest. */
object Strekkode {
    private val hint = mapOf(DecodeHintType.POSSIBLE_FORMATS to listOf(BarcodeFormat.EAN_13, BarcodeFormat.EAN_8, BarcodeFormat.UPC_A), DecodeHintType.TRY_HARDER to true)

    /** Siste siffer er et kontrollsiffer. */
    fun gyldig(ean: String): Boolean {
        if (!Regex("\\d{8}|\\d{12,14}").matches(ean)) return false
        val s = ean.map { it.digitToInt() }
        val sum = s.dropLast(1).reversed().mapIndexed { i, d -> d * if (i % 2 == 0) 3 else 1 }.sum()
        return (10 - sum % 10) % 10 == s.last()
    }

    /** [y] er lysstyrken i bildet, rad for rad. Kameraet leverer bildet på siden, så begge retninger prøves. */
    fun les(y: ByteArray, bredde: Int, hoyde: Int): String? = prov(y, bredde, hoyde) ?: prov(ByteArray(bredde * hoyde).also { ut ->
        for (r in 0 until hoyde) for (k in 0 until bredde) ut[k * hoyde + (hoyde - 1 - r)] = y[r * bredde + k]
    }, hoyde, bredde)

    private fun prov(y: ByteArray, b: Int, h: Int): String? = runCatching {
        MultiFormatReader().decode(BinaryBitmap(HybridBinarizer(PlanarYUVLuminanceSource(y, b, h, 0, 0, b, h, false))), hint).text
    }.getOrNull()?.takeIf { gyldig(it) }

    fun les(bilde: ImageProxy): String? {
        val p = bilde.planes[0]; val b = bilde.width; val h = bilde.height
        val ut = ByteArray(b * h); val rad = ByteArray(p.rowStride)
        for (r in 0 until h) {
            p.buffer.position(r * p.rowStride); val n = minOf(p.rowStride, p.buffer.remaining())
            p.buffer.get(rad, 0, n); System.arraycopy(rad, 0, ut, r * b, minOf(b, n))
        }
        return les(ut, b, h)
    }
}

private sealed interface SkannTilstand {
    data object Leter : SkannTilstand
    data class Slaropp(val ean: String) : SkannTilstand
    data class Ukjent(val ean: String, val navn: String?) : SkannTilstand
    data object LeserEtikett : SkannTilstand
    data class Feilet(val melding: String, val ean: String) : SkannTilstand
}

@Composable
fun SkannSkjerm(dato: LocalDate?, onTilbake: () -> Unit, onLagret: (String) -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var t by remember { mutableStateOf<SkannTilstand>(SkannTilstand.Leter) }
    // Husket også om kameraet får systemet til å lukke appen mens næringstabellen fotograferes.
    var sisteEan by rememberSaveable { mutableStateOf("") }
    var sisteNavn by rememberSaveable { mutableStateOf<String?>(null) }
    fun lagre(v: Vare) = onLagret(Handling.nytt(ctx, v.navn, listOf(v), dato = dato))
    fun slaaOpp(ean: String) {
        if (t is SkannTilstand.Slaropp) return
        t = SkannTilstand.Slaropp(ean); sisteEan = ean
        scope.launch {
            t = try {
                val o = MatKlient.ean(ctx, ean)
                o.vare?.let { lagre(it); return@launch }
                sisteNavn = o.navn; SkannTilstand.Ukjent(ean, o.navn)
            } catch (e: MatKlient.Feil) {
                if (e.kode >= 500) Feillogg.logg(ctx, "Skann", "Strekkodeoppslag: HTTP ${e.kode}")
                SkannTilstand.Feilet(e.message ?: "", ean)
            }
        }
    }
    val etikett = rememberBildeValg(onNeiKamera = { t = SkannTilstand.Feilet("Kameraet er ikke tilgjengelig.", sisteEan) }) { b ->
        if (b == null) { t = SkannTilstand.Feilet("Bildet kunne ikke leses. Prøv igjen.", sisteEan); return@rememberBildeValg }
        t = SkannTilstand.LeserEtikett
        scope.launch {
            t = try {
                MatKlient.etikett(ctx, b, sisteEan, sisteNavn).vare?.let { lagre(it); return@launch }
                SkannTilstand.Ukjent(sisteEan, sisteNavn)
            } catch (e: MatKlient.Feil) { SkannTilstand.Feilet(e.message ?: "", sisteEan) }
        }
    }
    val harKamera = ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    Scaffold(containerColor = Color.Transparent, topBar = { Topp("Skann strekkoden", onTilbake) }) { innrykk ->
        Column(Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            when (val x = t) {
                SkannTilstand.Leter -> {
                    if (harKamera) Kamera(Modifier.fillMaxWidth().height(320.dp)) { slaaOpp(it) }
                    Text(if (harKamera) "Hold strekkoden inni bildet" else "Kameraet er av for Mat. Skriv tallene under strekkoden i stedet.",
                        textAlign = TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 12.dp))
                    var tall by rememberSaveable { mutableStateOf("") }
                    OutlinedTextField(tall, { n -> tall = n.filter { it.isDigit() }.take(14) }, label = { Text("Tallene under strekkoden") }, singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number), modifier = Modifier.fillMaxWidth().padding(top = 16.dp))
                    if (tall.length >= 8) {
                        val ok = Strekkode.gyldig(tall)
                        Button(enabled = ok, onClick = { slaaOpp(tall) }, modifier = Modifier.fillMaxWidth().padding(top = 8.dp)) { Text("Finn varen") }
                        if (!ok && tall.length in listOf(8, 12, 13, 14)) Text("Ett av tallene ser ut til å være et annet.", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
                is SkannTilstand.Slaropp, SkannTilstand.LeserEtikett -> {
                    KiVenter(Modifier.padding(top = 60.dp).size(64.dp))
                    Text(if (x is SkannTilstand.Slaropp) "Finner varen" else "Leser næringstabellen", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(top = 16.dp))
                }
                is SkannTilstand.Ukjent -> {
                    Text(x.navn ?: "Denne varen er ny for appen", style = MaterialTheme.typography.titleLarge, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 32.dp))
                    Text("Ta et bilde av næringstabellen på pakken, så husker appen varen til neste gang.", textAlign = TextAlign.Center, modifier = Modifier.padding(vertical = 14.dp))
                    Button(onClick = etikett.kamera, modifier = Modifier.fillMaxWidth().height(52.dp)) { Icon(Icons.Outlined.PhotoCamera, null); Spacer(Modifier.width(8.dp)); Text("Ta bilde av tabellen") }
                    TextButton(onClick = etikett.galleri) { Text("Velg et bilde fra galleriet") }
                    TextButton(onClick = { t = SkannTilstand.Leter }) { Text("Skann en annen vare") }
                }
                is SkannTilstand.Feilet -> {
                    Text(x.melding, textAlign = TextAlign.Center, modifier = Modifier.padding(top = 40.dp, bottom = 16.dp))
                    Button(onClick = { if (sisteNavn != null || x.ean.isBlank()) t = SkannTilstand.Ukjent(x.ean, sisteNavn) else slaaOpp(x.ean) }) { Text("Prøv igjen") }
                    TextButton(onClick = { sisteNavn = null; t = SkannTilstand.Leter }) { Text("Skann på nytt") }
                }
            }
        }
    }
}

@Composable
private fun Kamera(modifier: Modifier, onFunnet: (String) -> Unit) {
    val ctx = LocalContext.current
    val eier = LocalLifecycleOwner.current
    val funnet by rememberUpdatedState(onFunnet)
    val visning = remember { PreviewView(ctx).apply { implementationMode = PreviewView.ImplementationMode.COMPATIBLE } }
    DisposableEffect(eier) {
        val traad = Executors.newSingleThreadExecutor()
        val framtid = ProcessCameraProvider.getInstance(ctx)
        var stoppet = false
        framtid.addListener({
            if (!stoppet) runCatching {
                val analyse = ImageAnalysis.Builder().setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build()
                analyse.setAnalyzer(traad) { bilde -> val kode = bilde.use { Strekkode.les(it) }; if (kode != null) visning.post { if (!stoppet) funnet(kode) } }
                framtid.get().unbindAll()
                framtid.get().bindToLifecycle(eier, CameraSelector.DEFAULT_BACK_CAMERA, Preview.Builder().build().also { it.surfaceProvider = visning.surfaceProvider }, analyse)
            }.onFailure { Feillogg.logg(ctx, "Skann.kamera", it.javaClass.simpleName) }
        }, ContextCompat.getMainExecutor(ctx))
        onDispose { stoppet = true; runCatching { if (framtid.isDone) framtid.get().unbindAll() }; traad.shutdown() }
    }
    Box(modifier.clip(RoundedCornerShape(18.dp)), contentAlignment = Alignment.Center) {
        AndroidView({ visning }, Modifier.fillMaxSize())
        Box(Modifier.fillMaxWidth(0.8f).height(120.dp).border(3.dp, MaterialTheme.colorScheme.tertiary, RoundedCornerShape(14.dp)))
    }
}
