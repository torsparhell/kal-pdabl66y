package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarResult
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull

class MainActivity : ComponentActivity() {
    private var iDag by mutableStateOf(LocalDate.now())

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { App(lager, iDag, Person.ANNA) }
    }

    override fun onResume() {
        super.onResume()
        iDag = LocalDate.now() // appen kan ha ligget åpen siden i går
    }

    override fun onRestart() {
        super.onRestart()
        Thread { lager.synk() }.start()
    }

    private companion object {
        // Lever så lenge appen gjør, så ingenting forsvinner når telefonen snus.
        val lager by lazy { Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))) }
    }
}

private enum class Fane(val tittel: String, val tegn: Tegn) {
    ROM("Rom", Tegn.HUS), AA_GJORE("Å gjøre", Tegn.LISTE), GRAFER("Grafer", Tegn.SOYLER)
}

private const val PROV_IGJEN_MS = 30_000L

/** Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) {
    AppTema {
        val innhold by lager.innhold.collectAsState()
        val omfang = rememberCoroutineScope()
        val snackbar = remember { SnackbarHostState() }
        val skjermer = rememberSaveableStateHolder()

        // Hver fane husker hvor du var.
        var fane by rememberSaveable { mutableStateOf(Fane.ROM) }
        var romId by rememberSaveable { mutableStateOf<String?>(null) }
        var oppgaveIRom by rememberSaveable { mutableStateOf<String?>(null) }
        var oppgaveIListe by rememberSaveable { mutableStateOf<String?>(null) }
        var lagerNy by rememberSaveable { mutableStateOf(false) }

        var utenNett by remember { mutableStateOf(false) }
        val vilSynke = remember(lager) { Channel<Unit>(Channel.CONFLATED) }
        LaunchedEffect(lager) {
            while (true) {
                val gikkBra = withContext(Dispatchers.IO) { lager.synk() }
                utenNett = !gikkBra
                if (gikkBra) vilSynke.receive() else withTimeoutOrNull(PROV_IGJEN_MS) { vilSynke.receive() }
            }
        }
        fun synkSnart() {
            vilSynke.trySend(Unit)
        }

        var snackbarJobb by remember { mutableStateOf<Job?>(null) }
        fun kryssAv(o: Oppgave) {
            val gjort = lager.gjort(o.id, meg, iDag)
            synkSnart()
            snackbarJobb?.cancel()
            snackbarJobb = omfang.launch {
                val svar = snackbar.showSnackbar("«${o.navn}» er gjort", actionLabel = "Angre", duration = SnackbarDuration.Long)
                if (svar == SnackbarResult.ActionPerformed) {
                    lager.angre(gjort.id)
                    synkSnart()
                }
            }
        }

        val rom = innhold.rom.find { it.id == romId }
        val oppgaveId = when (fane) {
            Fane.ROM -> oppgaveIRom
            Fane.AA_GJORE -> oppgaveIListe
            Fane.GRAFER -> null
        }
        val oppgave = innhold.oppgaver.find { it.id == oppgaveId && !it.slettet }
        val iRom = fane == Fane.ROM && rom != null
        val visNy = iRom && oppgave == null && lagerNy

        fun lukkNy() {
            lagerNy = false
            skjermer.removeState("ny/$romId")
        }
        fun tilbake() {
            when {
                oppgave != null -> {
                    if (fane == Fane.ROM) {
                        oppgaveIRom = null
                    } else {
                        oppgaveIListe = null
                    }
                }
                visNy -> lukkNy()
                iRom -> romId = null
            }
        }
        fun velgFane(ny: Fane) {
            if (ny == fane) {
                // Trykk på fanen du står i, går til starten av den.
                when (ny) {
                    Fane.ROM -> {
                        lukkNy()
                        oppgaveIRom = null
                        romId = null
                    }
                    Fane.AA_GJORE -> oppgaveIListe = null
                    Fane.GRAFER -> Unit
                }
            }
            fane = ny
        }
        BackHandler(enabled = oppgave != null || iRom) { tilbake() }

        val farger = MaterialTheme.colorScheme
        Scaffold(
            containerColor = farger.background,
            contentColor = farger.onBackground,
            snackbarHost = { SnackbarHost(snackbar) },
            floatingActionButton = {
                if (iRom && oppgave == null && !visNy) {
                    FloatingActionButton(
                        onClick = { lagerNy = true },
                        containerColor = farger.primary,
                        contentColor = farger.onPrimary,
                        modifier = Modifier.semantics { contentDescription = "Ny oppgave" },
                    ) { Ikon(Tegn.PLUSS) }
                }
            },
            bottomBar = {
                NavigationBar(containerColor = farger.surface, tonalElevation = 0.dp) {
                    for (f in Fane.entries) {
                        NavigationBarItem(
                            selected = f == fane,
                            onClick = { velgFane(f) },
                            icon = { Ikon(f.tegn) },
                            label = { Text(f.tittel) },
                        )
                    }
                }
            },
        ) { kant ->
            Column(Modifier.fillMaxSize().padding(kant).consumeWindowInsets(kant)) {
                if (utenNett) {
                    Text(
                        "Uten nett. Endringene er lagret og sendes senere.",
                        Modifier.fillMaxWidth().background(farger.tertiaryContainer).padding(horizontal = 16.dp, vertical = 8.dp),
                        style = MaterialTheme.typography.bodySmall,
                        color = farger.onTertiaryContainer,
                        textAlign = TextAlign.Center,
                    )
                }
                Box(Modifier.weight(1f)) {
                    when {
                        oppgave != null -> skjermer.SaveableStateProvider("oppgave/${oppgave.id}") {
                            OppgaveSkjerm(
                                oppgave, lager, iDag, innhold.gjort,
                                onTilbake = { tilbake() },
                                onEndre = { felt ->
                                    lager.endreOppgave(oppgave.id, felt)
                                    synkSnart()
                                },
                            )
                        }
                        visNy && rom != null -> skjermer.SaveableStateProvider("ny/${rom.id}") {
                            NyOppgaveSkjerm(
                                rom, meg,
                                onTilbake = { tilbake() },
                                onLagre = { ny ->
                                    lager.nyOppgave(ny)
                                    synkSnart()
                                    lukkNy()
                                },
                            )
                        }
                        fane == Fane.ROM && rom != null -> skjermer.SaveableStateProvider("rom/${rom.id}") {
                            EtRomSkjerm(rom, innhold, iDag, { tilbake() }, { oppgaveIRom = it.id }, { kryssAv(it) })
                        }
                        fane == Fane.ROM -> skjermer.SaveableStateProvider("rom") {
                            RomSkjerm(innhold, iDag) { romId = it.id }
                        }
                        fane == Fane.AA_GJORE -> skjermer.SaveableStateProvider("aagjore") {
                            AaGjoreSkjerm(innhold, iDag, { oppgaveIListe = it.id }, { kryssAv(it) })
                        }
                        else -> skjermer.SaveableStateProvider("grafer") { GrafSkjerm(innhold.gjort, iDag) }
                    }
                }
            }
        }
    }
}
