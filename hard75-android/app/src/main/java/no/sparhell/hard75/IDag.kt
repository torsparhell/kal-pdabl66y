@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.hard75

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.CameraAlt
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Image
import androidx.compose.material.icons.outlined.WaterDrop
import androidx.compose.material.icons.outlined.WbSunny
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.io.File
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Dagens bilde: lagres bare på telefonen (appens private mappe), komprimert. Aldri i skyen. */
object Bilder {
    private fun mappe(ctx: Context) = File(ctx.filesDir, "bilder").apply { mkdirs() }
    fun fil(ctx: Context, dato: LocalDate): File = File(mappe(ctx), "${Konto.id(ctx) ?: "ukjent"}-$dato.jpg")
    fun finnes(ctx: Context, dato: LocalDate) = fil(ctx, dato).exists()

    fun kameraUri(ctx: Context): Uri {
        val f = File(ctx.cacheDir, "kamera").apply { mkdirs() }.let { File(it, "bilde.jpg") }
        return FileProvider.getUriForFile(ctx, "${ctx.packageName}.filer", f)
    }

    /** Leser bildet, skalerer det ned til høyst 1280 px og lagrer det som JPEG. Gir sann når det gikk. */
    fun lagre(ctx: Context, fra: Uri, dato: LocalDate): Boolean = runCatching {
        val original = ctx.contentResolver.openInputStream(fra)?.use { BitmapFactory.decodeStream(it) } ?: return false
        val maks = 1280
        val skala = minOf(1f, maks.toFloat() / maxOf(original.width, original.height))
        val liten = if (skala < 1f) Bitmap.createScaledBitmap(original, (original.width * skala).toInt(), (original.height * skala).toInt(), true) else original
        fil(ctx, dato).outputStream().use { liten.compress(Bitmap.CompressFormat.JPEG, 75, it) }
        true
    }.getOrDefault(false)

    fun les(ctx: Context, dato: LocalDate, maks: Int = 600): Bitmap? = runCatching {
        val f = fil(ctx, dato); if (!f.exists()) return null
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(f.path, o)
        var s = 1; while (o.outWidth / (s * 2) >= maks && o.outHeight / (s * 2) >= maks) s *= 2
        BitmapFactory.decodeFile(f.path, BitmapFactory.Options().apply { inSampleSize = s })
    }.getOrNull()

    fun slett(ctx: Context, dato: LocalDate) { fil(ctx, dato).delete() }
}

/**
 * I dag (og en tidligere dag fra Reisen): dag X av N, fremdrift, og dagens oppgaver ut fra reglene hennes.
 * Alt lagres med en gang hun trykker.
 */
@Composable
fun IDagSkjerm(d: Data, dato: LocalDate, idag: LocalDate, modifier: Modifier, visTopp: Boolean = true) {
    val ctx = LocalContext.current.applicationContext
    val r = d.regler
    val dag = d.dag(dato)
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val start = d.start
        if (visTopp) {
            // Plass til Claude-knappen øverst til høyre.
            Text("75 Hard", style = MaterialTheme.typography.titleMedium, color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(end = 130.dp, top = 8.dp))
        }
        if (start == null) { StartKort(d, idag); return@Column }
        if (start.isAfter(idag)) {
            val om = ChronoUnit.DAYS.between(idag, start)
            Text(if (om == 1L) "Du starter i morgen" else "Du starter om $om dager", style = MaterialTheme.typography.headlineSmall)
            Text("${r.variant} · ${r.dager} dager fra ${datoTekst(start).lowercase()}", color = MaterialTheme.colorScheme.onSurfaceVariant)
            return@Column
        }
        val nr = d.dagNr(dato) ?: 1
        if (visTopp && d.ferdig(idag)) {
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.primaryContainer) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Du klarte alle ${r.dager} dagene!", style = MaterialTheme.typography.titleLarge)
                    Text("Start en ny runde i Innstillinger når du vil.", style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Dag ${minOf(nr, r.dager)} av ${r.dager}", style = MaterialTheme.typography.headlineMedium, modifier = Modifier.weight(1f))
            AssistChip(onClick = {}, label = { Text(r.variant) })
        }
        LinearProgressIndicator(progress = { (minOf(nr, r.dager).toFloat() / r.dager).coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth())
        val (gjort, alle) = dag.telling(r)
        Text(
            if (dag.fullfort(r)) "Dagen er fullført" else "$gjort av $alle gjort",
            style = MaterialTheme.typography.titleSmall,
            color = if (dag.fullfort(r)) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
        )

        Kort {
            if (r.kosthold) HakeRad("Fulgte kostholdet", dag.kosthold) { v -> Lager.settDag(ctx, dato) { it.copy(kosthold = v) } }
            if (r.alkohol) HakeRad("Ingen alkohol", dag.ingenAlkohol) { v -> Lager.settDag(ctx, dato) { it.copy(ingenAlkohol = v) } }
            for (i in 0 until r.okter) {
                val ute = r.enUte && i == r.okter - 1
                HakeRad(
                    "Økt ${i + 1} · ${r.minutter} min" + if (ute) " ute" else "", dag.okt(i),
                    ikon = if (ute) Icons.Outlined.WbSunny else null,
                ) { v -> Lager.settDag(ctx, dato) { it.medOkt(i, v) } }
            }
        }
        if (r.vannMl > 0) VannKort(dag, r, dato)
        if (r.sider > 0) SiderKort(dag, r, dato)
        if (r.bilde) BildeKort(dag, dato)
    }
}

