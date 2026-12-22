@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.hard75

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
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
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.stateDescription
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import java.io.File
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FlaggermusFlokk
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.LocalPynt
import no.sparhell.felles.PyntFigur
import no.sparhell.felles.visAngre
import no.sparhell.felles.Figur
import no.sparhell.felles.Tema
import no.sparhell.felles.hjerte
import no.sparhell.felles.Konto

/** Dagens bilde: lagres bare på telefonen (appens private mappe), komprimert. Aldri i skyen. */
object Bilder {
    private fun mappe(ctx: Context) = File(ctx.filesDir, "bilder").apply { mkdirs() }
    fun fil(ctx: Context, dato: LocalDate): File = File(mappe(ctx), "${Konto.id(ctx) ?: "ukjent"}-$dato.jpg")
    fun finnes(ctx: Context, dato: LocalDate) = fil(ctx, dato).exists()

    fun kameraUri(ctx: Context): Uri {
        val f = File(ctx.cacheDir, "kamera").apply { mkdirs() }.let { File(it, "bilde.jpg") }
        return FileProvider.getUriForFile(ctx, "${ctx.packageName}.filer", f)
    }

    /**
     * Leser bildet, skalerer det ned til høyst 1280 px og lagrer det som JPEG. Gir sann når det gikk.
     * Leses med inSampleSize (aldri hele 50 MP i minnet) og dreies etter kameraets EXIF, så stående bilder står (gk 21.12.2026).
     */
    fun lagre(ctx: Context, fra: Uri, dato: LocalDate): Boolean = runCatching {
        val maks = 1280
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        ctx.contentResolver.openInputStream(fra)?.use { BitmapFactory.decodeStream(it, null, o) } ?: return false
        var s = 1; while (maxOf(o.outWidth, o.outHeight) / (s * 2) >= maks) s *= 2
        val original = ctx.contentResolver.openInputStream(fra)?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = s }) } ?: return false
        val grader = ctx.contentResolver.openInputStream(fra)?.use {
            when (android.media.ExifInterface(it).getAttributeInt(android.media.ExifInterface.TAG_ORIENTATION, android.media.ExifInterface.ORIENTATION_NORMAL)) {
                android.media.ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                android.media.ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                android.media.ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        } ?: 0f
        val skala = minOf(1f, maks.toFloat() / maxOf(original.width, original.height))
        val m = android.graphics.Matrix().apply { postScale(skala, skala); postRotate(grader) }
        val liten = if (skala < 1f || grader != 0f) Bitmap.createBitmap(original, 0, 0, original.width, original.height, m, true) else original
        fil(ctx, dato).outputStream().use { liten.compress(Bitmap.CompressFormat.JPEG, 75, it) }
        true
    }.getOrDefault(false)

    /** «Fjern bildet» legger det i en papirkurv, så «Angre» kan legge det tilbake (gk 21.12.2026). */
    private fun kurv(ctx: Context, dato: LocalDate) = File(mappe(ctx), "${Konto.id(ctx) ?: "ukjent"}-$dato.slettet")
    fun tilKurv(ctx: Context, dato: LocalDate) { val f = fil(ctx, dato); if (f.exists()) { kurv(ctx, dato).delete(); f.renameTo(kurv(ctx, dato)) } }
    /** Tømmes når appen starter: da finnes ingen «Angre» lenger, og et fjernet bilde skal ikke ligge igjen på telefonen. */
    fun tomKurv(ctx: Context) { mappe(ctx).listFiles { f -> f.name.endsWith(".slettet") }?.forEach { it.delete() } }
    fun fraKurv(ctx: Context, dato: LocalDate) { val k = kurv(ctx, dato); if (k.exists()) k.renameTo(fil(ctx, dato)) }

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
 * I dag (og en tidligere dag fra Reisen), nytt design (Tor 14.12.2026): stor fremdriftsring med dagnummer,
 * og fliser per oppgave som fylles med aksentfarge når de er gjort. Alt lagres med en gang hun trykker.
 */
