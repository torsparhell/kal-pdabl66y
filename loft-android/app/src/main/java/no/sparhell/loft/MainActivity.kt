@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import no.sparhell.felles.*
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
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.EditNote
import androidx.compose.material.icons.filled.FitnessCenter
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.EditNote
import androidx.compose.material.icons.outlined.EmojiEvents
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.launch
import kotlin.random.Random

/**
 * Setter opp fellesmodulen (elisabeth-felles) for Løft. Kalles før alt annet, også når appen startes av et varsel eller synken.
 * Innlogging, Claude-chatten, varsler, temavalg, oppdatering og krasjrapporter ligger der fra 25.12.2026.
 */
fun settOppAppInfo() {
    AppInfo.navn = "Løft"
    AppInfo.nokkel = "loft"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    AppInfo.chatTom = "Skriv hva du savner, hva som er tungvint, eller hva du vil ha annerledes. Skjermbildet viser hvor du var. Claude lager en ny versjon og svarer deg her."
    AppInfo.innloggingTekst = "Bruk den samme e-posten og det samme passordet som i Vaner. Øktene dine låses til kontoen din og lagres i skyen, så du mister dem ikke om du bytter telefon."
    AppInfo.standardTema = Tema.SOT_GOTH
    AppInfo.beholdTema = true
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedUtlogging = { ctx, id, behold ->
        // Øktene ligger trygt i kontoen. Ble økta ugyldig uten at hun ba om det og noe ikke er lagret, blir det liggende til hun logger inn igjen.
        if (!behold) {
            Sky.glem(ctx, id)
            if (id != null) { listOf("", ".bad", ".tmp").forEach { java.io.File(ctx.filesDir, "loft-$id.json$it").delete() }; Sky.slettGrunn(ctx, id) }
            ctx.getSharedPreferences("okt-kladd", Context.MODE_PRIVATE).edit().clear().apply() // halvferdige skjemaer hører til kontoen
        }
        Lager.nullstill()
    }
    AppInfo.harUlagret = { ctx, id -> Sky.harUlagret(ctx, id) }
    AppInfo.sendNaa = { ctx -> Sky.push(ctx) }
}

/** Setter opp fellesmodulen også når appen startes uten MainActivity (varsler og synk i bakgrunnen). */
class LoftApplication : android.app.Application() {
    override fun onCreate() {
        super.onCreate()
        settOppAppInfo()
        Konto.init(this)
    }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settOppAppInfo()
        Krasj.start(applicationContext)
        Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext)
        if (!Nodstart.aktiv(applicationContext)) Lager.last(applicationContext)
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent {
            LoftTema {
                Box {
                    MedNodstart { LoftApp() }
                    FeilBannerVisning(Modifier.align(Alignment.TopCenter))
                }
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("apne_claude", false)) apneClaude.value = true
    }
}

/** Dagen i dag. Hjem og Fremgang følger den, så dato, ukesmål og rekke stemmer når appen har ligget åpen over natta (22.12.2026). */
object Idag {
    val dato = MutableStateFlow(java.time.LocalDate.now())
    fun oppdater() { dato.value = java.time.LocalDate.now() }
}

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    HJEM("Hjem", Icons.Filled.Home, Icons.Outlined.Home),
    OVELSER("Øvelser", Icons.Filled.FitnessCenter, Icons.Outlined.FitnessCenter),
    FREMGANG("Fremgang", Icons.Filled.BarChart, Icons.Outlined.BarChart),
    OKTER("Økter", Icons.Filled.EditNote, Icons.Outlined.EditNote),
    PROFIL("Profil", Icons.Filled.Person, Icons.Outlined.Person),
}

/** Skjermen som ligger øverst: fanene, økta som pågår, oppsummeringen, en ferdig økt, rekordlista eller chatten. */
sealed interface Side {
    data object Hoved : Side
    data object AktivOkt : Side
    data object OktFerdig : Side
    data class VisOkt(val id: String) : Side
    data object Rekorder : Side
    /** Ett felles skjema for å legge inn/endre en gjennomført økt ([mal] = false) eller bygge/endre en bygd økt ([mal] = true). */
    data class Rediger(val mal: Boolean, val id: String?) : Side
    data class Chat(val skjerm: String) : Side
}

