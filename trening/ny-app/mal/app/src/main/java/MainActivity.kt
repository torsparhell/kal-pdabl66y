@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.APPID

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch
import no.sparhell.felles.AppInfo
import no.sparhell.felles.Chat
import no.sparhell.felles.ClaudeChatSkjerm
import no.sparhell.felles.ClaudeKnapp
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
import no.sparhell.felles.Startskjerm
import no.sparhell.felles.SvarSjekk
import no.sparhell.felles.Tema
import no.sparhell.felles.TomApp
import no.sparhell.felles.apneClaude
import no.sparhell.felles.taSkjermbilde

/** Setter opp fellesmodulen. Kalles før alt annet (også fra testene). */
fun settOppAppInfo(ctx: Context) {
    AppInfo.navn = ctx.getString(R.string.app_navn)
    AppInfo.nokkel = "APPID"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    // Temaet første gang appen åpnes: det som kler ikonet og innholdet. Har hun slått på «Samme tema i alle appene», vinner det (FellesTema).
    AppInfo.standardTema = Tema.CREEPY_CUTE
    // Den tomme appen: «Appen din lages nå». Disse tre linjene og Startskjerm() tas bort i den første utgaven med innhold (trening/ny-app/regler.md).
    AppInfo.tomApp = true
    TomApp.last(ctx)
    AppInfo.vedUtlogging = { c, _, _ -> TomApp.glem(c) }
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
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settOppAppInfo(applicationContext)
        Krasj.start(applicationContext)
        no.sparhell.felles.Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext)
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

/** Skjermene: h = hovedskjermen, i = innstillinger, c = Claude-chatten. */
@Composable
fun NyApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    LaunchedEffect(innlogget.id) {
        FellesTema.synk(ctx) // også rett etter første innlogging, så det felles temaet er på plass med en gang
        Oppdatering.sjekkInstallert(ctx)
        if (!AppInfo.tomApp) Oppdatering.sjekkPlay(ctx)
        Chat.hentMeldinger(ctx)
        SvarSjekk.planlegg(ctx)
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { scope.launch { Chat.hentMeldinger(ctx) } }

    var side by rememberSaveable { mutableStateOf("h") }
    var fraSkjerm by rememberSaveable { mutableStateOf("Hovedskjermen") }
    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    BackHandler(enabled = side != "h") { side = "h" }

    val apneChat: (String) -> Unit = { skjerm ->
        fraSkjerm = skjerm
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; side = "c" }
        else { chatBilde = null; side = "c" }
    }
    LaunchedEffect(apneFraVarsel) {
        if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; fraSkjerm = "Varsel"; side = "c" }
    }

    CompositionLocalProvider(LocalClaude provides apneChat) {
        when (side) {
            "c" -> ClaudeChatSkjerm(chatBilde, fraSkjerm, onTilbake = { chatBilde = null; side = "h" })
            "i" -> InnstillingerSkjerm { side = "h" }
            else -> HovedSkjerm { side = "i" }
        }
    }
}

/** Den tomme appen: viser hvor langt den er kommet. Byttes helt ut med innholdet hun ber om. */
@Composable
private fun HovedSkjerm(onInnstillinger: () -> Unit) {
    val navn by TomApp.navn.collectAsStateWithLifecycle()
    val farge = if (LocalPalett.current.tegning) Color.Transparent else MaterialTheme.colorScheme.background
    Scaffold(containerColor = farge, topBar = {
        TopAppBar(
            title = { Text(navn ?: stringResource(R.string.app_navn)) },
            actions = {
                ClaudeKnapp("Hovedskjermen")
                IconButton(onClick = onInnstillinger) { Icon(Icons.Outlined.Settings, "Innstillinger") }
            },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Transparent),
        )
    }) { innrykk ->
        Box(Modifier.padding(innrykk).fillMaxSize()) { Startskjerm() }
    }
}