@Composable
fun IDagSkjerm(d: Data, dato: LocalDate, idag: LocalDate, modifier: Modifier, visTopp: Boolean = true) {
    val ctx = LocalContext.current.applicationContext
    val r = d.regler
    val dag = d.dag(dato)
    val p = LocalPalett.current
    val pynt = LocalPynt.current
    if (dato == idag) LaunchedEffect(dato) { VanerVann.hent(ctx, dato) }
    // Spørsmål etter lesing («Hvilken bok leste du?») eller trening («Hva trente du?») rett under kortet. Hopp over er alltid mulig.
    // Huskes ved fanebytte og rotering, ellers forsvinner spørsmålet med det hun har skrevet (22.12.2026).
    var spor by rememberSaveable(dato, stateSaver = SporLagring) { mutableStateOf<Spor?>(null) }
    fun lagreSpor(s: Spor, tekst: String) {
        Lager.settDag(ctx, dato) { if (s is Spor.Trening) it.medTrente(s.i, tekst) else it.copy(bok = tekst.trim()) }
        spor = null
    }
    val sporKort: @Composable (Spor) -> Unit = { s ->
        val trening = s is Spor.Trening
        LoggSporsmal(
            tittel = if (trening) "Hva trente du?" else "Hvilken bok leste du?",
            felt = if (trening) "Økt ${(s as Spor.Trening).i + 1}" else "Boktittel",
            start = if (s is Spor.Trening) dag.trente(s.i) else dag.bok,
            forslag = { d.forslag(trening, it) },
            onLagre = { lagreSpor(s, it) }, onHopp = { spor = null },
            nokkel = "$dato-${if (s is Spor.Trening) "okt${s.i}" else "bok"}",
        )
    }
    Column(
        modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        val start = d.start
        if (visTopp) {
            Row(Modifier.padding(end = 130.dp, top = 8.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text("75 Hard", style = MaterialTheme.typography.titleMedium, color = p.aksent)
                if (pynt) {
                    if (p.tegning) FlaggermusFlokk(listOf(30, 22, 26))
                    else { PyntFigur(Figur.FLAGGERMUS, 22.dp); PyntFigur(Figur.SPOKELSE, 18.dp) }
                }
            }
        }
        if (start == null) { StartKort(d, idag); return@Column }
        if (start.isAfter(idag)) {
            val om = ChronoUnit.DAYS.between(idag, start)
            Text(if (om == 1L) "Du starter i morgen" else "Du starter om $om dager", style = MaterialTheme.typography.headlineSmall, color = p.tekst)
            Text("${r.variant} · ${r.dager} dager fra ${datoTekst(start).lowercase()}", color = p.dempet)
            if (p.tegning && pynt) Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                FlaggermusFlokk(listOf(96, 56, 76, 44))
            }
            return@Column
        }
        val nr = minOf(d.dagNr(dato) ?: 1, r.dager)
        val (gjort, alle) = dag.telling(r)
        if (visTopp && d.ferdig(idag)) {
            Surface(shape = RoundedCornerShape(20.dp), color = p.aksent, contentColor = p.paAksent) {
                Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text("Du klarte alle ${r.dager} dagene!", style = MaterialTheme.typography.titleLarge)
                    Text("Start en ny runde i Profil når du vil.", style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(18.dp)) {
            Fremdriftsring(nr.toFloat() / r.dager, nr, pynt)
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text("Dag $nr", style = MaterialTheme.typography.headlineLarge)
                Text("av ${r.dager} · ${r.dager - nr} igjen", style = MaterialTheme.typography.bodyLarge, color = p.dempet)
                Text("$gjort av $alle i dag", style = MaterialTheme.typography.titleSmall, color = if (dag.fullfort(r)) p.aksent else p.tekst)
                AssistChip(onClick = {}, label = { Text(r.variant) })
            }
        }
        val fullfort = dag.fullfort(r)
        val haptikkDag = androidx.compose.ui.platform.LocalHapticFeedback.current
        var forrigeFullfort by remember(dato) { mutableStateOf(fullfort) }
        LaunchedEffect(fullfort) { if (fullfort && !forrigeFullfort) haptikkDag.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress); forrigeFullfort = fullfort }
        androidx.compose.animation.AnimatedVisibility(fullfort, enter = androidx.compose.animation.scaleIn() + androidx.compose.animation.fadeIn(), exit = androidx.compose.animation.fadeOut()) { Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            // Feiring: i søt goth dukker flaggermusa fra app-ikonet opp (Tor 15.12.2026).
            val tema by Fargetema.valgt.collectAsStateWithLifecycle()
            if (tema == Tema.CREEPY_CUTE && pynt) FlaggermusFlokk(listOf(56, 38, 46))
            else if (tema == Tema.SOT_GOTH) Image(painterResource(R.drawable.ikon_flaggermus_forgrunn), "Flaggermus som feirer", Modifier.size(56.dp))
            else if (pynt) PyntFigur(Figur.HJERTE, 18.dp) else Icon(Icons.Filled.CheckCircle, null, tint = p.aksent)
            Text("Dagen er fullført", style = MaterialTheme.typography.titleMedium, color = p.aksent)
        } }

        // Fliser i to kolonner: kosthold, alkohol og øktene.
        val fliser = buildList<@Composable RowScope.() -> Unit> {
            if (r.kosthold) add { Flis("Fulgte kostholdet", r.kostholdNavn.ifBlank { "I dag" }, dag.kosthold, Modifier.weight(1f)) { Lager.settDag(ctx, dato) { it.copy(kosthold = !it.kosthold) } } }
            if (r.alkohol) add { Flis("Ingen alkohol", "Hele dagen", dag.ingenAlkohol, Modifier.weight(1f)) { Lager.settDag(ctx, dato) { it.copy(ingenAlkohol = !it.ingenAlkohol) } } }
            for (i in 0 until r.okter) {
                val ute = r.enUte && i == r.okter - 1
                add {
                    Flis("Økt ${i + 1}", "${r.minutter} min" + if (ute) " · ute" else "", dag.okt(i), Modifier.weight(1f),
                        ikon = if (ute) Icons.Outlined.WbSunny else null) {
                        val blirGjort = !dag.okt(i)
                        Lager.settDag(ctx, dato) { it.medOkt(i, !it.okt(i)) }
                        if (blirGjort) spor = Spor.Trening(i)
                    }
                }
            }
        }
        fliser.chunked(2).forEach { par ->
            Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                par.forEach { it(this) }
                if (par.size == 1) Spacer(Modifier.weight(1f))
            }
        }
        if (r.vannMl > 0) VannKort(dag, r, dato)
        (spor as? Spor.Trening)?.let { sporKort(it) }
        if (r.sider > 0) SiderKort(dag, r, dato) { spor = Spor.Bok }
        if (spor == Spor.Bok) sporKort(Spor.Bok)
        if ((0 until r.okter).any { dag.okt(it) }) TreningKort(dag, r) { spor = Spor.Trening(it) }
        if (r.bilde) BildeKort(dag, dato)
    }
}