/** Navigasjon som skjermene kan bruke uten å kjenne stabelen. */
class Nav(val til: (Side) -> Unit, val tilbake: () -> Unit, val hjem: () -> Unit)
val LocalNav = staticCompositionLocalOf { Nav({}, {}, {}) }

/** Ny eller endret øvelse åpnes som ark nedenfra – samme ark fra alle steder (aldri to utgaver av samme side). */
data class OvelseArkValg(val id: String?, val navn: String = "", val onLagret: (String) -> Unit = {})
val LocalOvelseArk = staticCompositionLocalOf<(OvelseArkValg) -> Unit> { {} }

/** Det rekordkortet viser: det store tallet, øvelsen og små brikker (+kg, +XP). */
data class RekordVisning(val stort: String, val ovelse: String, val brikker: List<String>)

/** Boblen nederst: angre-beskjeder, eller rekordkortet når [rekord] er satt. */
data class Boble(val tekst: String, val under: String? = null, val rekord: RekordVisning? = null, val angre: (() -> Unit)? = null, val id: Long = System.nanoTime())

object Bobler {
    val naa = MutableStateFlow<Boble?>(null)
    /** Konfetti over hele skjermen (bare når rekordfeiring er på). */
    val konfetti = MutableStateFlow(0L)
    /** Hvor mange ganger konfettien er startet (testene leser denne – selve konfettien nullstilles når den er ferdig). */
    var antallKonfetti = 0
    fun startKonfetti() { antallKonfetti++; konfetti.value = System.currentTimeMillis() }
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
        Chat.hentMeldinger(ctx)
        SvarSjekk.flytt(ctx, "svar-sjekk-loft")
        SvarSjekk.planlegg(ctx)
    }
    val idag by Idag.dato.collectAsStateWithLifecycle()
    LaunchedEffect(idag) {
        val midnatt = idag.plusDays(1).atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        delay((midnatt - System.currentTimeMillis()).coerceAtLeast(0) + 1000)
        Idag.oppdater()
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { Idag.oppdater(); scope.launch { Sky.hent(ctx); Chat.hentMeldinger(ctx) } }

    // Fanen huskes, også når appen åpnes igjen.
    val prefs = remember { ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE) }
    var fane by rememberSaveable { mutableStateOf(Fane.entries.firstOrNull { it.name == prefs.getString("fane", null) } ?: Fane.HJEM) }
    // Huskes ved rotering, ellers havnet hun på Hjem midt i en økt (22.12.2026).
    var stabel by rememberSaveable(stateSaver = SideLagring) { mutableStateOf(listOf<Side>(Side.Hoved)) }
    val faneMinne = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    var skjermbilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    var ark by remember { mutableStateOf<OvelseArkValg?>(null) }
    val side = stabel.last()
    val nav = remember {
        Nav(
            til = { s -> stabel = stabel + s },
            tilbake = { if (stabel.size > 1) stabel = stabel.dropLast(1) },
            hjem = { stabel = listOf(Side.Hoved) },
        )
    }
    val apneChat: (String) -> Unit = { navn ->
        if (aktivitet != null) taSkjermbilde(aktivitet) { b -> skjermbilde = b; nav.til(Side.Chat(navn)) } else nav.til(Side.Chat(navn))
    }
    LaunchedEffect(apneFraVarsel) { if (apneFraVarsel) { apneClaude.value = false; nav.til(Side.Chat(fane.tekst)) } }
    BackHandler(enabled = stabel.size > 1) { nav.tilbake() }
    val p = LocalPalett.current

    CompositionLocalProvider(LocalClaude provides apneChat, LocalNav provides nav, LocalOvelseArk provides { valg: OvelseArkValg -> ark = valg }) {
        Box(Modifier.fillMaxSize().background(p.flate)) {
            when (val s = side) {
                is Side.Chat -> ClaudeChatSkjerm(skjermbilde, s.skjerm) { nav.tilbake(); skjermbilde = null }
                Side.AktivOkt -> AktivOktSkjerm()
                Side.OktFerdig -> OktFerdigSkjerm()
                is Side.VisOkt -> VisOktSkjerm(s.id)
                Side.Rekorder -> RekorderSkjerm()
                is Side.Rediger -> OktRedigerSkjerm(s.mal, s.id)
                Side.Hoved -> Scaffold(
                    containerColor = p.flate,
                    bottomBar = {
                        NavigationBar(containerColor = p.kort) {
                            Fane.entries.forEach { f ->
                                NavigationBarItem(
                                    selected = f == fane,
                                    onClick = { fane = f; prefs.edit().putString("fane", f.name).apply() },
                                    icon = { Icon(if (f == fane) f.valgt else f.ikkeValgt, null) },
                                    label = { Text(f.tekst) },
                                    colors = NavigationBarItemDefaults.colors(
                                        selectedIconColor = p.paAksent, indicatorColor = p.aksent, selectedTextColor = p.tekst,
                                        unselectedIconColor = p.dempet, unselectedTextColor = p.dempet,
                                    ),
                                )
                            }
                        }
                    },
                ) { innrykk ->
                    Box(Modifier.padding(innrykk).fillMaxSize()) {
                        // Hver fane husker rulling og valg (periode og graf i Fremgang) når hun bytter (gk 21.12.2026).
                        faneMinne.SaveableStateProvider(fane.name) {
                            when (fane) {
                                Fane.HJEM -> HjemFane()
                                Fane.OVELSER -> OvelserFane()
                                Fane.FREMGANG -> FremgangFane()
                                Fane.OKTER -> OkterFane()
                                Fane.PROFIL -> ProfilFane()
                            }
                        }
                        NyttBoble(Modifier.align(Alignment.TopEnd).padding(top = 72.dp, end = 12.dp))
                    }
                }
            }
            BobleVisning(Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 88.dp, start = 16.dp, end = 16.dp))
            Konfetti()
        }
        ark?.let { a -> OvelseArk(a) { ark = null } }
    }
}

