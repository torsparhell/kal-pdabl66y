package no.sparhell.felles

import android.content.Context
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.*
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CloudOff
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * Feillogg (gk 21.12.2026): tekniske feil lagres i app_feil så Claude finner dem. ALDRI hennes data her –
 * bare hvor det feilet og feilkoden (Elisabeths data er hellige).
 */
object Feillogg {
    fun logg(ctx: Context, sted: String, melding: String) {
        val versjon = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull()
        val body = JSONObject().put("app", AppInfo.nokkel).put("plattform", "android").put("sted", sted.take(200))
            .put("melding", melding.take(1000)).put("versjon", versjon ?: "")
        Konto.scope.launch { http("POST", "/rest/v1/app_feil", body.toString(), ekstra = mapOf("Prefer" to "return=minimal")) }
    }
}

/** Banneret øverst: hvilken tjeneste som feilet, feilkoden og «Prøv igjen» (Tors regel for feilmeldinger, 13.12.2026). */
data class Feilmelding(val tjeneste: String, val kode: String, val tekst: String, val provIgjen: (() -> Unit)?, val id: Long = System.nanoTime())

object FeilBanner {
    val naa = MutableStateFlow<Feilmelding?>(null)

    /** Viser banneret og lagrer feilen i app_feil. */
    fun vis(ctx: Context, tjeneste: String, kode: String, tekst: String, sted: String, provIgjen: (() -> Unit)? = null) {
        naa.value = Feilmelding(tjeneste, kode, tekst, provIgjen)
        Feillogg.logg(ctx, sted, "$tjeneste: $tekst ($kode)")
    }
    fun lukk() { naa.value = null }
}

/** Legg denne øverst i hver app (over skjermene). Glir inn ovenfra og blir stående til den lukkes eller «Prøv igjen» trykkes. */
@Composable
fun FeilBannerVisning(modifier: Modifier = Modifier) {
    val f by FeilBanner.naa.collectAsStateWithLifecycle()
    AnimatedVisibility(
        visible = f != null, modifier = modifier,
        enter = slideInVertically { -it } + fadeIn(), exit = slideOutVertically { -it } + fadeOut(),
    ) {
        val m = f ?: return@AnimatedVisibility
        Surface(
            color = MaterialTheme.colorScheme.tertiaryContainer, contentColor = MaterialTheme.colorScheme.onTertiaryContainer,
            shape = RoundedCornerShape(16.dp), shadowElevation = 4.dp,
            modifier = Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 12.dp, vertical = 6.dp),
        ) {
            Row(Modifier.padding(start = 14.dp, top = 10.dp, bottom = 10.dp, end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.CloudOff, null, Modifier.size(20.dp))
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text("${m.tjeneste} svarer ikke", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    Text(m.tekst, style = MaterialTheme.typography.bodyMedium)
                    Text("Feilkode ${m.kode}", style = MaterialTheme.typography.labelSmall)
                }
                m.provIgjen?.let { p -> TextButton(onClick = { FeilBanner.lukk(); p() }) { Text("Prøv igjen") } }
                IconButton(onClick = { FeilBanner.lukk() }) { Icon(Icons.Filled.Close, "Lukk feilmeldingen") }
            }
        }
    }
}

/**
 * Logg ut (skisse 1, valg A, Tor 21.12.2026): venter ingenting, logges hun ut med en gang. Venter noe på å bli
 * lagret i kontoen, kommer en valgboks uten tittel: «Logg ut når de er sendt» / «Logg ut og kast N endringer» / Avbryt.
 * Bruk denne i stedet for å kalle Konto.loggUt direkte fra en knapp.
 */
@Composable
fun rememberLoggUt(): () -> Unit = rememberLoggUtValg(
    antall = { c -> Konto.id(c)?.let { AppInfo.antallUlagret(c, it) } ?: 0 },
    send = { c -> AppInfo.sendNaa(c) },
    loggUt = { c -> Konto.loggUt(c) },
)

