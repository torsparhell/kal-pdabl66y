package no.sparhell.e1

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
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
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
    AppInfo.nokkel = "e1"
    AppInfo.claudeFunksjon = "trening-claude"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    AppInfo.standardTema = Tema.SOT_GOTH
    AppInfo.innloggingTekst = "Bruk den samme e-posten og det samme passordet som i de andre appene. Husarbeidet deles bare mellom dere to."
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedUtlogging = { c, id, behold -> Lager.nullstill(); if (!behold && id != null) Lager.glem(c, id); Valg.glem(c); Widget.oppdater(c) }
    AppInfo.harUlagret = { c, id -> Lager.antallVenter(c, id) > 0 }
    AppInfo.antallUlagret = { c, id -> Lager.antallVenter(c, id) }
    AppInfo.sendNaa = { c -> Lager.send(c) }
    // Personvern: skjermbildet til Claude viser aldri det som er lagt inn.
    Skjul.iDenneAppen = true
}

/** Også når appen startes uten MainActivity (varsler, widget og synk i bakgrunnen). */
class NyApplication : android.app.Application() {
    override fun onCreate() { super.onCreate(); settOppAppInfo(this); Konto.init(this); Valg.last(this) }
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        settOppAppInfo(applicationContext)
        Krasj.start(applicationContext)
        no.sparhell.felles.Nodstart.apner()
        enableEdgeToEdge()
        Konto.init(applicationContext); Valg.last(applicationContext)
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

/**
 * Sidene ligger i en stabel av tekster, så den huskes ved rotering og når appen kommer tilbake:
 * h hjemme · r:<rom> · er:<rom> endre rom · o:<oppgave>:<fane> · a å gjøre · g gjort · i innstillinger · p person · re rediger alle · ar arkiv · f ferie · c:<skjerm> chat
 */
@Composable
fun NyApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    val lagret by Lager.data.collectAsStateWithLifecycle()
    val hentet by Lager.hentet.collectAsStateWithLifecycle()
    val mork by Valg.mork.collectAsStateWithLifecycle()
    val valgtPerson by Valg.person.collectAsStateWithLifecycle()
    var idag by remember { mutableStateOf(Klokke.idag()) }

    LaunchedEffect(innlogget.id) {
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { Lager.last(ctx) }
        FellesTema.synk(ctx)
        Oppdatering.sjekkInstallert(ctx); Oppdatering.sjekkPlay(ctx)
        SvarSjekk.planlegg(ctx)
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) { idag = Klokke.idag(); Konto.scope.launch { Lager.hent(ctx); Chat.hentMeldinger(ctx) } }
    // Mens appen er åpen, hentes det den andre har gjort, hvert minutt.
    androidx.lifecycle.compose.LifecycleResumeEffect(innlogget.id) {
        val jobb = Konto.scope.launch { while (true) { kotlinx.coroutines.delay(60_000); Lager.hent(ctx) } }
        onPauseOrDispose { jobb.cancel() }
    }
    // Står appen åpen over midnatt, blir «i dag» den nye dagen.
    LaunchedEffect(idag) {
        val midnatt = idag.plusDays(1).atStartOfDay(Klokke.sone).toInstant()
        kotlinx.coroutines.delay(java.time.Duration.between(Klokke.naa(), midnatt).toMillis().coerceAtLeast(0) + 1000); idag = Klokke.idag()
    }