/** Sidestabelen som tekst, så den huskes ved rotering og prosessdød. Chatten tas ikke med (skjermbildet kan ikke lagres). */
val SideLagring = androidx.compose.runtime.saveable.listSaver<List<Side>, String>(
    save = { l -> l.filterNot { it is Side.Chat }.map { s -> when (s) {
        Side.AktivOkt -> "a"; Side.OktFerdig -> "f"; Side.Rekorder -> "r"
        is Side.VisOkt -> "v:" + s.id
        is Side.Rediger -> (if (s.mal) "m:" else "o:") + (s.id ?: "")
        else -> "h"
    } } },
    restore = { l -> l.map { t -> when {
        t == "a" -> Side.AktivOkt; t == "f" -> Side.OktFerdig; t == "r" -> Side.Rekorder
        t.startsWith("v:") -> Side.VisOkt(t.drop(2))
        t.startsWith("m:") -> Side.Rediger(true, t.drop(2).ifEmpty { null })
        t.startsWith("o:") -> Side.Rediger(false, t.drop(2).ifEmpty { null })
        else -> Side.Hoved
    } } },
)

/** Overskrift på fanene: stor tittel og Claude-knappen som pille til høyre. */
@Composable
fun Topp(tittel: String, undertittel: String? = null, skjerm: String = tittel, pynt: Boolean = false) {
    Row(Modifier.fillMaxWidth().statusBarsPadding().padding(start = 20.dp, end = 12.dp, top = 12.dp, bottom = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            undertittel?.let { Text(it, style = MaterialTheme.typography.labelLarge, color = LocalPalett.current.dempet) }
            Text(tittel, style = MaterialTheme.typography.headlineMedium)
        }
        if (pynt && visPynt()) PyntKlynge(Modifier.padding(end = 8.dp).size(76.dp, 48.dp))
        ClaudeKnapp(skjerm)
    }
}

