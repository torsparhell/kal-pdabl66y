package no.sparhell.handle

import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.consumeWindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.launch
import no.sparhell.handlefelles.HandleLager
import no.sparhell.handlefelles.HandleListeSkjerm
import no.sparhell.tofaktor.KodeSkjema

/**
 * Handle for Android – den delte dagligvarelista (Tor 21.12.2026, skisse 3A).
 * Selve lista (data og skjermer) ligger i felles/HandleAndroid og er den samme som i Hjem for Android.
 */
class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        Konto.init(applicationContext)
        HandleLager.init(applicationContext)
        HandleLager.tilgang = { Konto.token() }
        HandleLager.utlogget = !Konto.innlogget
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            HandleTema {
                // Innloggingen vises i hovedvinduet med en gang den mangler (Tor 2.12.2026). Er lista hentet før, blir den
                // stående når innloggingen går ut, og innloggingen åpnes fra raden øverst (som på iPhone).
                var visLoggInn by rememberSaveable { mutableStateOf(false) }
                LaunchedEffect(HandleLager.utlogget) { if (!HandleLager.utlogget) visLoggInn = false }
                val maaLoggeInnForst = !HandleLager.lastet && HandleLager.varer.isEmpty() && HandleLager.ventende == 0
                if (HandleLager.utlogget && maaLoggeInnForst) Innlogging()
                else if (HandleLager.utlogget && visLoggInn) Innlogging(avbryt = { visLoggInn = false })
                else Column(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
                    val ute = HandleLager.utlogget
                    if (ute) LoggetUt { visLoggInn = true }
                    // Raden har alt tatt plassen under statuslinja: topplinja i lista skal ikke legge den til en gang til
                    Box(Modifier.weight(1f).then(if (ute) Modifier.consumeWindowInsets(WindowInsets.statusBars) else Modifier)) {
                        HandleListeSkjerm(loggUt = { Konto.loggUt(); HandleLager.tomAlt(); HandleLager.utlogget = true })
                    }
                }
            }
        }
    }

    // Går appen i bakgrunnen mens angre-boblen står, legges slettingen i køen nå
    override fun onStop() {
        super.onStop()
        HandleLager.fullforAngre()
    }
}

/** Androids egne Material You-farger; eldre telefoner får appens grønne. Utseendet bestemmer Elisabeth senere. */
@Composable
fun HandleTema(innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current
    val morkt = isSystemInDarkTheme()
    val farger = when {
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> if (morkt) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
        morkt -> darkColorScheme(primary = Color(0xFF5FD08F))
        else -> lightColorScheme(primary = Color(0xFF2F8F5B))
    }
    MaterialTheme(colorScheme = farger, content = innhold)
}

/** Innloggingen er gått ut: samme beskjed og knapp som øverst i lista på iPhone. */
@Composable
private fun LoggetUt(loggInn: () -> Unit) {
    Card(Modifier.fillMaxWidth().statusBarsPadding().padding(horizontal = 16.dp, vertical = 8.dp)) {
        Column(Modifier.padding(12.dp)) {
            Text("Du er logget ut", fontWeight = FontWeight.SemiBold)
            Text("Det du endrer, sendes når du logger inn.", modifier = Modifier.padding(top = 2.dp))
            Button(onClick = loggInn, modifier = Modifier.padding(top = 4.dp)) { Text("Logg inn") }
        }
    }
}

/** Logg inn med kontoen du har fått til handlelista. */
@Composable
fun Innlogging(avbryt: (() -> Unit)? = null) {
    BackHandler(enabled = avbryt != null) { avbryt?.invoke() }
    var epost by rememberSaveable { mutableStateOf(Konto.epost ?: "") }
    var passord by remember { mutableStateOf("") }
    var melding by remember { mutableStateOf<String?>(null) }
    var opptatt by remember { mutableStateOf(false) }
    var venterPaaKode by remember { mutableStateOf(Konto.venterPaaKode) }
    val scope = rememberCoroutineScope()
    Scaffold { pad ->
        Column(
            Modifier.padding(pad).padding(24.dp).fillMaxWidth().imePadding(),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Spacer(Modifier.heightIn(min = 48.dp))
            if (venterPaaKode) {
                KodeSkjema(
                    send = { Konto.bekreftKode(it); HandleLager.utlogget = false },
                    tilbake = { Konto.avbrytKode(); venterPaaKode = false; melding = it },
                )
                return@Column
            }
            Text("Handle", style = MaterialTheme.typography.displaySmall)
            Text("Logg inn for å se handlelista.", color = MaterialTheme.colorScheme.onSurfaceVariant)
            OutlinedTextField(epost, { epost = it }, label = { Text("E-post") }, singleLine = true,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Email, imeAction = ImeAction.Next), modifier = Modifier.fillMaxWidth())
            OutlinedTextField(passord, { passord = it }, label = { Text("Passord") }, singleLine = true,
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, imeAction = ImeAction.Done), modifier = Modifier.fillMaxWidth())
            Button(
                onClick = {
                    opptatt = true; melding = null
                    scope.launch {
                        try {
                            Konto.loggInn(epost, passord)
                            passord = ""
                            HandleLager.utlogget = false
                        } catch (e: KreverKode) {
                            passord = ""
                            venterPaaKode = true
                        } catch (e: KontoFeil) {
                            melding = if (e.kode == 400 || e.kode == 401) "Feil e-post eller passord." else "Innloggingen feilet (feil ${e.kode}). Prøv igjen."
                        } catch (e: Exception) {
                            melding = "Ingen nett. Prøv igjen når du er på nett."
                        }
                        opptatt = false
                    }
                },
                enabled = epost.isNotBlank() && passord.isNotEmpty() && !opptatt,
                modifier = Modifier.fillMaxWidth(),
            ) { Text(if (opptatt) "Logger inn" else "Logg inn") }
            melding?.let { Text(it, color = MaterialTheme.colorScheme.error) }
            if (avbryt != null) TextButton(onClick = avbryt, modifier = Modifier.fillMaxWidth()) { Text("Avbryt") }
        }
    }
}
