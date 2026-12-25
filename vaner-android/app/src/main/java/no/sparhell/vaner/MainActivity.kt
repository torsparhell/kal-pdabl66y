package no.sparhell.vaner

import no.sparhell.felles.*
import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BarChart
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Checklist
import androidx.compose.material.icons.filled.DateRange
import androidx.compose.material.icons.outlined.Checklist
import androidx.compose.material.icons.outlined.DateRange
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.ViewList
import androidx.compose.material.icons.outlined.BarChart
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.ViewList
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import androidx.lifecycle.repeatOnLifecycle
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import java.time.LocalDate

/**
 * Setter opp fellesmodulen (elisabeth-felles) for Vaner. Kalles før alt annet, også når appen startes av et varsel, en påminnelse eller synken.
 * Innlogging, Claude-chatten, varsler, temavalg, oppdatering og krasjrapporter ligger der fra 25.12.2026.
 */
fun settOppAppInfo() {
    AppInfo.navn = "Vaner"
    AppInfo.nokkel = "vaner"
    AppInfo.claudeFunksjon = "vaner-claude"
    AppInfo.meldingTabell = "vaner_meldinger"
    AppInfo.varselIkon = R.drawable.ic_varsel
    AppInfo.hovedAktivitet = MainActivity::class.java
    AppInfo.chatTom = "Skriv hva du savner, hva som er tungvint, eller hva du vil ha annerledes. Skjermbildet viser hvor du var. Claude lager en ny versjon og svarer deg her."
    AppInfo.innloggingTekst = "Vanene dine låses til kontoen din. Bare den som har passordet ditt kan se dem. De lagres i skyen, så du mister dem ikke om du bytter telefon."
    AppInfo.standardTema = Tema.GROENN
    AppInfo.beholdTema = true
    AppInfo.krypterNokler = true
    AppInfo.beholdVedUtlogging = true
    AppInfo.nyKonto = ::opprettKonto
    AppInfo.vedNyBruker = { Lager.nullstill() }
    AppInfo.vedInnlogging = { ctx, id -> Lager.flyttGammelFil(ctx, id) }
    AppInfo.vedUtlogging = { ctx, id, behold ->
        val d = Lager.data.value
        Paminnelser.avbrytAlle(ctx, d?.vaner?.map { it.id } ?: emptyList())
        d?.rutiner?.forEach { Paminnelser.avbrytRutine(ctx, it.id) }
        if (!Konto.tvungetUt.value) Kladd.kastAlt(ctx)
        // Vanene ligger trygt i kontoen. Det som ikke er lagret der ennå, blir liggende på telefonen og slås sammen når hun logger inn igjen.
        if (!behold) {
            Sky.glem(ctx, id)
            if (id != null) { listOf("", ".bad", ".tmp").forEach { java.io.File(ctx.filesDir, "vaner-$id.json$it").delete() }; Sky.slettGrunn(ctx, id) }
        }
        Lager.nullstill()
    }
    AppInfo.harUlagret = { ctx, id -> Sky.harUlagret(ctx, id) }
    AppInfo.sendNaa = { ctx -> Sky.push(ctx) }
}

/** Ny konto med invitasjonskode (bare i Vaner). Gir feilmelding, eller null når hun er logget inn. */
private suspend fun opprettKonto(ctx: Context, epost: String, passord: String, kode: String): String? {
    val s = http("POST", "/functions/v1/vaner-konto", org.json.JSONObject().put("handling", "opprett").put("epost", epost.trim()).put("passord", passord).put("kode", kode.trim()).toString())
    if (s.kode == -1) return INGEN_NETT
    if (!s.ok) return s.json().optString("feil", "Noe gikk galt. Prøv igjen.")
    return Konto.loggInn(ctx, epost, passord)
}

