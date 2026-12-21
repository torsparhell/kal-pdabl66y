package no.sparhell.hjem

import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.enableEdgeToEdge
import androidx.activity.viewModels
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import no.sparhell.handlefelles.HandleLager

class MainActivity : ComponentActivity() {
    private val modell: HjemModell by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        Api.init(applicationContext)
        Krasj.start(applicationContext)
        // Handlelista er den felles lista (felles/HandleAndroid, Tor 21.12.2026 skisse 3A) med Hjems innlogging
        HandleLager.init(applicationContext)
        HandleLager.tilgang = { if (!Api.innlogget) null else Api.token() ?: throw java.io.IOException("uten nett") }
        HandleLager.hvemFraApp = { modell.hvem }
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        // Varsel ved nye beskjeder og ting på listene (0.3): spør om lov og start bakgrunnssjekken
        if (Build.VERSION.SDK_INT >= 33 && Varsler.pa) {
            registerForActivityResult(ActivityResultContracts.RequestPermission()) {}.launch(android.Manifest.permission.POST_NOTIFICATIONS)
        }
        Varsler.planlegg(applicationContext)
        setContent {
            HjemTema(eink = modell.erEink) { HjemApp(modell); FeiringVisning(modell.erEink) }
        }
        // Henter nytt mens appen er synlig: veggen hvert 30. s, ellers hvert minutt (gk-hjem-08: før hvert 20. s).
        // Grønn helskjerm når noen trykker på en knapp hjemme (Tor 21.12.2026)
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) { FeiringLive.lytt { } }
        }
        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                while (true) {
                    modell.last()
                    delay(if (modell.erVegg) 30_000 else 60_000)
                }
            }
        }
    }

    // Går appen i bakgrunnen mens angre-boblen står, sendes slettingen nå (gk-hjem-10).
    override fun onStop() {
        super.onStop()
        modell.fullforAngre()
        HandleLager.fullforAngre()
    }
}

/** Androids egne Material You-farger; e-ink får rent svart-hvitt. */
@Composable
fun HjemTema(eink: Boolean, innhold: @Composable () -> Unit) {
    val ctx = LocalContext.current
    val morkt = isSystemInDarkTheme()
    val farger = when {
        eink -> lightColorScheme(
            primary = Color.Black, onPrimary = Color.White,
            primaryContainer = Color.Black, onPrimaryContainer = Color.White,
            secondary = Color.Black, onSecondary = Color.White,
            secondaryContainer = Color.Black, onSecondaryContainer = Color.White,
            tertiary = Color.Black, error = Color.Black,
            background = Color.White, onBackground = Color.Black,
            surface = Color.White, onSurface = Color.Black,
            surfaceVariant = Color.White, onSurfaceVariant = Color.Black,
            surfaceContainerLowest = Color.White, surfaceContainerLow = Color.White,
            surfaceContainer = Color.White, surfaceContainerHigh = Color.White, surfaceContainerHighest = Color.White,
            outline = Color.Black, outlineVariant = Color.Black,
        )
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S -> if (morkt) dynamicDarkColorScheme(ctx) else dynamicLightColorScheme(ctx)
        morkt -> darkColorScheme()
        else -> lightColorScheme()
    }
    MaterialTheme(colorScheme = farger, content = innhold)
}
