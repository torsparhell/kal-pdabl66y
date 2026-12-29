package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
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
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import java.time.LocalDate
import kotlin.concurrent.thread
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent { App(lager, LocalDate.now(), Person.ANNA) }
    }

    override fun onRestart() {
        super.onRestart()
        thread { lager.synk() }
    }

    private companion object {
        // Lever så lenge appen kjører, så køen ikke forsvinner når skjermen roteres.
        val lager by lazy { Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))) }
    }
}

private enum class Fane(val tittel: String) { ROM("Rom"), GJORE("Å gjøre"), GRAFER("Grafer") }

/** Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. */
@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) {
    val innhold by lager.innhold.collectAsState()
    val scope = rememberCoroutineScope()
    val snackbar = remember { SnackbarHostState() }
    var fane by rememberSaveable { mutableStateOf(Fane.ROM) }
    var romId by rememberSaveable { mutableStateOf<String?>(null) }
    var oppgaveId by rememberSaveable { mutableStateOf<String?>(null) }
    var nyIRom by rememberSaveable { mutableStateOf<String?>(null) }

    fun synk() {
        scope.launch(Dispatchers.IO) { lager.synk() }
    }
    LaunchedEffect(lager) { synk() }

    fun kryssAv(o: Oppgave) {
        val g = lager.gjort(o.id, meg, iDag)
        synk()
        scope.launch {
            snackbar.currentSnackbarData?.dismiss()
            val svar = snackbar.showSnackbar("${o.navn} er gjort", actionLabel = "Angre", duration = SnackbarDuration.Long)
            if (svar == SnackbarResult.ActionPerformed) {
                lager.angre(g.id)
                synk()
            }
        }
    }

    val oppgaver = innhold.oppgaver.filter { !it.slettet }
    val oppgave = oppgaver.find { it.id == oppgaveId }
    val rom = innhold.rom.find { it.id == romId }

    Tema {
        Scaffold(
            snackbarHost = { SnackbarHost(snackbar) },
            bottomBar = {
                NavigationBar {
                    Fane.values().forEach { f ->
                        NavigationBarItem(
                            selected = fane == f,
                            onClick = {
                                fane = f
                                romId = null
                                oppgaveId = null
                                nyIRom = null
                            },
                            icon = { FaneIkon(f.ordinal) },
                            label = { Text(f.tittel) },
                        )
                    }
                }
            },
        ) { kant ->
            Box(Modifier.fillMaxSize().padding(kant).consumeWindowInsets(kant).imePadding()) {
                val nyRom = nyIRom
                when {
                    oppgave != null -> {
                        BackHandler { oppgaveId = null }
                        OppgaveSkjerm(
                            oppgave = oppgave,
                            gjort = innhold.gjort,
                            lager = lager,
                            iDag = iDag,
                            tilbake = { oppgaveId = null },
                            endre = { felt ->
                                lager.endreOppgave(oppgave.id, felt)
                                synk()
                            },
                        )
                    }
                    nyRom != null -> {
                        BackHandler { nyIRom = null }
                        NyOppgaveSkjerm(
                            tilbake = { nyIRom = null },
                            lagre = { navn ->
                                lager.nyOppgave(Oppgave(java.util.UUID.randomUUID().toString(), nyRom, navn, 7))
                                synk()
                                nyIRom = null
                            },
                        )
                    }
                    fane == Fane.ROM && rom != null -> {
                        BackHandler { romId = null }
                        RomSkjerm(
                            rom = rom,
                            oppgaver = oppgaver.filter { it.romId == rom.id },
                            iDag = iDag,
                            tilbake = { romId = null },
                            ny = { nyIRom = rom.id },
                            aapne = { oppgaveId = it.id },
                            kryssAv = { kryssAv(it) },
                        )
                    }
                    fane == Fane.ROM -> RomListe(innhold.rom, oppgaver, iDag) { romId = it.id }
                    fane == Fane.GJORE -> GjoreSkjerm(innhold.rom, oppgaver, iDag, { oppgaveId = it.id }, { kryssAv(it) })
                    else -> GrafSkjerm(innhold.gjort, iDag)
                }
            }
        }
    }
}
