package no.sparhell.felles

import android.Manifest
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.CloudOff
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material.icons.outlined.Pending
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch

/**
 * En tom app som lå klar, og som hun lastet ned idet hun bestilte den (23.12.2026). Bare apper hun har bestilt selv, og bare til den første utgaven
 * med innhold bytter ut [Startskjerm] og [AppInfo.tomApp]. Samme utseende og stegene som i venneappene.
 */
object TomApp {
    /** «bestilt», «lages», «kontroll», «sendes» eller «klar». [INGEN] = appen er ikke tatt i bruk. Null = vi vet det ikke ennå. */
    val status = MutableStateFlow<String?>(null)
    /** Navnet hun valgte. Under ikonet på telefonen står det først når innholdet kommer. */
    val navn = MutableStateFlow<String?>(null)
    val utenKontakt = MutableStateFlow(false)
    const val INGEN = "ingen"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("tom_app", Context.MODE_PRIVATE)

    /** Det appen visste sist. Navnet brukes også i chatten og varslene. */
    fun last(ctx: Context) {
        status.value = prefs(ctx).getString("status", null)
        navn.value = prefs(ctx).getString("navn", null)?.also { AppInfo.navn = it }
    }

    fun glem(ctx: Context) { prefs(ctx).edit().clear().apply(); status.value = null; navn.value = null; utenKontakt.value = false }

    suspend fun hent(ctx: Context) {
        val id = Konto.id(ctx) ?: return
        val s = nettKall(ctx, "POST", "/rest/v1/rpc/elisabeth_app_status", org.json.JSONObject().put("p_app", AppInfo.nokkel).toString())
        if (Konto.id(ctx) != id) return // logget ut imens
        if (s == null || !s.ok) { utenKontakt.value = true; return }
        utenKontakt.value = false
        val o = s.json()
        val st = o.optString("status").ifBlank { INGEN }
        val n = o.optString("navn").takeIf { it.isNotBlank() && it != "null" }
        prefs(ctx).edit().putString("status", st).putString("navn", n).apply()
        status.value = st; navn.value = n
        if (n != null) AppInfo.navn = n
    }

    /** Steget som pågår nå: 0 = Bestilt … 3 = Klar. Ukjente verdier betyr at den lages: skjermen er rolig også når noe må prøves på nytt. */
    fun steg(status: String): Int = when (status) { "bestilt" -> 0; "kontroll" -> 2; "sendes" -> 3; else -> 1 }
}

/** Hele innholdet i den tomme appen. Aldri noe om hvor lang tid det tar. */
@Composable
fun Startskjerm() {
    val ctx = LocalContext.current.applicationContext
    val status by TomApp.status.collectAsStateWithLifecycle()
    val utenKontakt by TomApp.utenKontakt.collectAsStateWithLifecycle()
    val livslop = LocalLifecycleOwner.current
    LaunchedEffect(livslop) {
        livslop.repeatOnLifecycle(Lifecycle.State.RESUMED) { while (true) { TomApp.hent(ctx); Chat.hentMeldinger(ctx); delay(60_000) } }
    }
    LaunchedEffect(status) { if (status == "klar") Oppdatering.sjekkPlay(ctx) } // gir «Hent oppdateringen» i chatten
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).navigationBarsPadding().padding(horizontal = 24.dp).padding(top = 48.dp, bottom = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        when (val s = status) {
            null -> if (utenKontakt) {
                val scope = rememberCoroutineScope()
                Midt(Icons.Outlined.CloudOff, "Får ikke kontakt", "Sjekk at du er på nett.") { OutlinedButton(onClick = { scope.launch { TomApp.hent(ctx) } }) { Text("Prøv igjen") } }
            } else KiVenter(Modifier.size(48.dp))
            TomApp.INGEN -> Midt(Icons.Filled.AutoAwesome, "Her kommer det en app", "Den er ikke tatt i bruk ennå.")
            "klar" -> Midt(Icons.Filled.CheckCircle, "Appen din er klar", "Hent den i Google Play. Ser du ikke «Oppdater» der, prøv igjen litt senere.") {
                Button(onClick = { Oppdatering.apnePlay(ctx) }, Modifier.heightIn(min = 52.dp)) { Text("Åpne Google Play") }
            }
            else -> Lages(TomApp.steg(s))
        }
    }
}

