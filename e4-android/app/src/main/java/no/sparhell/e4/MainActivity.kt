@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e4

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PieChart
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.filled.AccountBalance
import androidx.compose.material.icons.outlined.AccountBalance
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.PieChart
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.automirrored.outlined.List
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import java.time.YearMonth
import no.sparhell.felles.AppInfo
import no.sparhell.felles.Chat
import no.sparhell.felles.ClaudeChatSkjerm
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.FellesTema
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
import no.sparhell.felles.Tema
import no.sparhell.felles.angreBoble
import no.sparhell.felles.apneClaude
import no.sparhell.felles.taSkjermbilde

/** Setter opp fellesmodulen. Kalles før alt annet (også fra testene). */
fun settOppAppInfo(ctx: Context) {
    AppInfo.navn = ctx.getString(R.string.app_navn)
    AppInfo.nokkel = "e4"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    // Temaet første gang appen åpnes: det som kler ikonet og innholdet. Har hun slått på «Samme tema i alle appene», vinner det (FellesTema).
    AppInfo.standardTema = Tema.KAWAII
    AppInfo.chatTom = "Skriv hva du vil ha annerledes i appen, eller spør om hvordan noe virker. " +
        "Claude ser hvilken skjerm du var på, men skjermbildet viser aldri beløpene dine, og Claude ser ikke det du har lagt inn."
    AppInfo.vedNyBruker = { Lager.nullstill(); Handling.kladd.value = Kladd() }
    AppInfo.vedUtlogging = { c, id, behold ->
        // Det siste hun endret, kan ligge bare i minnet i et øyeblikk: skriv det før minnet tømmes.
        if (behold && id != null) Lager.skrivNaa(c, id)
        Lager.nullstill(); Handling.kladd.value = Kladd()
        if (!behold && id != null) { Sky.glem(c, id); Lager.slettFil(c, id) }
        Sky.forsteHentingFerdig.value = false
    }
    AppInfo.harUlagret = { c, id -> Sky.harUlagret(c, id) }
    AppInfo.sendNaa = { c -> Sky.push(c) }
    // Personvern: skjermbildet til Claude viser aldri det hun har lagt inn.
    Skjul.iDenneAppen = true
}