    var stabel by rememberSaveable(stateSaver = androidx.compose.runtime.saveable.listSaver<List<String>, String>({ it }, { it })) { mutableStateOf(listOf("h")) }
    val minne = rememberSaveableStateHolder()
    val side = stabel.last()
    fun apne(s: String) { if (stabel.last() != s) stabel = stabel + s }
    fun tilbake() { if (stabel.size > 1) { val borte = stabel.last(); stabel = stabel.dropLast(1); if (borte !in stabel) minne.removeState(borte) } }
    BackHandler(enabled = stabel.size > 1) { tilbake() }

    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val apneChat: (String) -> Unit = { skjerm ->
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; apne("c:$skjerm") } else { chatBilde = null; apne("c:$skjerm") }
    }
    LaunchedEffect(apneFraVarsel) { if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; if (!side.startsWith("c:")) apne("c:Varsel") } }

    val snackbar = remember { SnackbarHostState() }
    val boble by angreBoble.collectAsStateWithLifecycle()
    LaunchedEffect(boble?.id) {
        val b = boble ?: return@LaunchedEffect
        snackbar.currentSnackbarData?.dismiss()
        val r = snackbar.showSnackbar(b.tekst, if (b.angre != null) "Angre" else null, withDismissAction = true, duration = SnackbarDuration.Short)
        if (r == SnackbarResult.ActionPerformed) b.angre?.invoke()
        if (angreBoble.value?.id == b.id) angreBoble.value = null
    }

    val d = lagret ?: return
    val drakt = if (mork) MorkDrakt else LysDrakt
    val aktivitetVindu = aktivitet?.window
    if (aktivitetVindu != null) {
        val fargetTopp = side == "a" || side == "g" || side.startsWith("r:") || side.startsWith("c:")
        SideEffect { androidx.core.view.WindowCompat.getInsetsController(aktivitetVindu, aktivitetVindu.decorView).isAppearanceLightStatusBars = !mork && !fargetTopp }
    }
    CompositionLocalProvider(LocalClaude provides apneChat, LocalDrakt provides drakt) {
        Box(Modifier.fillMaxSize()) {
            key(valgtPerson) {
                minne.SaveableStateProvider(side) {
                    val id = side.substringAfter(':', "").substringBefore(':')
                    when (side.substringBefore(':')) {
                        "h" -> HjemSkjerm(d, idag, hentet, { apne("r:$it") }, { apne("er:" + Handling.nyttRom(ctx)) }, { apne("g") }, { apne("a") }, { apne("i") }, { apne("p") })
                        "r" -> { val r = d.rom.firstOrNull { it.id == id && !it.arkivert }
                            if (r != null) RomSkjerm(d, r, d.aktiveRom.indexOf(r), idag, ::tilbake, { apne("o:$it:0") }, { apne("er:$id") }, { apne("o:$it:2") }, { apne("p") }) else LaunchedEffect(side) { tilbake() } }
                        "er" -> { val r = d.rom.firstOrNull { it.id == id && !it.arkivert }
                            if (r != null) EndreRomSkjerm(d, r, ::tilbake) {} else LaunchedEffect(side) { tilbake() } }
                        "o" -> { val o = d.oppgave(id)
                            if (o != null) OppgaveSkjerm(d, o, side.substringAfterLast(':').toIntOrNull() ?: 0, idag, ::tilbake) { apne("p") } else LaunchedEffect(side) { tilbake() } }
                        "a" -> AGjoreSkjerm(d, idag, ::tilbake, { apne("o:$it:0") }) { apne("p") }
                        "g" -> GjortSkjerm(d, idag, ::tilbake, { apne("o:$it:3") }) { apne("p") }
                        "i" -> InnstillingerSkjerm(d, ::tilbake) { apne(it) }
                        "p" -> PersonSkjerm(d, ::tilbake)
                        "re" -> RedigerAlleSkjerm(d, ::tilbake) { apne("o:$it:2") }
                        "ar" -> ArkivSkjerm(d, ::tilbake)
                        "f" -> FerieSkjerm(d, ::tilbake)
                        "c" -> ClaudeChatSkjerm(chatBilde, side.substringAfter(':'), onTilbake = { chatBilde = null; tilbake() })
                    }
                }
            }
            if (!side.startsWith("c:")) SnackbarHost(snackbar, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = 56.dp()))
        }
    }
}

private fun Int.dp() = androidx.compose.ui.unit.Dp(this.toFloat())
