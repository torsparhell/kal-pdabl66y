@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.hard75

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import java.time.LocalDate
import no.sparhell.felles.AppInfo
import no.sparhell.felles.Chat
import no.sparhell.felles.ClaudeChatSkjerm
import no.sparhell.felles.ClaudeKnapp
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.InnloggingSkjerm
import no.sparhell.felles.Konto
import no.sparhell.felles.Krasj
import no.sparhell.felles.LocalClaude
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.Norsk
import no.sparhell.felles.NyttBoble
import no.sparhell.felles.NyttPassordSkjerm
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Skjul
import no.sparhell.felles.SvarSjekk
import no.sparhell.felles.angreBoble
import no.sparhell.felles.apneClaude
import no.sparhell.felles.taSkjermbilde
import no.sparhell.felles.visAngre

/**
 * Setter opp fellesmodulen (elisabeth-felles) for 75 Hard. Kalles før alt annet, også fra testene.
 * Innlogging, Claude-chatten, varsler, tema, oppdatering og krasjrapporter ligger der fra 21.12.2026 (gk-elisabeth-23).
 */
fun settOppAppInfo() {
    AppInfo.navn = "75 Hard"
    AppInfo.nokkel = "hard75"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    AppInfo.chatTom = "Skriv hva du savner, hva som er tungvint, eller hva du vil ha annerledes. Skjermbildet viser hvor du var. Claude lager en ny versjon og svarer deg her."
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedUtlogging = { ctx, id, behold ->
        // Logger ut og fjerner dagene fra telefonen – de ligger trygt i kontoen. Ble økta ugyldig uten at hun ba om det
        // og noe ikke er lagret i kontoen, blir det liggende og slås sammen når hun logger inn igjen.
        if (!behold) {
            Sky.glem(ctx, id)
            if (id != null) { listOf("", ".bad", ".tmp").forEach { java.io.File(ctx.filesDir, "hard75-$id.json$it").delete() }; Sky.slettGrunn(ctx, id); VanerVann.glem(ctx, id) }
        }
        Lager.nullstill()
    }
    AppInfo.harUlagret = { ctx, id -> Sky.harUlagret(ctx, id) }
    AppInfo.sendNaa = { ctx -> Sky.push(ctx) }
    // Bildene hennes skjules før skjermbildet til Claude tas (IDag og Reisen følger Skjul.aktiv).
    Skjul.iDenneAppen = true
}

/**
 * Setter opp fellesmodulen også når appen startes uten MainActivity (varsler og synk i bakgrunnen).
 */
class Hard75Application : android.app.Application() {
    override fun onCreate() {
        super.onCreate()
        settOppAppInfo()
        Konto.init(this)
        Bilder.tomKurv(this)
    }
}

/**
 * Varselsjekken lå før i 75 Hard selv (no.sparhell.hard75.SvarSjekk). Den planlagte jobben peker på den gamle klassen,
 * så den fjernes én gang; SvarSjekk.planlegg legger inn fellesmodulens rett etter (WorkManager tar dem i rekkefølge).
 */
fun flyttSvarSjekk(ctx: Context) {
    val p = ctx.getSharedPreferences("felles", Context.MODE_PRIVATE)
    if (p.getBoolean("svar-sjekk-flyttet", false)) return
    androidx.work.WorkManager.getInstance(ctx).cancelUniqueWork("svar-sjekk")
    p.edit().putBoolean("svar-sjekk-flyttet", true).apply()
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settOppAppInfo()
        Krasj.start(applicationContext)
        no.sparhell.felles.Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext)
        if (!no.sparhell.felles.Nodstart.aktiv(applicationContext)) Lager.last(applicationContext)
        AppIkon.sikre(applicationContext)
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent {
            ElisabethTema {
                Box {
                    no.sparhell.felles.MedNodstart { Hard75App() }
                    no.sparhell.felles.FeilBannerVisning(Modifier.align(Alignment.TopCenter))
                }
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("apne_claude", false)) apneClaude.value = true
    }
}

/** «I dag» kan byttes ut i testene, så de ikke avhenger av datoen de kjøres. */
object Klokke {
    var idag: () -> LocalDate = { LocalDate.now() }
}

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    IDAG("I dag", Icons.Filled.CheckCircle, Icons.Outlined.CheckCircle),
    REISEN("Reisen", Icons.Filled.CalendarMonth, Icons.Outlined.CalendarMonth),
    PROFIL("Profil", Icons.Filled.Person, Icons.Outlined.Person),
}