@Composable
private fun Midt(ikon: ImageVector?, tittel: String, tekst: String, knapp: @Composable () -> Unit = {}) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
        if (ikon == null) KiVenter(Modifier.size(56.dp)) else Icon(ikon, null, Modifier.size(40.dp), tint = MaterialTheme.colorScheme.primary)
        Text(tittel, Modifier.semantics { heading(); liveRegion = LiveRegionMode.Polite }, style = MaterialTheme.typography.headlineSmall, textAlign = TextAlign.Center)
        Text(tekst, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
        knapp()
    }
}

private val STEG = listOf("Bestilt", "Lages", "Kontrolleres", "Klar")

@Composable
private fun Lages(naa: Int) {
    Midt(null, "Appen din lages nå", if (naa == 3) "Den er laget og på vei til Google Play." else "Du trenger ikke å gjøre noe. Den kommer hit når den er klar.")
    Surface(Modifier.padding(top = 24.dp).fillMaxWidth(), shape = RoundedCornerShape(20.dp), color = MaterialTheme.colorScheme.secondaryContainer) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            LinearProgressIndicator(
                progress = { listOf(0.12f, 0.4f, 0.65f, 0.9f)[naa] }, modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)),
                trackColor = MaterialTheme.colorScheme.surface, gapSize = 0.dp, drawStopIndicator = {},
            )
            STEG.forEachIndexed { i, navn ->
                val ferdig = i < naa || i == 0; val her = i == naa && i > 0
                Row(Modifier.semantics(mergeDescendants = true) { stateDescription = if (ferdig) "Ferdig" else if (her) "Pågår" else "Ikke ennå" }, verticalAlignment = Alignment.CenterVertically) {
                    Icon(if (ferdig) Icons.Filled.CheckCircle else if (her) Icons.Outlined.Pending else Icons.Outlined.RadioButtonUnchecked, null, Modifier.size(20.dp),
                        tint = if (ferdig || her) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant)
                    Text(navn, Modifier.padding(start = 12.dp), style = MaterialTheme.typography.bodyLarge, fontWeight = if (her) FontWeight.SemiBold else null)
                }
            }
        }
    }
    Varselknapp()
}

/** Spør om lov til varsler akkurat når det er tydelig hva de er til. Er de avslått, åpner knappen innstillingen for dem. */
@Composable
private fun Varselknapp() {
    val ctx = LocalContext.current.applicationContext
    val valg = ctx.getSharedPreferences("tom_app_varsler", Context.MODE_PRIVATE)
    var paa by remember { mutableStateOf(NotificationManagerCompat.from(ctx).areNotificationsEnabled()) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { paa = NotificationManagerCompat.from(ctx).areNotificationsEnabled() }
    val spor = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ja -> paa = ja }
    // Temaene med tegning har måne og skog akkurat her. Da får teksten og knappen en egen bunn, ellers er de ikke til å lese.
    val bunn = if (LocalPalett.current.tegning) MaterialTheme.colorScheme.surface else Color.Transparent
    if (paa) Surface(Modifier.padding(top = 8.dp), shape = RoundedCornerShape(16.dp), color = bunn) {
        Text("Du får et varsel når den er klar.", Modifier.padding(horizontal = 12.dp, vertical = 8.dp), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, textAlign = TextAlign.Center)
    }
    else OutlinedButton(onClick = {
        if (Build.VERSION.SDK_INT >= 33 && !valg.getBoolean("spurt", false)) { valg.edit().putBoolean("spurt", true).apply(); spor.launch(Manifest.permission.POST_NOTIFICATIONS) }
        else runCatching { ctx.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
    }, Modifier.padding(top = 16.dp).heightIn(min = 48.dp), colors = ButtonDefaults.outlinedButtonColors(containerColor = bunn)) {
        Icon(Icons.Outlined.Notifications, null, Modifier.size(18.dp)); Spacer(Modifier.width(8.dp)); Text("Få varsel når den er klar")
    }
}