/** Stor ring med dagnummeret (eller en søt hodeskalle med sløyfe når pynten er på). */
@Composable
private fun Fremdriftsring(andelMaal: Float, nr: Int, pynt: Boolean) {
    val p = LocalPalett.current
    val andel by androidx.compose.animation.core.animateFloatAsState(andelMaal, androidx.compose.animation.core.tween(500), label = "ring")
    Box(Modifier.size(132.dp), contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize()) {
            val tykk = 12.dp.toPx()
            val inn = tykk / 2
            drawArc(p.kort2, -90f, 360f, false, topLeft = Offset(inn, inn), size = Size(size.width - tykk, size.height - tykk), style = Stroke(tykk))
            drawArc(p.aksent, -90f, 360f * andel.coerceIn(0f, 1f), false, topLeft = Offset(inn, inn),
                size = Size(size.width - tykk, size.height - tykk), style = Stroke(tykk, cap = StrokeCap.Round))
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            if (pynt) PyntFigur(if (p.tegning) Figur.CHIBI_FLAGGERMUS else Figur.SKALLE, 54.dp)
            else Text("$nr", style = MaterialTheme.typography.displayMedium, color = p.tekst)
        }
    }
}

/** En oppgave som en flis: fylles med aksentfarge når den er gjort. Hjerte i stedet for hake når pynten er på. */
@Composable
private fun Flis(
    tittel: String, under: String, gjort: Boolean, modifier: Modifier,
    ikon: androidx.compose.ui.graphics.vector.ImageVector? = null, onTrykk: () -> Unit,
) {
    val p = LocalPalett.current
    val pynt = LocalPynt.current
    val haptikk = androidx.compose.ui.platform.LocalHapticFeedback.current
    // Fargen glir over og flisa spretter litt når den krysses av (gk 21.12.2026).
    val farge by androidx.compose.animation.animateColorAsState(if (gjort) p.aksent else p.kort, label = "flis")
    val innhold by androidx.compose.animation.animateColorAsState(if (gjort) p.paAksent else p.tekst, label = "flisTekst")
    val skala = remember { androidx.compose.animation.core.Animatable(1f) }
    LaunchedEffect(gjort) {
        if (gjort) { skala.animateTo(1.04f, androidx.compose.animation.core.tween(90)); skala.animateTo(1f, androidx.compose.animation.core.spring(dampingRatio = 0.45f)) }
    }
    Surface(
        onClick = { if (!gjort) haptikk.performHapticFeedback(androidx.compose.ui.hapticfeedback.HapticFeedbackType.LongPress); onTrykk() },
        shape = RoundedCornerShape(18.dp),
        color = farge, contentColor = innhold,
        modifier = modifier.graphicsLayer { scaleX = skala.value; scaleY = skala.value }.fillMaxHeight().heightIn(min = 96.dp).semantics { stateDescription = if (gjort) "Gjort" else "Ikke gjort" },
    ) {
        Column(Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                when {
                    gjort && pynt -> Canvas(Modifier.size(22.dp)) { hjerte(Offset(size.width / 2, size.height / 2), size.minDimension / 2, p.paAksent) }
                    gjort -> Icon(Icons.Filled.CheckCircle, null, Modifier.size(22.dp))
                    else -> Icon(Icons.Outlined.Circle, null, Modifier.size(22.dp), tint = p.dempet)
                }
                Spacer(Modifier.weight(1f))
                if (ikon != null) Icon(ikon, "Ute", Modifier.size(20.dp), tint = if (gjort) p.paAksent else p.aksent2)
            }
            Text(tittel, style = MaterialTheme.typography.titleMedium)
            Text(under, style = MaterialTheme.typography.bodySmall, color = if (gjort) p.paAksent else p.dempet)
        }
    }
}