sealed interface Side {
    data object Hoved : Side
    data class EnDag(val dato: LocalDate) : Side
    data class Chat(val skjerm: String) : Side
}

/**
 * Glipper en dag og reglen er «start på nytt», starter runden på nytt fra i dag – med angre-boble, aldri en popup.
 * Angrer hun, regnes de ufullførte dagene som tilgitt, så det ikke skjer igjen.
 */
private val glippLaas = Any()

/**
 * Henter fra kontoen, og vurderer så om en dag glapp. Runden startes ikke på nytt av gamle data (22.12.2026):
 * - har telefonen ikke fått lest kontoen i dag (uten nett), kan dagen være fullført på den andre telefonen – da ventes det
 * - vann hun logget i Vaner i går, tas med først (75 Hard hentet bare dagens vann)
 */
suspend fun hentOgVurderGlipp(ctx: Context) {
    Sky.hent(ctx)
    val idag = Klokke.idag()
    val start = Lager.last(ctx).start
    // Alle dagene som kan ha glippet, ikke bare i går: hun kan ha logget vannet i Vaner uten å åpne 75 Hard.
    val glipp = Lager.last(ctx).forsteGlipp(idag)
    val vannOk = if (start != null && glipp != null) VanerVann.hent(ctx, glipp, idag.minusDays(1)) else true
    val kontakt = Sky.sistKontakt(ctx)
    if (kontakt == null && Sky.harHentet(ctx)) return
    if (kontakt != null && (kontakt.isBefore(idag) || !vannOk)) return
    sjekkGlipp(ctx, idag)
}

fun sjekkGlipp(ctx: Context, idag: LocalDate) { synchronized(glippLaas) { sjekkGlippInne(ctx, idag) } }

private fun sjekkGlippInne(ctx: Context, idag: LocalDate) {
    val d = Lager.last(ctx)
    if (d.regler.glipp != Glipp.START_PA_NYTT) return
    val gammelStart: LocalDate = d.start ?: return
    val glipp = d.forsteGlipp(idag) ?: return
    val nr = d.dagNr(glipp) ?: 1
    Lager.endre(ctx) { it.copy(start = idag, tilgitt = emptySet(), tidligere = it.tidligere + gammelStart) }
    visAngre("Dag $nr ble ikke fullført, så du starter på dag 1 igjen") {
        Lager.endre(ctx) { naa ->
            val uferdige = generateSequence(gammelStart) { it.plusDays(1) }.takeWhile { it.isBefore(idag) }
                .filter { !naa.dag(it).fullfort(naa.regler) }.toSet()
            naa.copy(start = gammelStart, tilgitt = d.tilgitt + uferdige, tidligere = naa.tidligere.dropLast(1))
        }
    }
}