/** Også når appen startes uten MainActivity (varsler i bakgrunnen). */
class NyApplication : android.app.Application() {
    override fun onCreate() {
        super.onCreate()
        settOppAppInfo(this)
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
        settOppAppInfo(applicationContext)
        Krasj.start(applicationContext)
        no.sparhell.felles.Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext)
        if (!no.sparhell.felles.Nodstart.aktiv(applicationContext)) Lager.last(applicationContext)
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent {
            ElisabethTema {
                Box {
                    no.sparhell.felles.MedNodstart { SkjulForSkjermbilde { NyApp() } }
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

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    OVERSIKT("Oversikt", Icons.Filled.PieChart, Icons.Outlined.PieChart),
    BELOP("Alle beløp", Icons.AutoMirrored.Filled.List, Icons.AutoMirrored.Outlined.List),
    KONTOER("Kontoer", Icons.Filled.AccountBalance, Icons.Outlined.AccountBalance),
    RAPPORT("Rapport", Icons.Filled.BarChart, Icons.Outlined.BarChart),
}

/** Skjermene: h = fanene, i = innstillinger, c = Claude-chatten. */
@Composable
fun NyApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val data by Lager.data.collectAsStateWithLifecycle()
    var idag by remember { mutableStateOf(Klokke.idag()) }

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    val varselTillatelse = androidx.activity.compose.rememberLauncherForActivityResult(androidx.activity.result.contract.ActivityResultContracts.RequestPermission()) { }
    LaunchedEffect(Unit) {
        val prefs = ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE)
        if (android.os.Build.VERSION.SDK_INT >= 33 && !prefs.getBoolean("spurt", false) &&
            androidx.core.content.ContextCompat.checkSelfPermission(ctx, android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            prefs.edit().putBoolean("spurt", true).apply()
            varselTillatelse.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
    }
    LaunchedEffect(innlogget.id) {
        Lager.last(ctx)
        FellesTema.synk(ctx) // også rett etter første innlogging, så det felles temaet er på plass med en gang
        Sky.hent(ctx)
        Oppdatering.sjekkInstallert(ctx)
        Oppdatering.sjekkPlay(ctx)
        Chat.hentMeldinger(ctx)
        SvarSjekk.planlegg(ctx)
    }
    // Står appen åpen over midnatt, blir «i dag» den nye dagen.
    LaunchedEffect(idag) {
        val midnatt = idag.plusDays(1).atStartOfDay(java.time.ZoneId.systemDefault()).toInstant()
        kotlinx.coroutines.delay(java.time.Duration.between(Klokke.naa(), midnatt).toMillis().coerceAtLeast(0) + 1000)
        idag = Klokke.idag()
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        idag = Klokke.idag()
        Sky.scope.launch { Sky.hent(ctx); Chat.hentMeldinger(ctx) }
    }

    var side by rememberSaveable { mutableStateOf("h") }
    var fane by rememberSaveable { mutableStateOf(Fane.OVERSIKT) }
    val faneMinne = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    // Måneden hun ser på, er den samme i begge fanene. Tom = måneden vi er i nå.
    var valgtMaaned by rememberSaveable { mutableStateOf("") }
    var ark by rememberSaveable(stateSaver = ArkLagring) { mutableStateOf<Ark?>(null) }
    var fraSkjerm by rememberSaveable { mutableStateOf("Oversikt") }
    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    BackHandler(enabled = side == "h" && fane != Fane.OVERSIKT) { fane = Fane.OVERSIKT }
    BackHandler(enabled = side != "h") { side = "h" }

    val apneChat: (String) -> Unit = { skjerm ->
        fraSkjerm = skjerm
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; side = "c" }
        else { chatBilde = null; side = "c" }
    }
    LaunchedEffect(apneFraVarsel) {
        if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; fraSkjerm = "Varsel"; ark = null; side = "c" }
    }

    val d = data ?: return
    val snackbar = remember { SnackbarHostState() }
    val boble by angreBoble.collectAsStateWithLifecycle()
    LaunchedEffect(boble?.id) {
        val b = boble ?: return@LaunchedEffect
        snackbar.currentSnackbarData?.dismiss()
        val r = snackbar.showSnackbar(b.tekst, actionLabel = if (b.angre != null) "Angre" else null, withDismissAction = true, duration = SnackbarDuration.Short)
        if (r == SnackbarResult.ActionPerformed) b.angre?.invoke()
        if (angreBoble.value?.id == b.id) angreBoble.value = null
    }

    val maaned = if (valgtMaaned.isBlank()) YearMonth.from(idag) else YearMonth.parse(valgtMaaned)
    val byttMaaned: (YearMonth) -> Unit = { valgtMaaned = if (it == YearMonth.from(idag)) "" else it.toString() }
    CompositionLocalProvider(LocalClaude provides apneChat) {
        when (side) {
            "c" -> ClaudeChatSkjerm(chatBilde, fraSkjerm, onTilbake = { chatBilde = null; side = "h" })
            "i" -> InnstillingerSkjerm { side = "h" }
            else -> Scaffold(
                containerColor = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background,
                snackbarHost = { SnackbarHost(snackbar) },
                floatingActionButton = {
                    if (fane == Fane.KONTOER) ExtendedFloatingActionButton(onClick = { ark = Ark.NyKonto(KontoType.BRUK) }, icon = { Icon(Icons.Outlined.Add, "Ny konto") }, text = { Text("Ny konto") },
                        containerColor = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary)
                    else if (fane != Fane.RAPPORT) ExtendedFloatingActionButton(onClick = { ark = Ark.NyPost }, icon = { Icon(Icons.Outlined.Add, "Nytt beløp") }, text = { Text("Nytt beløp") },
                        containerColor = MaterialTheme.colorScheme.primary, contentColor = MaterialTheme.colorScheme.onPrimary)
                },
                bottomBar = {
                    NavigationBar {
                        Fane.entries.forEach { f ->
                            NavigationBarItem(selected = f == fane, onClick = { fane = f }, icon = { Icon(if (f == fane) f.valgt else f.ikkeValgt, null) }, label = { Text(f.tekst) })
                        }
                    }
                },
            ) { innrykk ->
                val m = Modifier.padding(innrykk)
                // Hver fane husker hvor langt hun har rullet.
                faneMinne.SaveableStateProvider(fane.name) {
                    when (fane) {
                        Fane.OVERSIKT -> OversiktSkjerm(d, maaned, byttMaaned, m, onInnstillinger = { side = "i" }, onArk = { ark = it })
                        Fane.BELOP -> BelopSkjerm(d, maaned, byttMaaned, idag, m, onInnstillinger = { side = "i" }, onArk = { ark = it })
                        Fane.KONTOER -> KontoSkjerm(d, m, onInnstillinger = { side = "i" }, onArk = { ark = it })
                        Fane.RAPPORT -> RapportSkjerm(d, m, onInnstillinger = { side = "i" })
                    }
                }
            }
        }
        VisArk(ark, d, idag) { ark = null }
    }
}