@Composable
private fun VannKort(dag: Dag, r: Regler, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val kobling by VanerVann.kobling.collectAsStateWithLifecycle()
    var egen by rememberSaveable { mutableStateOf("") }
    // Regnes fra det som er lagret nå, ikke det skjermen viste: to raske trykk telles begge, og «Angre» tar bare bort det hun la til.
    fun settVann(regn: (Int) -> Int) {
        var fra = 0; var til = 0
        Lager.settDag(ctx, dato) { fra = it.vannMl; til = regn(fra).coerceAtLeast(0); it.copy(vannMl = til) }
        VanerVann.husk(ctx, dato, fra, til)
        Sky.scope.launch { if (!VanerVann.sendVentende(ctx)) SkySynk.planlegg(ctx) }
    }
    fun leggTil(ml: Int) {
        var foer = 0
        settVann { foer = it; it + ml }
        visAngre("${glassTall(ml)} glass vann lagt til") { VanerVann.senketLokalt(dato); settVann { VanerVann.etterAngre(it, foer, ml) } }
    }
    val ok = dag.vannOk(r)
    Surface(shape = RoundedCornerShape(18.dp), color = if (ok) p.aksent else p.kort, contentColor = if (ok) p.paAksent else p.tekst) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Outlined.WaterDrop, null, tint = if (ok) p.paAksent else p.aksent2)
                Text("Vann", style = MaterialTheme.typography.titleMedium, modifier = Modifier.weight(1f))
                Text("${glassTall(dag.vannMl)} av ${glassTall(r.vannMl)} glass", style = MaterialTheme.typography.titleMedium)
            }
            val vann by androidx.compose.animation.core.animateFloatAsState((dag.vannMl.toFloat() / r.vannMl).coerceIn(0f, 1f), label = "vann")
            LinearProgressIndicator(
                progress = { vann }, modifier = Modifier.fillMaxWidth().height(8.dp),
                color = if (ok) p.paAksent else p.aksent, trackColor = if (ok) p.paAksent.copy(alpha = 0.25f) else p.kort2,
            )
            Text("${literTekst(dag.vannMl / 1000.0)} av ${literTekst(r.vannLiter)} · 1 glass = 2,5 dl", style = MaterialTheme.typography.labelMedium, color = if (ok) p.paAksent else p.dempet)
            if (kobling != null) Text("Synkes med Vaner", style = MaterialTheme.typography.labelMedium, color = if (ok) p.paAksent else p.dempet)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(250 to "+1 glass", 500 to "+2 glass", 1000 to "+4 glass").forEach { (ml, tekst) ->
                    Button(onClick = { leggTil(ml) }, colors = ButtonDefaults.buttonColors(
                        containerColor = if (ok) p.paAksent else p.kort2, contentColor = if (ok) p.aksent else p.tekst,
                    )) { Text(tekst) }
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = egen, onValueChange = { egen = it.filter { c -> c.isDigit() || c == ',' || c == '.' } },
                    label = { Text("Egne glass") }, singleLine = true, modifier = Modifier.weight(1f),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                )
                val ml = egen.replace(',', '.').toDoubleOrNull()?.let { (it * GLASS_ML).toInt() }
                TextButton(enabled = ml != null && ml > 0, onClick = { if (ml != null) { leggTil(ml); egen = "" } }) {
                    Text("Legg til", color = if (ok) p.paAksent else p.aksent)
                }
            }
        }
    }
}

