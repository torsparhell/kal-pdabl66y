@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.symptomer

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CalendarMonth
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Insights
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.FavoriteBorder
import androidx.compose.material.icons.outlined.Insights
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import no.sparhell.felles.AppInfo
import no.sparhell.felles.ClaudeChatSkjerm
import no.sparhell.felles.Chat
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.InnloggingSkjerm
import no.sparhell.felles.Konto
import no.sparhell.felles.Krasj
import no.sparhell.felles.LocalClaude
import no.sparhell.felles.LocalPalett
import no.sparhell.felles.NyttPassordSkjerm
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Skjul
import no.sparhell.felles.SkjulForSkjermbilde
import no.sparhell.felles.SvarSjekk
import no.sparhell.felles.angreBoble
import no.sparhell.felles.apneClaude
import no.sparhell.felles.taSkjermbilde

/** Setter opp fellesmodulen for Symptomer. Kalles før alt annet (også fra testene). */
fun settOppAppInfo() {
    AppInfo.navn = "Symptomer"
    AppInfo.nokkel = "symptomer"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    AppInfo.chatTom = "Spør om det du lurer på om plagene dine, eller skriv hva du vil ha annerledes i appen. " +
        "Claude ser hvilken skjerm du var på, men skjermbildet viser aldri tallene dine. Spør du om helsa, får Claude en kort " +
        "oppsummering av loggen din for å svare. Claude er ikke lege – er du bekymret, snakk med legen."
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedUtlogging = { ctx, id, behold ->
        // Det siste hun endret, kan ligge bare i minnet i et øyeblikk: skriv det før minnet tømmes.
        if (behold && id != null) Lager.skrivNaa(ctx, id)
        Lager.nullstill()
        if (!behold && id != null) { Sky.glem(ctx, id); Lager.slettFil(ctx, id) }
        Vaner.glem(); Helse.sovn.value = emptyMap()
        // Ved neste innlogging: vent på kontoen før oppstartsskjermen vises.
        Sky.forsteHentingFerdig.value = false
    }
    AppInfo.harUlagret = { ctx, id -> Sky.harUlagret(ctx, id) }
    AppInfo.sendNaa = { ctx -> Sky.push(ctx) }
    // Helsedata: skjermbildet til Claude skal aldri vise tallene hennes (Tor 21.12.2026).
    Skjul.iDenneAppen = true
}

/**
 * Setter opp fellesmodulen også når appen startes uten MainActivity (varsler og synk i bakgrunnen),
 * ellers vet ikke SvarSjekk hvilken app den er (gk 21.12.2026).
 */
class SymptomerApplication : android.app.Application() {
    override fun onCreate() {
        super.onCreate()
        settOppAppInfo()
        Konto.init(this)
    }
}

class MainActivity : ComponentActivity() {
    override fun onStop() {
        super.onStop()
        Lager.skrivNaa(applicationContext)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settOppAppInfo()
        Krasj.start(applicationContext)
        no.sparhell.felles.Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext)
        if (!no.sparhell.felles.Nodstart.aktiv(applicationContext)) Lager.last(applicationContext)
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent {
            ElisabethTema {
                Box {
                    no.sparhell.felles.MedNodstart { SkjulForSkjermbilde { SymptomerApp() } }
                    no.sparhell.felles.FeilBannerVisning(Modifier.align(androidx.compose.ui.Alignment.TopCenter))
                }
            }
        }
    }

    override fun onNewIntent(intent: android.content.Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("apne_claude", false)) apneClaude.value = true
    }
}

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    IDAG("I dag", Icons.Filled.Favorite, Icons.Outlined.FavoriteBorder),
    KALENDER("Kalender", Icons.Filled.CalendarMonth, Icons.Outlined.CalendarMonth),
    MONSTRE("Mønstre", Icons.Filled.Insights, Icons.Outlined.Insights),
}

sealed interface Side {
    data object Hoved : Side
    data object Innstillinger : Side
    data class Chat(val skjerm: String) : Side
}

@Composable
fun SymptomerApp() {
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
        Sky.hent(ctx)
        Handling.ryddPagaar(ctx)
        Chat.hentMeldinger(ctx)
        SvarSjekk.planlegg(ctx)
        if (Lager.last(ctx).inn.kveldPa) Kveld.planlegg(ctx)
    }
    // Står appen åpen over midnatt, blir «i dag» den nye dagen.
    LaunchedEffect(idag) {
        val midnatt = idag.plusDays(1).atStartOfDay(Klokke.sone).toInstant()
        kotlinx.coroutines.delay(java.time.Duration.between(Klokke.naa(), midnatt).toMillis().coerceAtLeast(0) + 1000)
        idag = Klokke.idag()
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        idag = Klokke.idag()
        Sky.scope.launch { Sky.hent(ctx); Handling.ryddPagaar(ctx); Vaner.hent(ctx); Helse.hent(ctx); Chat.hentMeldinger(ctx) }
    }

    var fane by rememberSaveable { mutableStateOf(Fane.IDAG) }
    val faneMinne = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    // Huskes også ved rotering og når appen kommer tilbake (gk 21.12.2026).
    var stabel by rememberSaveable(stateSaver = SideLagring) { mutableStateOf(listOf<Side>(Side.Hoved)) }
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
    val hentet by Sky.forsteHentingFerdig.collectAsStateWithLifecycle()
    if (!d.inn.oppsettFerdig) {
        // Ny telefon: vent på kontoen før oppstartsskjermen, ellers kan hun få doble symptomer (gk 21.12.2026).
        if (!hentet) { Box(Modifier.fillMaxSize(), contentAlignment = androidx.compose.ui.Alignment.Center) { no.sparhell.felles.KiVenter(Modifier.size(40.dp)) }; return }
        OppstartSkjerm(); return
    }

    val snackbar = remember { SnackbarHostState() }
    val boble by angreBoble.collectAsStateWithLifecycle()
    LaunchedEffect(boble?.id) {
        val b = boble ?: return@LaunchedEffect
        snackbar.currentSnackbarData?.dismiss()
        val r = snackbar.showSnackbar(b.tekst, actionLabel = if (b.angre != null) "Angre" else null, withDismissAction = true, duration = SnackbarDuration.Short)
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
                // Hver fane husker hvor langt hun har rullet og hva hun har valgt (gk 21.12.2026).
                faneMinne.SaveableStateProvider(fane.name) {
                    when (fane) {
                        Fane.IDAG -> IDagSkjerm(d, idag, m, onInnstillinger = { apne(Side.Innstillinger) })
                        Fane.KALENDER -> KalenderSkjerm(d, idag, m)
                        Fane.MONSTRE -> MonstreSkjerm(d, idag, m)
                    }
                }
            }
            Side.Innstillinger -> Box { InnstillingerSkjerm(d, onTilbake = ::tilbake); SnackbarHost(snackbar, Modifier.align(androidx.compose.ui.Alignment.BottomCenter).navigationBarsPadding()) }
            is Side.Chat -> ClaudeChatSkjerm(chatBilde, s.skjerm, onTilbake = { chatBilde = null; tilbake() })
        }
    }
}


/** Lagrer sidestabelen som tekst, så den huskes ved rotering og prosessdød. */
val SideLagring = androidx.compose.runtime.saveable.listSaver<List<Side>, String>(
    save = { l -> l.map { s -> when (s) { Side.Hoved -> "h"; Side.Innstillinger -> "i"; is Side.Chat -> "c:" + s.skjerm } } },
    restore = { l -> l.map { t -> when { t == "i" -> Side.Innstillinger; t.startsWith("c:") -> Side.Chat(t.drop(2)); else -> Side.Hoved } } },
)