/** Setter opp fellesmodulen også når appen startes uten MainActivity (varsler, påminnelser og synk i bakgrunnen). */
class VanerApplication : android.app.Application() {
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
        if (!Nodstart.aktiv(applicationContext)) {
            Lager.last(applicationContext)
            Paminnelser.lagKanal(applicationContext)
            Paminnelser.planleggAlle(applicationContext)
        }
        if (intent?.getBooleanExtra("apne_claude", false) == true) apneClaude.value = true
        setContent {
            VanerTema {
                Box {
                    MedNodstart { VanerApp() }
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

enum class Fane(val tekst: String, val valgt: ImageVector, val ikkeValgt: ImageVector) {
    MINDAG("Min dag", Icons.Filled.DateRange, Icons.Outlined.DateRange),
    IDAG("I dag", Icons.Filled.CheckCircle, Icons.Outlined.CheckCircle),
    OPPGAVER("Oppgaver", Icons.Filled.Checklist, Icons.Outlined.Checklist),
    VANER("Vaner", Icons.Filled.ViewList, Icons.Outlined.ViewList),
    STATISTIKK("Statistikk", Icons.Filled.BarChart, Icons.Outlined.BarChart),
    INNSTILLINGER("Innstillinger", Icons.Filled.Settings, Icons.Outlined.Settings),
}

/** Hvilken skjerm som ligger øverst: hovedskjermen (med faner), en vane, eller redigering. */
sealed interface Side {
    data object Hoved : Side
    data class Detalj(val id: String) : Side
    data class Rediger(val id: String?) : Side
    data class Chat(val skjerm: String) : Side
    data class RutineSide(val id: String?) : Side
    data class OppgaveSide(val id: String?) : Side
    data object Belonninger : Side
    data object MaalSide : Side
}

object Innstillinger {
    /** Dagen hun sist fikk spørsmålet «Hvilke mål har du i dag?» (ISO-dato). */
    fun maalSpurtDato(ctx: Context): String = prefs(ctx).getString("maal_spurt_dato", "") ?: ""
    fun settMaalSpurtDato(ctx: Context, dato: String) = prefs(ctx).edit().putString("maal_spurt_dato", dato).apply()
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)
    fun navn(ctx: Context): String = prefs(ctx).getString("navn", "Elisabeth") ?: ""
    fun settNavn(ctx: Context, navn: String) = prefs(ctx).edit().putString("navn", navn).apply()
    /** Rutiner hun har foldet sammen på I dag (id-ene), husket mellom åpninger av appen. */
    fun foldedeRutiner(ctx: Context): Set<String> = prefs(ctx).getStringSet("folded_rutiner", emptySet()) ?: emptySet()
    fun settFoldedeRutiner(ctx: Context, ider: Set<String>) = prefs(ctx).edit().putStringSet("folded_rutiner", ider).apply()
    /** Er «Ferdige» (avkryssede oppgaver) i Oppgaver og Min dag foldet ut? Standard: sammenfoldet. */
    fun ferdigeApne(ctx: Context): Boolean = prefs(ctx).getBoolean("ferdige_oppgaver_apne", false)
    fun settFerdigeApne(ctx: Context, apne: Boolean) = prefs(ctx).edit().putBoolean("ferdige_oppgaver_apne", apne).apply()
    /** Er «Andre mål» (Min dag og I dag) foldet ut? Standard: utfoldet. Husket mellom åpninger av appen. */
    fun andreMaalApne(ctx: Context): Boolean = prefs(ctx).getBoolean("andre_maal_apne", true)
    fun settAndreMaalApne(ctx: Context, apne: Boolean) = prefs(ctx).edit().putBoolean("andre_maal_apne", apne).apply()
    /** Belønninger: sortert etter pris (true) eller alfabetisk (false, standard). Gjelder begge seksjonene. */
    fun belonningerSorterPris(ctx: Context): Boolean = prefs(ctx).getBoolean("belonninger_sorter_pris", false)
    fun settBelonningerSorterPris(ctx: Context, pris: Boolean) = prefs(ctx).edit().putBoolean("belonninger_sorter_pris", pris).apply()
    /** Belønningsseksjoner (PoengType-navn) hun har foldet sammen. Standard: begge åpne. */
    fun foldedeBelonninger(ctx: Context): Set<String> = prefs(ctx).getStringSet("folded_belonninger", emptySet()) ?: emptySet()
    fun settFoldedeBelonninger(ctx: Context, ider: Set<String>) = prefs(ctx).edit().putStringSet("folded_belonninger", ider).apply()
    /** Oppgaver der underoppgavene er foldet sammen, hver for seg i Oppgaver og i Min dag. */
    fun foldedeDelsteg(ctx: Context, minDag: Boolean): Set<String> = prefs(ctx).getStringSet(if (minDag) "folded_delsteg_mindag" else "folded_delsteg", emptySet()) ?: emptySet()
    fun settFoldetDelsteg(ctx: Context, minDag: Boolean, id: String, foldet: Boolean) {
        val n = foldedeDelsteg(ctx, minDag).let { if (foldet) it + id else it - id }
        prefs(ctx).edit().putStringSet(if (minDag) "folded_delsteg_mindag" else "folded_delsteg", n).apply()
    }
    /** Tidsblokker hun har foldet sammen i Min dag, husket mellom åpninger av appen. */
    fun foldedeBlokker(ctx: Context): Set<String> = prefs(ctx).getStringSet("folded_blokker", emptySet()) ?: emptySet()
    fun settFoldedeBlokker(ctx: Context, ider: Set<String>) = prefs(ctx).edit().putStringSet("folded_blokker", ider).apply()
}

@Composable
fun VanerApp() {
    val ctx = LocalContext.current.applicationContext
    val aktivitet = LocalContext.current as? android.app.Activity
    val okt by Konto.innlogget.collectAsStateWithLifecycle()
    val maaBytte by Konto.maaByttePassord.collectAsStateWithLifecycle()
    val apneFraVarsel by apneClaude.collectAsStateWithLifecycle()
    val data by Lager.data.collectAsStateWithLifecycle()
    var idag by rememberSaveable { mutableStateOf(LocalDate.now().toString()) }

    val innlogget = okt ?: run { InnloggingSkjerm(); return }
    if (maaBytte) { NyttPassordSkjerm(); return }

    // Henter vanene og svarene fra kontoen når appen åpnes og når hun kommer tilbake til den.
    // Varsler (Tor 06.12.2026: varsel når en ny versjon er klar). Uten tillatelse kommer ingen varsler på Android 13+,
    // så appen spør én gang ved oppstart. Sier hun nei, spør den ikke igjen (kan slås på under Innstillinger → Varsler).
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
        Paminnelser.planleggAlle(ctx)
        Sky.hent(ctx)
        Chat.hentMeldinger(ctx)
        SvarSjekk.flytt(ctx, "svar-sjekk")
        SvarSjekk.planlegg(ctx)
    }
    // Står appen åpen over midnatt, blir «i dag» den nye dagen, så kryss ikke havner på gårsdagen.
    LaunchedEffect(idag) {
        val midnatt = LocalDate.parse(idag).plusDays(1).atStartOfDay(java.time.ZoneId.systemDefault()).toInstant().toEpochMilli()
        kotlinx.coroutines.delay((midnatt - System.currentTimeMillis()).coerceAtLeast(0) + 1000)
        idag = LocalDate.now().toString()
    }
    LifecycleEventEffect(Lifecycle.Event.ON_RESUME) {
        idag = LocalDate.now().toString()
        Sky.scope.launch { Sky.hent(ctx); Chat.hentMeldinger(ctx) }
    }
    // Mens appen er åpen: se etter endringer i kontoen hvert 15. sekund (vann fra 75 Hard, den andre telefonen).
    // Stopper av seg selv når appen går i bakgrunnen, og starter igjen når den kommer tilbake.
    val livssyklus = androidx.lifecycle.compose.LocalLifecycleOwner.current.lifecycle
    LaunchedEffect(innlogget.id) {
        livssyklus.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            while (true) {
                kotlinx.coroutines.delay(15_000)
                runCatching { Sky.sjekkEndringer(ctx) }
            }
        }
    }

    var fane by rememberSaveable { mutableStateOf(Fane.MINDAG) }
    var stabel by rememberSaveable(saver = SideSaver) { mutableStateOf(listOf<Side>(Side.Hoved)) }
    val side = stabel.last()
    fun apne(s: Side) { stabel = stabel + s }
    fun tilbake() { if (stabel.size > 1) stabel = stabel.dropLast(1) }

    BackHandler(enabled = stabel.size > 1) { tilbake() }
    BackHandler(enabled = stabel.size == 1 && fane != Fane.IDAG) { fane = Fane.IDAG }

    // Claude-knappen: tar skjermbilde av der hun er, og åpner chatten med bildet som vedlegg.
    var chatBilde by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val apneChat: (String) -> Unit = { skjerm ->
        if (aktivitet != null) taSkjermbilde(aktivitet) { bmp -> chatBilde = bmp; apne(Side.Chat(skjerm)) }
        else { chatBilde = null; apne(Side.Chat(skjerm)) }
    }
    LaunchedEffect(apneFraVarsel) {
        if (apneFraVarsel) { apneClaude.value = false; chatBilde = null; if (side !is Side.Chat) apne(Side.Chat("Varsel")) }
    }

    val d = data ?: return
    val dagen = LocalDate.parse(idag)

    // Første gang hun åpner appen hver dag: spør hvilke mål hun har i dag (bare når hun har laget mål).
    var velgMaalDialog by remember { mutableStateOf(false) }
    var spurtIDag by remember(idag) { mutableStateOf(Innstillinger.maalSpurtDato(ctx) == idag) }
    LaunchedEffect(idag) {
        // Bare ved åpning (ikke når hun nettopp har laget sitt første mål).
        if (!spurtIDag && d.maal.isNotEmpty() && idag == LocalDate.now().toString()) {
            Innstillinger.settMaalSpurtDato(ctx, idag); spurtIDag = true
            if (d.valgteMaal(dagen).isEmpty()) velgMaalDialog = true
        }
    }
    if (velgMaalDialog) MaalMorgenDialog(d, dagen) { velgMaalDialog = false }

    CompositionLocalProvider(LocalClaude provides apneChat) {
    AnimatedContent(targetState = side, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "side") { s ->
        when (s) {
            is Side.Hoved -> Scaffold(
                bottomBar = {
                    NavigationBar {
                        Fane.entries.forEach { f ->
                            NavigationBarItem(
                                selected = f == fane,
                                onClick = { fane = f },
                                icon = { Icon(if (f == fane) f.valgt else f.ikkeValgt, contentDescription = null) },
                                label = { Text(f.tekst) },
                            )
                        }
                    }
                },
            ) { innrykk ->
                val m = Modifier.padding(innrykk)
                Box(Modifier.fillMaxSize()) {
                    when (fane) {
                        Fane.IDAG -> IDagSkjerm(d, dagen, m, onApne = { apne(Side.Detalj(it)) }, onNy = { apne(Side.Rediger(null)) }, onBelonninger = { apne(Side.Belonninger) })
                        Fane.MINDAG -> MinDagSkjerm(d, dagen, m, onApne = { apne(Side.Detalj(it)) }, onOppgave = { apne(Side.OppgaveSide(it)) }, onBelonninger = { apne(Side.Belonninger) },
                            onVelgMaal = { velgMaalDialog = true }, onMaal = { apne(Side.MaalSide) })
                        Fane.OPPGAVER -> OppgaverSkjerm(d, m, onOppgave = { apne(Side.OppgaveSide(it)) })
                        Fane.VANER -> VanerSkjerm(d, dagen, m, onApne = { apne(Side.Detalj(it)) }, onNy = { apne(Side.Rediger(null)) }, onRutine = { apne(Side.RutineSide(it)) }, onMaal = { apne(Side.MaalSide) })
                        Fane.STATISTIKK -> StatistikkSkjerm(d, dagen, m)
                        Fane.INNSTILLINGER -> InnstillingerSkjerm(m)
                    }
                    androidx.compose.foundation.layout.Column(
                        Modifier.align(Alignment.TopEnd).padding(innrykk).padding(top = 16.dp, end = 16.dp),
                        horizontalAlignment = Alignment.End,
                        verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp),
                    ) {
                        ClaudeKnapp(fane.tekst)
                        NyttBoble()
                    }
                }
            }
            is Side.Detalj -> {
                val v = d.vaner.firstOrNull { it.id == s.id }
                if (v == null) {
                    androidx.compose.runtime.LaunchedEffect(s.id) { tilbake() }
                    return@AnimatedContent
                }
                DetaljSkjerm(d, v, dagen, onTilbake = ::tilbake, onRediger = { apne(Side.Rediger(v.id)) }, onSlett = {
                    Lager.slettVane(ctx, v.id)
                    Paminnelser.planleggAlle(ctx, fjernet = listOf(v.id))
                    tilbake()
                })
            }
            is Side.RutineSide -> RutineSkjerm(
                d = d,
                eksisterende = d.rutiner.firstOrNull { it.id == s.id },
                onAvbryt = ::tilbake,
                onLagre = { r ->
                    Lager.lagreRutine(ctx, r)
                    Paminnelser.planleggRutine(ctx, r)
                    tilbake()
                },
                onSlett = { id ->
                    Lager.slettRutine(ctx, id)
                    Paminnelser.avbrytRutine(ctx, id)
                    tilbake()
                },
                onNyVane = { v ->
                    Lager.lagreVane(ctx, v)
                    Paminnelser.planlegg(ctx, v)
                },
            )
            is Side.OppgaveSide -> {
                val o = s.id?.let { id -> d.oppgaver.firstOrNull { it.id == id } }
                if (s.id != null && o == null) {
                    androidx.compose.runtime.LaunchedEffect(s.id) { tilbake() }
                    return@AnimatedContent
                }
                OppgaveSide(d, o, onFerdig = ::tilbake)
            }
            is Side.Belonninger -> BelonningerSkjerm(d, dagen, onTilbake = ::tilbake)
            is Side.MaalSide -> MaalSkjerm(d, dagen, onTilbake = ::tilbake)
            is Side.Chat -> ClaudeChatSkjerm(chatBilde, s.skjerm, onTilbake = { chatBilde = null; tilbake() })
            is Side.Rediger -> RedigerSkjerm(
                eksisterende = d.vaner.firstOrNull { it.id == s.id },
                rutine = s.id?.let { d.rutineFor(it) },
                onTaUtAvRutine = { Lager.taUtAvRutine(ctx, it) },
                onAvbryt = ::tilbake,
                onLagre = { v ->
                    Lager.lagreVane(ctx, v)
                    Paminnelser.planlegg(ctx, v)
                    tilbake()
                },
            )
        }
    }
    }
}