/** Boblen nederst. Rekordkortet er lime og glir opp med konfetti; angre-boblene er mørke. */
@Composable
fun BobleVisning(modifier: Modifier = Modifier) {
    val b by Bobler.naa.collectAsStateWithLifecycle()
    var sist by remember { mutableStateOf<Boble?>(null) }
    if (b != null) sist = b
    LaunchedEffect(b?.id) { if (b != null) { delay(if (b?.angre != null) 6000 else 5000); Bobler.naa.value = null } }
    val p = LocalPalett.current
    AnimatedVisibility(
        visible = b != null, modifier = modifier,
        enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut(),
    ) {
        val v = sist ?: return@AnimatedVisibility
        val r = v.rekord
        if (r != null) {
            val pynt = visPynt()
            Surface(shape = RoundedCornerShape(20.dp), color = p.aksent, contentColor = p.paAksent, shadowElevation = 8.dp, modifier = Modifier.fillMaxWidth()) {
              Box {
                if (pynt) RekordPynt(Modifier.matchParentSize())
                Row(Modifier.padding(18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(52.dp).clip(RoundedCornerShape(14.dp)).background(p.paAksent), contentAlignment = Alignment.Center) {
                        if (p.goth) SlofyeSkalle(Modifier.size(46.dp))
                        else Icon(Icons.Outlined.EmojiEvents, null, tint = p.aksent, modifier = Modifier.size(30.dp))
                    }
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(v.tekst, style = MaterialTheme.typography.labelMedium, letterSpacing = 1.sp)
                        Text(r.stort, style = MaterialTheme.typography.headlineLarge)
                        Text(r.ovelse, style = MaterialTheme.typography.titleSmall)
                        if (r.brikker.isNotEmpty()) Row(Modifier.padding(top = 6.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            r.brikker.forEach { t ->
                                Text(
                                    t, style = MaterialTheme.typography.labelMedium, color = p.aksent,
                                    modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(p.paAksent).padding(horizontal = 8.dp, vertical = 3.dp),
                                )
                            }
                        }
                    }
                }
              }
            }
        } else Surface(shape = RoundedCornerShape(16.dp), color = p.kort2, contentColor = p.tekst, shadowElevation = 6.dp, modifier = Modifier.fillMaxWidth()) {
            Row(Modifier.padding(horizontal = 16.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(v.tekst, style = MaterialTheme.typography.titleSmall)
                    v.under?.let { Text(it, style = MaterialTheme.typography.bodySmall, color = p.dempet) }
                }
                v.angre?.let { a -> TextButton(onClick = { a(); Bobler.naa.value = null }) { Text("Angre", color = p.aksent) } }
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
        List(90) { Triple(r.nextFloat(), r.nextFloat() * 0.4f, r.nextInt(4)) }
    }
    val p = LocalPalett.current
    val farger = if (p.goth) listOf(p.aksent, p.aksent2, p.tekst, p.delvis) else listOf(p.aksent, p.tekst, p.delvis, p.dempet)
    LaunchedEffect(start) {
        tid.animateTo(1f, tween(2200, easing = LinearEasing))
        Bobler.konfetti.value = 0L
    }
    Canvas(Modifier.fillMaxSize()) {
        biter.forEachIndexed { i, (x, forsinkelse, f) ->
            val t = ((tid.value - forsinkelse) / (1f - forsinkelse)).coerceIn(0f, 1f)
            if (t <= 0f) return@forEachIndexed
            val y = -20f + t * (size.height + 40f)
            val dx = kotlin.math.sin((t * 12f + x * 6f).toDouble()).toFloat() * 18f
            if (p.goth) gothBit(i, Offset(x * size.width + dx, y), farger[f])
            else drawRect(farger[f], topLeft = Offset(x * size.width + dx, y), size = Size(14f, 22f))
        }
    }
}

/** Kort i temaets kortfarge med runde hjørner. */
@Composable
fun Kort(modifier: Modifier = Modifier, farge: Color = LocalPalett.current.kort, onClick: (() -> Unit)? = null, innhold: @Composable ColumnScope.() -> Unit) {
    val m = modifier.clip(RoundedCornerShape(18.dp)).background(farge)
    Column((if (onClick != null) m.clickable(onClick = onClick) else m).padding(16.dp), content = innhold)
}

/** Den store lime knappen («Start økt», «Lagre økta»). */
@Composable
fun LimeKnapp(tekst: String, modifier: Modifier = Modifier, ikon: ImageVector? = null, onClick: () -> Unit) {
    val p = LocalPalett.current
    Button(
        onClick = onClick, shape = RoundedCornerShape(18.dp),
        colors = ButtonDefaults.buttonColors(containerColor = p.aksent, contentColor = p.paAksent),
        modifier = modifier.fillMaxWidth().height(58.dp),
    ) {
        if (ikon != null) { Icon(ikon, null); Spacer(Modifier.width(8.dp)) }
        Text(tekst, style = MaterialTheme.typography.titleMedium)
    }
}

/** Liten statistikkrute: stort tall og dempet etikett. */
@Composable
fun Tall(etikett: String, verdi: String, modifier: Modifier = Modifier) {
    val p = LocalPalett.current
    Column(modifier) {
        Text(etikett, style = MaterialTheme.typography.labelMedium, color = p.dempet)
        Text(verdi, style = MaterialTheme.typography.titleLarge)
    }
}
