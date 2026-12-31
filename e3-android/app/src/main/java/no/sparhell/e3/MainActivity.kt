@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.e3

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import no.sparhell.felles.AppInfo
import no.sparhell.felles.Chat
import no.sparhell.felles.ClaudeChatSkjerm
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.InnloggingSkjerm
import no.sparhell.felles.Konto
import no.sparhell.felles.Krasj
import no.sparhell.felles.LocalClaude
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
    AppInfo.nokkel = "e3"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    // Temaet første gang appen åpnes: det som kler ikonet og innholdet. Har hun slått på «Samme tema i alle appene», vinner det (FellesTema).
    AppInfo.standardTema = Tema.CREEPY_CUTE
    AppInfo.chatTom = "Skriv hva du savner, hva som er tungvint, eller hva du vil ha annerledes. Claude lager en ny versjon og svarer deg her. " +
        "Claude ser hvilken skjerm du var på, men skjermbildet viser aldri ønskene dine."
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedUtlogging = { c, id, behold ->
        // Det siste hun endret, kan ligge bare i minnet i et øyeblikk: skriv det før minnet tømmes.
        if (behold && id != null) Lager.skrivNaa(c, id)
        Lager.nullstill()
        if (!behold && id != null) { Sky.glem(c, id); Lager.slettFil(c, id); Bilder.slettPaaTelefonen(c, id) }
        Vaner.glem(c, id.takeUnless { behold }); Hard75.glem(c, id.takeUnless { behold })
    }
    AppInfo.harUlagret = { c, id -> Sky.harUlagret(c, id) }
    AppInfo.sendNaa = { c -> Sky.sendAlt(c) }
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

/** Skjermene, som tekst så de huskes når telefonen snus eller appen lukkes i bakgrunnen: h = listene, i = innstillinger, c = Claude, o:<id> = ønsket, n:<id> = bilde fra nett. */
private val StabelLagring = androidx.compose.runtime.saveable.listSaver<List<String>, String>(save = { it }, restore = { it })

@Composable
fun NyApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val data by Lager.data.collectAsStateWithLifecycle()

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    // Varselet om svar fra Claude og nye versjoner: spørres om én gang.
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
        Lager.last(ctx); Vaner.vis(ctx); Hard75.vis(ctx)
        FellesTema.synk(ctx) // også rett etter første innlogging, så det felles temaet er på plass med en gang
        Oppdatering.sjekkInstallert(ctx)
        Oppdatering.sjekkPlay(ctx)
        SvarSjekk.planlegg(ctx)
    }
    var idag by remember { mutableStateOf(Klokke.idag()) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { idag = Klokke.idag() }
    // Hentes ved innlogging og hver gang hun kommer tilbake, så poengene og dagene er ferske.
    var hentNr by remember { mutableIntStateOf(0) }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { hentNr++ }
    LaunchedEffect(innlogget.id, hentNr) {
        if (hentNr == 0) return@LaunchedEffect // ON_RESUME kommer rett etter første visning
        Sky.scope.launch { Sky.hent(ctx) }
        Sky.scope.launch { Vaner.hent(ctx) }
        Sky.scope.launch { Hard75.hent(ctx) }
        Chat.hentMeldinger(ctx)
    }

    var stabel by rememberSaveable(stateSaver = StabelLagring) { mutableStateOf(listOf("h")) }
    var fraSkjerm by rememberSaveable { mutableStateOf("Ønskelistene") }
    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val side = stabel.last()
    fun apne(s: String) { if (stabel.last() != s) stabel = stabel + s }
    fun tilbake() { if (stabel.size > 1) stabel = stabel.dropLast(1) }
    BackHandler(enabled = stabel.size > 1) { chatBilde = null; tilbake() }

    val apneChat: (String) -> Unit = { skjerm ->
        fraSkjerm = skjerm
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; apne("c") }
        else { chatBilde = null; apne("c") }
    }
    LaunchedEffect(apneFraVarsel) {
        if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; fraSkjerm = "Varsel"; apne("c") }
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

    val d = data ?: return
    val minne = androidx.compose.runtime.saveable.rememberSaveableStateHolder()
    CompositionLocalProvider(LocalClaude provides apneChat) {
        // Hver side husker hvor langt hun har rullet.
        minne.SaveableStateProvider(side) {
            when {
                side == "c" -> ClaudeChatSkjerm(chatBilde, fraSkjerm, onTilbake = { chatBilde = null; tilbake() })
                side == "i" -> InnstillingerSkjerm(::tilbake)
                side.startsWith("o:") -> OnskeSkjerm(d, side.drop(2), idag, snackbar, onTilbake = ::tilbake, onNett = { apne("n:" + side.drop(2)) })
                side.startsWith("n:") -> NettbildeSkjerm(d.onske(side.drop(2))?.lenke ?: "", onTilbake = ::tilbake) { jpeg ->
                    Handling.settBilde(ctx, side.drop(2), jpeg); tilbake()
                }
                else -> ListeSkjerm(d, idag, snackbar, onInnstillinger = { apne("i") }, onOnske = { apne("o:$it") })
            }
        }
    }
}