/** Samme valg for apper som har sin egen Konto (75 Hard, Løft, Vaner): de gir antall, sending og utlogging selv. */
@Composable
fun rememberLoggUtValg(antall: (Context) -> Int, send: suspend (Context) -> Boolean, loggUt: (Context) -> Unit): () -> Unit {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var antallNaa by remember { mutableStateOf<Int?>(null) }
    var sender by remember { mutableStateOf(false) }
    antallNaa?.let { n ->
        val kast = when {
            n == 1 -> "Logg ut og kast 1 endring"
            n > 1 -> "Logg ut og kast $n endringer"
            else -> "Logg ut og kast endringene"
        }
        AlertDialog(
            onDismissRequest = { if (!sender) antallNaa = null },
            text = { Text(if (n == 1) "1 endring er ikke sendt til kontoen ennå." else if (n > 1) "$n endringer er ikke sendt til kontoen ennå." else "Noe er ikke sendt til kontoen ennå.") },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    TextButton(enabled = !sender, onClick = {
                        sender = true
                        scope.launch {
                            val ok = send(ctx)
                            sender = false; antallNaa = null
                            if (ok) loggUt(ctx)
                            else FeilBanner.vis(ctx, "Kontoen", "ikke sendt", "Endringene ligger trygt på telefonen. Du er fortsatt logget inn – prøv igjen når du er på nett.", "LoggUt.sendNaa")
                        }
                    }) {
                        if (sender) { KiVenter(Modifier.size(18.dp)); Spacer(Modifier.width(8.dp)) }
                        Text("Logg ut når de er sendt")
                    }
                    TextButton(enabled = !sender, onClick = { antallNaa = null; loggUt(ctx) }) { Text(kast) }
                    TextButton(enabled = !sender, onClick = { antallNaa = null }) { Text("Avbryt") }
                }
            },
        )
    }
    return {
        val n = antall(ctx)
        if (n == 0) loggUt(ctx) else antallNaa = n
    }
}

/**
 * KI-venting som er gøy (Tors regel): en ring i appens farger som snurrer og puster, med en stjerne i midten.
 * Bruk [KiFerdig] når svaret er kommet.
 */
@Composable
fun KiVenter(modifier: Modifier = Modifier.size(28.dp)) {
    val t = rememberInfiniteTransition(label = "ki")
    val vinkel by t.animateFloat(0f, 360f, infiniteRepeatable(tween(1100, easing = LinearEasing)), label = "vinkel")
    val pust by t.animateFloat(0.85f, 1.1f, infiniteRepeatable(tween(700, easing = FastOutSlowInEasing), RepeatMode.Reverse), label = "pust")
    val a = MaterialTheme.colorScheme.primary
    val b = MaterialTheme.colorScheme.tertiary
    Box(modifier, contentAlignment = Alignment.Center) {
        Canvas(Modifier.matchParentSize().rotate(vinkel)) {
            drawArc(Brush.sweepGradient(listOf(a.copy(alpha = 0f), b, a)), 0f, 300f, false,
                style = Stroke(width = size.minDimension * 0.12f, cap = StrokeCap.Round))
        }
        Icon(Icons.Filled.AutoAwesome, null, Modifier.fillMaxSize(0.5f).scale(pust), tint = a)
    }
}

/** Liten sprett-animasjon på stjernen når Claude har svart. */
@Composable
fun KiFerdig(modifier: Modifier = Modifier.size(18.dp)) {
    val s = remember { Animatable(0.3f) }
    LaunchedEffect(Unit) {
        s.animateTo(1.35f, tween(220, easing = FastOutSlowInEasing))
        s.animateTo(1f, spring(dampingRatio = Spring.DampingRatioMediumBouncy))
    }
    Icon(Icons.Filled.AutoAwesome, null, modifier.scale(s.value), tint = MaterialTheme.colorScheme.primary)
}
