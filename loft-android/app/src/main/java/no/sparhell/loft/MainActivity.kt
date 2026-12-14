@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ViewList
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.ViewList
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlin.random.Random

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Krasj.start(applicationContext)
        enableEdgeToEdge()
        Konto.init(applicationContext)
        Lager.last(applicationContext)
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent { LoftTema { LoftApp() } }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("apne_claude", false)) apneClaude.value = true
    }
}

/** Satt når hun trykker på varselet «Claude har svart». */
val apneClaude = MutableStateFlow(false)

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    OKT("Økt", Icons.Filled.FitnessCenter, Icons.Outlined.FitnessCenter),
    OVELSER("Øvelser", Icons.Filled.ViewList, Icons.Outlined.ViewList),
    FREMGANG("Fremgang", Icons.Filled.BarChart, Icons.Outlined.BarChart),
    INNSTILLINGER("Innstillinger", Icons.Filled.Settings, Icons.Outlined.Settings),
}

/** Skjermen som ligger øverst: fanene, en øvelse som redigeres, en ferdig økt, rekordlista eller chatten. */
sealed interface Side {
    data object Hoved : Side
    data class RedigerOvelse(val id: String?) : Side
    data class VisOkt(val id: String) : Side
    data object Rekorder : Side
    data class Chat(val skjerm: String) : Side
}

/** Boblen nederst: rekorder og angre. [angre] gir knappen «Angre». */
data class Boble(val tekst: String, val under: String? = null, val rekord: Boolean = false, val angre: (() -> Unit)? = null, val id: Long = System.nanoTime())

object Bobler {
    val naa = MutableStateFlow<Boble?>(null)
    /** Konfetti over hele skjermen (bare når rekordfeiring er på). */
    val konfetti = MutableStateFlow(0L)
    fun vis(b: Boble) { naa.value = b }
    fun angre(tekst: String, angre: () -> Unit) = vis(Boble(tekst, angre = angre))
}

@Composable
fun LoftApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    val scope = rememberCoroutineScope()
    val varselTillatelse = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.RequestPermission(),
    ) { }
    LaunchedEffect(Unit) {
        val prefs = ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE)
        if (android.os.Build.VERSION.SDK_INT >= 33 && !prefs.getBoolean("spurt", false) &&
            androidx.core.content.ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.POST_NOTIFICATIONS) !=
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            prefs.edit().putBoolean("spurt", true).apply()
            varselTillatelse.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    LaunchedEffect(innlogget.id) {
        Oppdatering.sjekkInstallert(ctx)
        Oppdatering.sjekkPlay(ctx)
        Lager.last(ctx)
        Sky.hent(ctx)
        Sky.hentMeldinger(ctx)
        SvarSjekk.planlegg(ctx)
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { Sky.hent(ctx); Sky.hentMeldinger(ctx) } }

    // Fanen og hvor hun var huskes, også når appen åpnes igjen.
    val prefs = remember { ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE) }
    var fane by rememberSaveable { mutableStateOf(Fane.entries.firstOrNull { it.name == prefs.getString("fane", null) } ?: Fane.OKT) }
    var stabel by remember { mutableStateOf(listOf<Side>(Side.Hoved)) }
    var skjermbilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val side = stabel.last()
    fun til(s: Side) { stabel = stabel + s }
    fun tilbake() { if (stabel.size > 1) stabel = stabel.dropLast(1) }
    val apneChat: (String) -> Unit = { navn ->
        if (aktivitet != null) taSkjermbilde(aktivitet) { b -> skjermbilde = b; til(Side.Chat(navn)) } else til(Side.Chat(navn))
    }
    LaunchedEffect(apneFraVarsel) { if (apneFraVarsel) { apneClaude.value = false; til(Side.Chat(fane.tekst)) } }
    BackHandler(enabled = stabel.size > 1) { tilbake() }

    CompositionLocalProvider(LocalClaude provides apneChat) {
        Box(Modifier.fillMaxSize()) {
            when (val s = side) {
                is Side.Chat -> ClaudeChatSkjerm(skjermbilde, s.skjerm) { tilbake(); skjermbilde = null }
                is Side.RedigerOvelse -> RedigerOvelseSkjerm(s.id) { tilbake() }
                is Side.VisOkt -> VisOktSkjerm(s.id, onTilbake = { tilbake() })
                Side.Rekorder -> RekorderSkjerm { tilbake() }
                Side.Hoved -> Scaffold(
                    bottomBar = {
                        NavigationBar {
                            Fane.entries.forEach { f ->
                                NavigationBarItem(
                                    selected = f == fane,
                                    onClick = { fane = f; prefs.edit().putString("fane", f.name).apply() },
                                    icon = { Icon(if (f == fane) f.valgt else f.ikkeValgt, null) },
                                    label = { Text(f.tekst) },
                                )
                            }
                        }
                    },
                ) { innrykk ->
                    Box(Modifier.padding(innrykk).fillMaxSize()) {
                        when (fane) {
                            Fane.OKT -> OktFane(onVisOkt = { til(Side.VisOkt(it)) })
                            Fane.OVELSER -> OvelserFane(onRediger = { til(Side.RedigerOvelse(it)) })
                            Fane.FREMGANG -> FremgangFane(onRekorder = { til(Side.Rekorder) })
                            Fane.INNSTILLINGER -> InnstillingerFane()
                        }
                        NyttBoble(Modifier.align(Alignment.TopEnd).padding(top = 64.dp, end = 12.dp))
                    }
                }
            }
            BobleVisning(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 88.dp, start = 16.dp, end = 16.dp))
            Konfetti()
        }
    }
}

