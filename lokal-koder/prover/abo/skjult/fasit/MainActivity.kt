package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import java.time.LocalDate
import java.time.YearMonth
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = getPreferences(MODE_PRIVATE)
        setContent { App(p.getString("alle", "") ?: "", LocalDate.now()) { p.edit().putString("alle", it).apply() } }
    }
}

@Composable
fun App(lagret: String, iDag: LocalDate, lagre: (String) -> Unit) = MaterialTheme(if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
    var alle by remember { mutableStateOf(Lagring.les(lagret)) }
    var ny by rememberSaveable { mutableStateOf(false) }
    val boble = remember { SnackbarHostState() }
    val sc = rememberCoroutineScope()
    fun sett(l: List<Abonnement>) { alle = l; lagre(Lagring.skriv(l)) }
    val dato = DateTimeFormatter.ofPattern("d. MMMM", Locale("nb", "NO"))
    Scaffold(snackbarHost = { SnackbarHost(boble) }) { luft ->
        if (ny) {
            BackHandler { ny = false }
            var navn by rememberSaveable { mutableStateOf("") }
            var pris by rememberSaveable { mutableStateOf("") }
            Column(Modifier.padding(luft).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                OutlinedTextField(navn, { navn = it }, label = { Text("Navn") })
                OutlinedTextField(pris, { pris = it }, label = { Text("Pris") })
                Button({ sett(alle + Abonnement(UUID.randomUUID().toString(), navn.trim(), Lagring.ore(pris)!!, iDag)); ny = false }, enabled = navn.isNotBlank() && (Lagring.ore(pris) ?: -1) >= 0) { Text("Lagre abonnementet") }
            }
        } else {
            val vis = alle.filter { it.stoppet == null }.sortedBy { Regler.nesteTrekk(it, iDag) }
            LazyColumn(Modifier.padding(luft).fillMaxSize(), contentPadding = PaddingValues(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                item { Text("Denne måneden: ${Regler.beloep(Regler.iMaaned(alle, YearMonth.from(iDag)).sumOf { it.ore })}", style = MaterialTheme.typography.titleLarge) }
                if (vis.isEmpty()) item { Text("Ingen abonnementer ennå"); Text("Trykk på knappen for å legge til det første.") }
                items(vis, key = { it.id }) { a ->
                    Card { Row(Modifier.fillMaxWidth().padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) { Text(a.navn); Text(Regler.beloep(Regler.minAndel(a))); Regler.nesteTrekk(a, iDag)?.let { Text("Trekkes ${dato.format(it)}") } }
                        IconButton({ val foer = alle; sett(alle.map { if (it.id == a.id) it.copy(stoppet = iDag) else it }); sc.launch { if (boble.showSnackbar("${a.navn} er stoppet", "Angre") == SnackbarResult.ActionPerformed) sett(foer) } }) { Icon(Icons.Default.Close, "Stopp ${a.navn}") }
                    } }
                }
                item { Button({ ny = true }) { Text("Nytt abonnement") } }
            }
        }
    }
}