@Composable
fun Hard75App() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val data by Lager.data.collectAsStateWithLifecycle()
    var idag by remember { mutableStateOf(Klokke.idag()) }

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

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
        hentOgVurderGlipp(ctx)
        Chat.hentMeldinger(ctx)
        flyttSvarSjekk(ctx)
        SvarSjekk.planlegg(ctx)
        Paminnelse.planlegg(ctx)
    }
    // Står appen åpen over midnatt, blir «i dag» den nye dagen, og gårsdagen vurderes.
    LaunchedEffect(idag) {
        val midnatt = idag.plusDays(1).atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        kotlinx.coroutines.delay((midnatt - System.currentTimeMillis()).coerceAtLeast(0) + 1000)
        idag = Klokke.idag()
        // I appens egen jobb: denne effekten starter på nytt når dagen skifter, og avbrøt ellers vurderingen midt i.
        Sky.scope.launch { hentOgVurderGlipp(ctx) }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        idag = Klokke.idag()
        Sky.scope.launch { hentOgVurderGlipp(ctx); VanerVann.hent(ctx, Klokke.idag()); Chat.hentMeldinger(ctx) }
        // Live synk med Vaner og den andre telefonen, bare mens appen er i forgrunnen (Tor 14.12.2026).
        Sanntid.start(ctx) { Klokke.idag() }
    }
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { Sanntid.stopp() }

    var fane by rememberSaveable { mutableStateOf(Fane.IDAG) }
    // Huskes ved rotering og når appen kommer tilbake; hver fane husker rullingen sin (gk 21.12.2026).
    var stabel by rememberSaveable(stateSaver = SideLagring) { mutableStateOf(listOf<Side>(Side.Hoved)) }
    val faneMinne = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    val side = stabel.last()
    fun apne(s: Side) { stabel = stabel + s }
    fun tilbake() { if (stabel.size > 1) stabel = stabel.dropLast(1) }
    BackHandler(enabled = stabel.size > 1) { tilbake() }
    BackHandler(enabled = stabel.size == 1 && fane != Fane.IDAG) { fane = Fane.IDAG }

    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val apneChat: (String) -> Unit = { skjerm ->
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; apne(Side.Chat(skjerm)) }
        else { chatBilde = null; apne(Side.Chat(skjerm)) }
    }
    LaunchedEffect(apneFraVarsel) {
        if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; if (side !is Side.Chat) apne(Side.Chat("Varsel")) }
    }

    val d = data ?: return
    val snackbar = remember { SnackbarHostState() }
    val boble by angreBoble.collectAsStateWithLifecycle()
    LaunchedEffect(boble?.id) {
        val b = boble ?: return@LaunchedEffect
        snackbar.currentSnackbarData?.dismiss()
        val r = snackbar.showSnackbar(b.tekst, actionLabel = "Angre", withDismissAction = true, duration = SnackbarDuration.Short)
        if (r == SnackbarResult.ActionPerformed) b.angre?.invoke()
        if (angreBoble.value?.id == b.id) angreBoble.value = null
    }

    val skjermFarge = if (LocalPalett.current.tegning) androidx.compose.ui.graphics.Color.Transparent else MaterialTheme.colorScheme.background
    CompositionLocalProvider(LocalClaude provides apneChat) {
        when (val s = side) {
            is Side.Hoved -> Scaffold(
                containerColor = skjermFarge,
                snackbarHost = { SnackbarHost(snackbar) },
                bottomBar = {
                    NavigationBar {
                        Fane.entries.forEach { f ->
                            NavigationBarItem(
                                selected = f == fane, onClick = { fane = f },
                                icon = { Icon(if (f == fane) f.valgt else f.ikkeValgt, contentDescription = null) },
                                label = { Text(f.tekst) },
                            )
                        }
                    }
                },
            ) { innrykk ->
                val m = Modifier.padding(innrykk)
                Box(Modifier.fillMaxSize()) {
                    faneMinne.SaveableStateProvider(fane.name) {
                        when (fane) {
                            Fane.IDAG -> IDagSkjerm(d, idag, idag, m)
                            Fane.REISEN -> ReisenSkjerm(d, idag, m, onDag = { apne(Side.EnDag(it)) })
                            Fane.PROFIL -> ProfilSkjerm(d, idag, m)
                        }
                    }
                    Column(
                        Modifier.align(Alignment.TopEnd).padding(innrykk).padding(top = 16.dp, end = 16.dp),
                        horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        ClaudeKnapp(fane.tekst)
                        NyttBoble()
                    }
                }
            }
            is Side.EnDag -> Scaffold(
                containerColor = skjermFarge,
                snackbarHost = { SnackbarHost(snackbar) },
                topBar = {
                    TopAppBar(
                        title = { Text(d.dagNr(s.dato)?.let { "Dag $it" } ?: datoTekst(s.dato)) },
                        navigationIcon = {
                            IconButton(onClick = ::tilbake) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Tilbake") }
                        },
                    )
                },
            ) { innrykk -> IDagSkjerm(d, s.dato, idag, Modifier.padding(innrykk), visTopp = false) }
            is Side.Chat -> ClaudeChatSkjerm(chatBilde, s.skjerm, onTilbake = { chatBilde = null; tilbake() })
        }
    }
}

private val DatoFormat = java.time.format.DateTimeFormatter.ofPattern("EEEE d. MMMM", Norsk)
fun datoTekst(d: LocalDate): String = d.format(DatoFormat).replaceFirstChar { it.uppercase() }

/** Sidestabelen som tekst, så den huskes ved rotering og prosessdød. */
val SideLagring = androidx.compose.runtime.saveable.listSaver<List<Side>, String>(
    save = { l -> l.map { s -> when (s) { Side.Hoved -> "h"; is Side.EnDag -> "d:" + s.dato; is Side.Chat -> "c:" + s.skjerm } } },
    restore = { l -> l.map { t -> when { t.startsWith("d:") -> Side.EnDag(LocalDate.parse(t.drop(2))); t.startsWith("c:") -> Side.Chat(t.drop(2)); else -> Side.Hoved } } },
)