@Composable
private fun Kort(innhold: @Composable ColumnScope.() -> Unit) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainerLow) {
        Column(Modifier.fillMaxWidth().padding(vertical = 4.dp), content = innhold)
    }
}

@Composable
private fun HakeRad(tekst: String, gjort: Boolean, ikon: androidx.compose.ui.graphics.vector.ImageVector? = null, onEndre: (Boolean) -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable { onEndre(!gjort) }.padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Icon(
            if (gjort) Icons.Filled.CheckCircle else Icons.Outlined.Circle, if (gjort) "Gjort" else "Ikke gjort",
            tint = if (gjort) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline,
        )
        Text(tekst, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        if (ikon != null) Icon(ikon, "Ute", tint = MaterialTheme.colorScheme.tertiary)
    }
}

@Composable
private fun VannKort(dag: Dag, r: Regler, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    var egen by remember { mutableStateOf("") }
    fun leggTil(ml: Int) {
        val for_ = dag.vannMl
        Lager.settDag(ctx, dato) { it.copy(vannMl = (it.vannMl + ml).coerceAtLeast(0)) }
        visAngre("${literTekst(ml / 1000.0)} vann lagt til") { Lager.settDag(ctx, dato) { it.copy(vannMl = for_) } }
    }
    Kort {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(if (dag.vannOk(r)) Icons.Filled.CheckCircle else Icons.Outlined.WaterDrop, null,
                    tint = if (dag.vannOk(r)) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline)
                Text("Vann", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                Text("${literTekst(dag.vannMl / 1000.0)} av ${literTekst(r.vannLiter)}", style = MaterialTheme.typography.titleMedium)
            }
            LinearProgressIndicator(progress = { (dag.vannMl.toFloat() / r.vannMl).coerceIn(0f, 1f) }, modifier = Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = { leggTil(250) }) { Text("+0,25 l") }
                FilledTonalButton(onClick = { leggTil(500) }) { Text("+0,5 l") }
                FilledTonalButton(onClick = { leggTil(1000) }) { Text("+1 l") }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = egen, onValueChange = { egen = it.filter { c -> c.isDigit() || c == ',' || c == '.' } },
                    label = { Text("Egen mengde i liter") }, singleLine = true, modifier = Modifier.weight(1f),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                )
                val ml = egen.replace(',', '.').toDoubleOrNull()?.let { (it * 1000).toInt() }
                TextButton(enabled = ml != null && ml > 0, onClick = { if (ml != null) { leggTil(ml); egen = "" } }) { Text("Legg til") }
            }
        }
    }
}

