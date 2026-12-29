package no.sparhell.tofaktor

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * «Skriv koden», inni kolonnen til innloggingen. Bare tall (innliming med mellomrom virker), sender av seg selv ved siste
 * siffer. `send` kaster KodeFeil eller IOException. `tilbake` får en tekst når passordet må skrives på nytt.
 */
@Composable
fun KodeSkjema(send: suspend (String) -> Unit, tilbake: (String?) -> Unit) {
    BackHandler { tilbake(null) }
    var kode by remember { mutableStateOf("") }
    var melding by remember { mutableStateOf<String?>(null) }
    var opptatt by remember { mutableStateOf(false) }
    val fokus = remember { FocusRequester() }
    val scope = rememberCoroutineScope()
    LaunchedEffect(Unit) { fokus.requestFocus() }
    Text("Skriv koden", style = MaterialTheme.typography.displaySmall)
    Text("Fra Proton Authenticator", color = MaterialTheme.colorScheme.onSurfaceVariant)
    OutlinedTextField(
        kode,
        { ny ->
            val tall = ny.filter { it in '0'..'9' }.take(6)
            if (!opptatt && tall != kode) {
                kode = tall
                melding = null
                if (tall.length == 6) {
                    opptatt = true
                    scope.launch {
                        try {
                            send(tall)
                        } catch (e: CancellationException) {
                            throw e
                        } catch (e: KodeFeil) {
                            if (e.utgatt) tilbake(e.message) else melding = e.message
                        } catch (e: java.io.IOException) {
                            melding = "Ingen nett. Prøv igjen når du er på nett."
                        } catch (e: Exception) {
                            android.util.Log.w("Innlogging", "Koden kunne ikke sjekkes", e)
                            melding = "Noe gikk galt. Prøv igjen."
                        }
                        kode = ""
                        opptatt = false
                    }
                }
            }
        },
        label = { Text("Kode") }, singleLine = true, textStyle = MaterialTheme.typography.headlineSmall,
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number, imeAction = ImeAction.Done),
        modifier = Modifier.fillMaxWidth().focusRequester(fokus),
    )
    melding?.let { Text(it, color = MaterialTheme.colorScheme.error, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Assertive }) }
    TextButton(onClick = { tilbake(null) }) { Text("Tilbake") }
}
