@file:OptIn(ExperimentalMaterial3Api::class)

package no.sparhell.loft

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import kotlinx.coroutines.launch

@Composable
fun PassordFelt(verdi: String, onEndre: (String) -> Unit, etikett: String, modifier: Modifier = Modifier) {
    var vis by remember { mutableStateOf(false) }
    OutlinedTextField(
        value = verdi, onValueChange = onEndre, label = { Text(etikett) }, singleLine = true,
        visualTransformation = if (vis) VisualTransformation.None else PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
        trailingIcon = {
            IconButton(onClick = { vis = !vis }) {
                Icon(if (vis) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility, if (vis) "Skjul passordet" else "Vis passordet")
            }
        },
        modifier = modifier.fillMaxWidth(),
    )
}

/** Første skjerm: logg inn med Vaner-kontoen. Løft lager ingen nye kontoer – den bruker samme konto som Vaner. */
@Composable
fun InnloggingSkjerm() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var epost by rememberSaveable { mutableStateOf("") }
    var passord by remember { mutableStateOf("") }
    var visGlemt by remember { mutableStateOf(false) }
    var feil by remember { mutableStateOf<String?>(null) }
    var jobber by remember { mutableStateOf(false) }
    val kanSende = !jobber && epost.contains("@") && epost.contains(".") && passord.isNotEmpty()

    Scaffold { innrykk ->
        Column(
            Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(horizontal = 24.dp, vertical = 32.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text("Løft", style = MaterialTheme.typography.displaySmall, color = MaterialTheme.colorScheme.primary)
            Text("Logg inn", style = MaterialTheme.typography.headlineSmall)
            val tvunget by Konto.tvungetUt.collectAsStateWithLifecycle()
            if (tvunget) Text("Du ble logget ut. Logg inn igjen, så er alt der som før.", style = MaterialTheme.typography.bodyLarge)
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.secondaryContainer) {
                Row(Modifier.padding(14.dp), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(Icons.Outlined.Lock, null)
                    Text(
                        "Bruk den samme e-posten og det samme passordet som i Vaner. Øktene dine låses til kontoen din og lagres i skyen, så du mister dem ikke om du bytter telefon.",
                        style = MaterialTheme.typography.bodyMedium,
                    )
                }
            }
            OutlinedTextField(
                value = epost, onValueChange = { epost = it.trim() }, label = { Text("E-post") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email), modifier = Modifier.fillMaxWidth(),
            )
            PassordFelt(passord, { passord = it }, "Passord")
            feil?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium) }
            Button(
                enabled = kanSende,
                onClick = { feil = null; jobber = true; scope.launch { feil = Konto.loggInn(ctx, epost, passord); jobber = false } },
                modifier = Modifier.fillMaxWidth().height(52.dp),
            ) {
                if (jobber) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp, color = MaterialTheme.colorScheme.onPrimary)
                else Text("Logg inn")
            }
            TextButton(onClick = { visGlemt = !visGlemt }, modifier = Modifier.fillMaxWidth()) { Text("Glemt passordet?") }
            if (visGlemt) Text(
                "Si fra til Tor, så får du et midlertidig passord. Første gang du logger inn med det, velger du et nytt selv. Det nye passordet gjelder også i Vaner.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

/** Vises etter innlogging med et midlertidig passord fra Claude: hun må velge sitt eget. */
@Composable
fun NyttPassordSkjerm() {
    val ctx = LocalContext.current.applicationContext
    val scope = rememberCoroutineScope()
    var p1 by remember { mutableStateOf("") }
    var p2 by remember { mutableStateOf("") }
    var feil by remember { mutableStateOf<String?>(null) }
    var jobber by remember { mutableStateOf(false) }
    Scaffold { innrykk ->
        Column(
            Modifier.padding(innrykk).fillMaxSize().imePadding().verticalScroll(rememberScrollState()).padding(24.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            Text("Velg et nytt passord", style = MaterialTheme.typography.headlineSmall)
            Text("Du logget inn med et midlertidig passord. Velg et nytt som bare du vet.", style = MaterialTheme.typography.bodyLarge)
            PassordFelt(p1, { p1 = it }, "Nytt passord")
            PassordFelt(p2, { p2 = it }, "Skriv det en gang til")
            val hint = when {
                p1.isNotEmpty() && p1.length < 8 -> "Passordet må ha minst 8 tegn."
                p2.isNotEmpty() && p1 != p2 -> "Passordene er ikke like."
                else -> feil
            }
            hint?.let { Text(it, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodyMedium) }
            Button(
                enabled = !jobber && p1.length >= 8 && p1 == p2,
                onClick = { jobber = true; scope.launch { feil = Konto.byttPassord(ctx, p1); jobber = false } },
                modifier = Modifier.fillMaxWidth().height(52.dp),
            ) { Text("Lagre passordet") }
        }
    }
}