@Composable
private fun SiderKort(dag: Dag, r: Regler, dato: LocalDate, onBok: () -> Unit) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    val ok = dag.siderOk(r)
    // Når sidene når målet (leseoppgaven blir krysset av), spør vi hvilken bok.
    fun sett(endre: (Dag) -> Dag) {
        val ny = endre(dag)
        Lager.settDag(ctx, dato, endre)
        if (!ok && ny.siderOk(r)) onBok()
    }
    Surface(shape = RoundedCornerShape(18.dp), color = if (ok) p.aksent else p.kort, contentColor = if (ok) p.paAksent else p.tekst) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Column(Modifier.weight(1f)) {
                    Text("Sider lest", style = MaterialTheme.typography.titleMedium)
                    Text("${dag.sider} av ${r.sider}", style = MaterialTheme.typography.bodyMedium, color = if (ok) p.paAksent else p.dempet)
                }
                TextButton(onClick = { sett { it.copy(sider = (it.sider - 1).coerceAtLeast(0)) } }) {
                    Text("−1", color = if (ok) p.paAksent else p.tekst)
                }
                TextButton(onClick = { sett { it.copy(sider = it.sider + 1) } }) { Text("+1", color = if (ok) p.paAksent else p.tekst) }
                TextButton(onClick = { sett { it.copy(sider = maxOf(it.sider, r.sider)) } }) {
                    Text("Alle", color = if (ok) p.paAksent else p.aksent)
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(if (dag.bok.isNotBlank()) "Bok: ${dag.bok}" else "Bok: ikke oppgitt", style = MaterialTheme.typography.bodyMedium,
                    color = if (ok) p.paAksent else p.dempet, modifier = Modifier.weight(1f))
                TextButton(onClick = onBok) { Text(if (dag.bok.isNotBlank()) "Endre bok" else "Legg til bok", color = if (ok) p.paAksent else p.aksent) }
            }
        }
    }
}

