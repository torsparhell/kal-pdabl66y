package no.sparhell.marit

import android.content.Context
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.ListItem
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.sp
import org.json.JSONArray

/** Enkel handleliste: liste og pluss-knapp. Lagres på telefonen. */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            MaterialTheme(colorScheme = if (isSystemInDarkTheme()) darkColorScheme() else lightColorScheme()) {
                Handleliste()
            }
        }
    }

    @OptIn(ExperimentalMaterial3Api::class)
    @androidx.compose.runtime.Composable
    private fun Handleliste() {
        val lager = remember { getSharedPreferences("liste", Context.MODE_PRIVATE) }
        var varer by remember {
            val json = JSONArray(lager.getString("varer", "[]"))
            mutableStateOf(List(json.length()) { json.getString(it) })
        }
        var legger by rememberSaveable { mutableStateOf(false) }
        var tekst by rememberSaveable { mutableStateOf("") }

        fun leggTil() {
            if (tekst.isBlank()) return
            varer = varer + tekst.trim()
            lager.edit().putString("varer", JSONArray(varer).toString()).apply()
            tekst = ""
            legger = false
        }

        Scaffold(
            topBar = { TopAppBar(title = { Text("Marit") }) },
            floatingActionButton = { FloatingActionButton(onClick = { legger = true }) { Text("+", fontSize = 28.sp) } },
        ) { kant ->
            LazyColumn(Modifier.fillMaxSize().padding(kant)) {
                items(varer) { vare ->
                    ListItem(headlineContent = { Text(vare) })
                    HorizontalDivider()
                }
            }
        }

        if (legger) {
            val fokus = remember { FocusRequester() }
            AlertDialog(
                onDismissRequest = { legger = false },
                text = {
                    OutlinedTextField(
                        value = tekst,
                        onValueChange = { tekst = it },
                        label = { Text("Ny vare") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = { leggTil() }),
                        modifier = Modifier.fillMaxWidth().focusRequester(fokus),
                    )
                    LaunchedEffect(Unit) { fokus.requestFocus() }
                },
                confirmButton = { TextButton(onClick = { leggTil() }) { Text("Legg til") } },
                dismissButton = { TextButton(onClick = { legger = false; tekst = "" }) { Text("Avbryt") } },
            )
        }
    }
}