/** Toppen på hver fane: tittel og Claude-knappen. */
@Composable
fun Topp(tittel: String, skjerm: String = tittel) {
    TopAppBar(
        title = { Text(tittel) },
        actions = { ClaudeKnapp(skjerm, Modifier.padding(end = 8.dp)) },
    )
}

/** Boblen nederst: forsvinner av seg selv etter noen sekunder. Rekorder vises i appens farge med pokal. */
@Composable
fun BobleVisning(modifier: Modifier = Modifier) {
    val b by Bobler.naa.collectAsStateWithLifecycle()
    // Husker siste boble, så den ikke blir tom mens den glir ut.
    var sist by remember { mutableStateOf<Boble?>(null) }
    if (b != null) sist = b
    LaunchedEffect(b?.id) { if (b != null) { delay(if (b?.angre != null) 6000 else 4500); Bobler.naa.value = null } }
    AnimatedVisibility(
        visible = b != null, modifier = modifier,
        enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut(),
    ) {
        val v = sist ?: return@AnimatedVisibility
        Surface(
            shape = RoundedCornerShape(16.dp),
            color = if (v.rekord) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.inverseSurface,
            contentColor = if (v.rekord) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.inverseOnSurface,
            shadowElevation = 6.dp,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Row(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                if (v.rekord) { Icon(Icons.Outlined.EmojiEvents, null, Modifier.size(26.dp)); Spacer(Modifier.width(12.dp)) }
                Column(Modifier.weight(1f)) {
                    Text(v.tekst, style = MaterialTheme.typography.titleSmall)
                    v.under?.let { Text(it, style = MaterialTheme.typography.bodySmall) }
                }
                v.angre?.let { a ->
                    TextButton(onClick = { a(); Bobler.naa.value = null }) {
                        Text("Angre", color = MaterialTheme.colorScheme.inversePrimary)
                    }
                }
            }
        }
    }
}

/** Konfetti som faller over skjermen i to sekunder. Tar aldri imot trykk. */
@Composable
fun Konfetti() {
    val start by Bobler.konfetti.collectAsStateWithLifecycle()
    if (start == 0L) return
    val tid = remember(start) { Animatable(0f) }
    val biter = remember(start) {
        val r = Random(start)
        List(80) { Triple(r.nextFloat(), r.nextFloat() * 0.4f, r.nextInt(5)) }
    }
    val farger = listOf(Color(0xFF1D9E75), Color(0xFFEF9F27), Color(0xFFD4537E), Color(0xFF7F77DD), Color(0xFF378ADD))
    LaunchedEffect(start) {
        tid.animateTo(1f, tween(2200, easing = LinearEasing))
        Bobler.konfetti.value = 0L
    }
    Canvas(Modifier.fillMaxSize()) {
        biter.forEach { (x, forsinkelse, f) ->
            val t = ((tid.value - forsinkelse) / (1f - forsinkelse)).coerceIn(0f, 1f)
            if (t <= 0f) return@forEach
            val y = -20f + t * (size.height + 40f)
            val dx = kotlin.math.sin((t * 12f + x * 6f).toDouble()).toFloat() * 18f
            drawRect(farger[f], topLeft = Offset(x * size.width + dx, y), size = Size(14f, 22f))
        }
    }
}