/** Hva hun trente per økt (vises når minst én økt er gjort). Trykk for å endre. */
@Composable
private fun TreningKort(dag: Dag, r: Regler, onEndre: (Int) -> Unit) {
    val p = LocalPalett.current
    Surface(shape = RoundedCornerShape(18.dp), color = p.kort, contentColor = p.tekst) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text("Treningslogg", style = MaterialTheme.typography.titleMedium)
            for (i in 0 until r.okter) if (dag.okt(i)) Row(verticalAlignment = Alignment.CenterVertically) {
                Text("Økt ${i + 1}: " + dag.trente(i).ifBlank { "ikke oppgitt" }, style = MaterialTheme.typography.bodyMedium,
                    color = if (dag.trente(i).isBlank()) p.dempet else p.tekst, modifier = Modifier.weight(1f))
                TextButton(onClick = { onEndre(i) }) { Text(if (dag.trente(i).isBlank()) "Legg til" else "Endre", color = p.aksent) }
            }
        }
    }
}

sealed interface Spor {
    object Bok : Spor
    data class Trening(val i: Int) : Spor
}

private val SporLagring = androidx.compose.runtime.saveable.Saver<Spor?, String>(
    save = { s -> when (s) { null -> ""; Spor.Bok -> "bok"; is Spor.Trening -> "okt:${s.i}" } },
    restore = { t -> if (t == "bok") Spor.Bok else t.removePrefix("okt:").toIntOrNull()?.let { Spor.Trening(it) } },
)

/** Spørsmål med ett tekstfelt, forslag fra tidligere svar og «Hopp over». Står inne på skjermen, ikke i et eget vindu. */
@Composable
fun LoggSporsmal(tittel: String, felt: String, start: String, forslag: (String) -> List<String>, onLagre: (String) -> Unit, onHopp: () -> Unit, nokkel: String = tittel) {
    val p = LocalPalett.current
    // Egen nøkkel per dag og økt: ellers havnet teksten for økt 1 på økt 2.
    // Huskes ved fanebytte, rotering og appbytte (gk 21.12.2026: autolagring av det hun har skrevet).
    var tekst by rememberSaveable(nokkel, key = "logg-$nokkel") { mutableStateOf(start) }
    Surface(shape = RoundedCornerShape(18.dp), color = p.kort2, contentColor = p.tekst) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(tittel, style = MaterialTheme.typography.titleMedium, color = p.tekst)
            OutlinedTextField(value = tekst, onValueChange = { tekst = it }, label = { Text(felt) }, singleLine = true,
                modifier = Modifier.fillMaxWidth().testTag("loggFelt"))
            forslag(tekst).forEach { f -> AssistChip(onClick = { tekst = f }, label = { Text(f) }) }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(enabled = tekst.isNotBlank(), onClick = { onLagre(tekst) }) { Text("Lagre") }
                TextButton(onClick = onHopp) { Text("Hopp over", color = p.dempet) }
            }
        }
    }
}