private val SideSaver = androidx.compose.runtime.saveable.Saver<androidx.compose.runtime.MutableState<List<Side>>, List<String>>(
    save = { st ->
        // Chatten tas ikke med (skjermbildet kan ikke lagres), så tilbake-knappen aldri treffer en tom side.
        st.value.filterNot { it is Side.Chat }.map {
            when (it) {
                Side.Hoved -> "h"
                is Side.Chat -> "h"
                is Side.Detalj -> "d:${it.id}"
                is Side.Rediger -> "r:${it.id ?: ""}"
                is Side.RutineSide -> "u:${it.id ?: ""}"
                is Side.OppgaveSide -> "o:${it.id ?: ""}"
                Side.Belonninger -> "b"
                Side.MaalSide -> "m"
            }
        }
    },
    restore = { lagret ->
        mutableStateOf(lagret.map {
            when {
                it.startsWith("d:") -> Side.Detalj(it.removePrefix("d:"))
                it.startsWith("r:") -> Side.Rediger(it.removePrefix("r:").ifEmpty { null })
                it.startsWith("o:") -> Side.OppgaveSide(it.removePrefix("o:").ifEmpty { null })
                it.startsWith("u:") -> Side.RutineSide(it.removePrefix("u:").ifEmpty { null })
                it == "b" -> Side.Belonninger
                it == "m" -> Side.MaalSide
                else -> Side.Hoved
            }
        })
    },
)