@Composable
private fun SiderKort(dag: Dag, r: Regler, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    Kort {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(if (dag.siderOk(r)) Icons.Filled.CheckCircle else Icons.Outlined.Circle, null,
                tint = if (dag.siderOk(r)) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline)
            Column(Modifier.weight(1f)) {
                Text("Sider lest", style = MaterialTheme.typography.bodyLarge)
                Text("${dag.sider} av ${r.sider}", style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            OutlinedButton(onClick = { Lager.settDag(ctx, dato) { it.copy(sider = (it.sider - 1).coerceAtLeast(0)) } }) { Text("−1") }
            FilledTonalButton(onClick = { Lager.settDag(ctx, dato) { it.copy(sider = it.sider + 1) } }) { Text("+1") }
            FilledTonalButton(onClick = { Lager.settDag(ctx, dato) { it.copy(sider = maxOf(it.sider, r.sider)) } }) { Text("Alle") }
        }
    }
}

@Composable
private fun BildeKort(dag: Dag, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    var versjon by remember { mutableIntStateOf(0) }
    val bilde = remember(dato, versjon, dag.bilde) { Bilder.les(ctx, dato) }
    fun ferdig(ok: Boolean) {
        if (ok) { Lager.settDag(ctx, dato) { it.copy(bilde = true) }; versjon++ }
    }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        ferdig(ok && Bilder.lagre(ctx, Bilder.kameraUri(ctx), dato))
    }
    val galleri = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        ferdig(uri != null && Bilder.lagre(ctx, uri, dato))
    }
    Kort {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Icon(if (dag.bilde) Icons.Filled.CheckCircle else Icons.Outlined.CameraAlt, null,
                    tint = if (dag.bilde) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.outline)
                Text("Dagens bilde", style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
            }
            if (bilde != null) Image(
                bilde.asImageBitmap(), "Dagens bilde", contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxWidth().height(220.dp).clip(RoundedCornerShape(12.dp)),
            )
            else if (dag.bilde) Text("Bildet ble tatt på en annen telefon.", style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(onClick = { runCatching { kamera.launch(Bilder.kameraUri(ctx)) } }) {
                    Icon(Icons.Outlined.CameraAlt, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Kamera")
                }
                OutlinedButton(onClick = { galleri.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }) {
                    Icon(Icons.Outlined.Image, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Galleri")
                }
                if (dag.bilde) IconButton(onClick = {
                    Bilder.slett(ctx, dato); Lager.settDag(ctx, dato) { it.copy(bilde = false) }; versjon++
                    visAngre("Bildet er fjernet") { Lager.settDag(ctx, dato) { it.copy(bilde = true) } }
                }) { Icon(Icons.Outlined.Delete, "Fjern bildet") }
            }
        }
    }
}

/** Før første start: velg variant og når hun starter. Reglene kan endres i Innstillinger etterpå. */
@Composable
private fun StartKort(d: Data, idag: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    Text("Klar for 75 dager?", style = MaterialTheme.typography.headlineMedium)
    Text("Velg en variant. Alle reglene kan endres i Innstillinger, også vannmengden.",
        style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Regler.VARIANTER.forEach { v ->
            FilterChip(selected = d.regler.variant == v.variant, onClick = { Lager.settRegler(ctx, v.copy(dager = d.regler.dager)) }, label = { Text(v.variant) })
        }
    }
    RegelSammendrag(d.regler)
    Button(onClick = { Lager.start(ctx, idag) }, modifier = Modifier.fillMaxWidth().height(52.dp)) { Text("Start i dag") }
    OutlinedButton(onClick = { Lager.start(ctx, idag.plusDays(1)) }, modifier = Modifier.fillMaxWidth()) { Text("Start i morgen") }
}

/** Reglene i klartekst, så hun ser hva varianten betyr. */
@Composable
fun RegelSammendrag(r: Regler) {
    val linjer = buildList {
        if (r.kosthold) add("Følg kostholdet ditt")
        if (r.alkohol) add("Ingen alkohol")
        if (r.okter > 0) add("${r.okter} ${if (r.okter == 1) "økt" else "økter"} à ${r.minutter} min" + if (r.enUte) ", én ute" else "")
        if (r.vannMl > 0) add("${literTekst(r.vannLiter)} vann")
        if (r.sider > 0) add("${r.sider} sider")
        if (r.bilde) add("Et bilde hver dag")
        add(if (r.glipp == Glipp.START_PA_NYTT) "Glipper en dag: start på nytt" else "Glipper en dag: bare fortsett")
    }
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        linjer.forEach { Text("• $it", style = MaterialTheme.typography.bodyMedium) }
    }
}