@Composable
private fun BildeKort(dag: Dag, dato: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    val p = LocalPalett.current
    var versjon by remember { mutableIntStateOf(0) }
    val bilde by produceState<Bitmap?>(null, dato, versjon, dag.bilde) {
        value = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Bilder.les(ctx, dato) }
    }
    val skjul by no.sparhell.felles.Skjul.aktiv.collectAsStateWithLifecycle()
    fun ferdig(ok: Boolean) {
        if (ok) { Lager.settDag(ctx, dato) { it.copy(bilde = true) }; versjon++ }
    }
    val kamera = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        ferdig(ok && Bilder.lagre(ctx, Bilder.kameraUri(ctx), dato))
    }
    val galleri = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        ferdig(uri != null && Bilder.lagre(ctx, uri, dato))
    }
    Surface(shape = RoundedCornerShape(18.dp), color = if (dag.bilde) p.aksent else p.kort, contentColor = if (dag.bilde) p.paAksent else p.tekst) {
        Column(Modifier.fillMaxWidth().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                val b = bilde
                if (b != null && skjul) Box(Modifier.size(56.dp).clip(RoundedCornerShape(12.dp)).background(p.kort2), contentAlignment = Alignment.Center) {
                    Icon(Icons.Outlined.Lock, "Bildet er skjult", Modifier.size(22.dp), tint = p.dempet)
                }
                else if (b != null) Image(b.asImageBitmap(), "Dagens bilde", contentScale = ContentScale.Crop,
                    modifier = Modifier.size(56.dp).clip(RoundedCornerShape(12.dp)))
                else Icon(Icons.Outlined.CameraAlt, null, Modifier.size(28.dp), tint = if (dag.bilde) p.paAksent else p.aksent2)
                Column(Modifier.weight(1f)) {
                    Text("Dagens bilde", style = MaterialTheme.typography.titleMedium)
                    Text(
                        when { bilde != null -> "Tatt"; dag.bilde -> "Tatt på en annen telefon"; else -> "Ikke tatt ennå" },
                        style = MaterialTheme.typography.bodySmall, color = if (dag.bilde) p.paAksent else p.dempet,
                    )
                }
                if (dag.bilde) IconButton(onClick = {
                    Bilder.tilKurv(ctx, dato); Lager.settDag(ctx, dato) { it.copy(bilde = false) }; versjon++
                    visAngre("Bildet er fjernet") { Bilder.fraKurv(ctx, dato); Lager.settDag(ctx, dato) { it.copy(bilde = true) }; versjon++ }
                }) { Icon(Icons.Outlined.Delete, "Fjern bildet") }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = { runCatching { kamera.launch(Bilder.kameraUri(ctx)) } }, colors = ButtonDefaults.buttonColors(
                    containerColor = if (dag.bilde) p.paAksent else p.aksent, contentColor = if (dag.bilde) p.aksent else p.paAksent,
                )) { Icon(Icons.Outlined.CameraAlt, null, Modifier.size(18.dp)); Spacer(Modifier.width(6.dp)); Text("Ta bilde") }
                TextButton(onClick = { galleri.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }) {
                    Icon(Icons.Outlined.Image, null, Modifier.size(18.dp), tint = if (dag.bilde) p.paAksent else p.aksent)
                    Spacer(Modifier.width(6.dp))
                    Text("Galleri", color = if (dag.bilde) p.paAksent else p.aksent)
                }
            }
        }
    }
}

/** Før første start: velg variant og når hun starter. Reglene kan endres i Profil etterpå. */
@Composable
private fun StartKort(d: Data, idag: LocalDate) {
    val ctx = LocalContext.current.applicationContext
    Text("Klar for 75 dager?", style = MaterialTheme.typography.headlineMedium)
    Text("Velg en variant. Alle reglene kan endres i Profil, også vannmengden.",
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
        if (r.kosthold) add(if (r.kostholdNavn.isBlank()) "Følg kostholdet ditt" else "Følg kostholdet ditt: ${r.kostholdNavn}")
        if (r.alkohol) add("Ingen alkohol")
        if (r.okter > 0) add("${r.okter} ${if (r.okter == 1) "økt" else "økter"} à ${r.minutter} min" + if (r.enUte) ", én ute" else "")
        if (r.vannMl > 0) add("${glassTall(r.vannMl)} glass vann (${literTekst(r.vannLiter)})")
        if (r.sider > 0) add("${r.sider} sider")
        if (r.bilde) add("Et bilde hver dag")
        add(if (r.glipp == Glipp.START_PA_NYTT) "Glipper en dag: start på nytt" else "Glipper en dag: bare fortsett")
    }
    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
        linjer.forEach { Text("• $it", style = MaterialTheme.typography.bodyMedium) }
    }
}
