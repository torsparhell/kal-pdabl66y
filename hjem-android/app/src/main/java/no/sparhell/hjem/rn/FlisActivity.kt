package no.sparhell.hjem.rn

import android.app.DatePickerDialog
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle
import android.widget.FrameLayout
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.appcompat.app.AppCompatActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import no.sparhell.handlefelles.HandleLager
import no.sparhell.hjem.Api
import no.sparhell.hjem.BuildConfig
import no.sparhell.hjem.HjemTema
import no.sparhell.hjem.Krasj
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.coroutines.resume

/** Siden «Fliser til iPaden»: velg, lag, se på og send fliser til veggen. Tegnes av React Native (hjem-rn/telefon). */
class FlisActivity : AppCompatActivity() {
    private lateinit var rn: RNHjemme
    private var klar by mutableStateOf(false)
    /** Kamerahakk og systemets linjer, i punkter */
    var kant: Kart = emptyMap(); private set

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(null)   // siden husker selv hvor han var
        enableEdgeToEdge()
        Krasj.start(applicationContext)
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            // React Native går ett steg tilbake, eller sier fra når det ikke er flere. Kjører ingenting der, lukkes siden.
            override fun handleOnBackPressed() { if (!klar || rn.kode.stoppet || rn.kode.bytter || !HjemRN.tilbake()) finish() }
        })
        ViewCompat.setOnApplyWindowInsetsListener(window.decorView) { v, i ->
            val k = i.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout()); val t = resources.displayMetrics.density.toDouble()
            val ny: Kart = mapOf("topp" to k.top / t, "bunn" to k.bottom / t, "venstre" to k.left / t, "hoyre" to k.right / t)
            if (ny != kant) { kant = ny; if (klar) rn.bro.meldTilstand() }
            ViewCompat.onApplyWindowInsets(v, i)
        }
        lifecycleScope.launch {
            // Åpnes siden rett etter at systemet har tatt appen, er innloggingen ikke lest ennå
            if (!Api.klar) withContext(Dispatchers.IO) { Api.init(applicationContext); HandleLager.init(applicationContext) }
            if (!Api.innlogget) { finish(); return@launch }
            // Når systemet åpner denne siden uten forsiden først
            if (HandleLager.tilgang == null) HandleLager.tilgang = { if (!Api.innlogget) null else Api.token() ?: throw java.io.IOException("uten nett") }
            rn = RNHjemme.hent(applicationContext)
            rn.side = this@FlisActivity
            rn.kode.start(BuildConfig.VERSION_NAME + " " + BuildConfig.VERSION_CODE)
            if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) framme()
            klar = true
            repeatOnLifecycle(Lifecycle.State.STARTED) { rn.folg() }
        }
        setContent { HjemTema(false) { Innhold() } }
    }

    @Composable
    private fun Innhold() {
        Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background), contentAlignment = Alignment.Center) {
            when {
                !klar -> CircularProgressIndicator()
                rn.kode.stoppet -> Column(Modifier.padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text("Siden stoppet på en feil. Den er meldt fra om.", textAlign = TextAlign.Center)
                    Button(onClick = { rn.kode.provIgjen() }) { Text("Prøv igjen") }
                    TextButton(onClick = { finish() }) { Text("Tilbake") }
                }
                rn.kode.bytter -> CircularProgressIndicator()
                else -> key(rn.kode.runde) { Flate() }
            }
        }
    }

    @Composable
    private fun Flate() {
        val side = remember { arrayOfNulls<HjemRN.Side>(1) }
        // Tastaturet skyver siden opp, ellers dekker det feltet han skriver i
        AndroidView({ c -> FrameLayout(c).also { f -> if (lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) framme(); side[0] = HjemRN.side(this, mapOf("side" to "fliser")).also { f.addView(it.view, FrameLayout.LayoutParams(-1, -1)) } } }, Modifier.fillMaxSize().imePadding())
        DisposableEffect(Unit) { onDispose { side[0]?.lukk() } }
    }

    suspend fun velgDato(ms: Double): Double? = suspendCancellableCoroutine { c ->
        val naa = Instant.ofEpochMilli(ms.toLong()).atZone(ZoneId.systemDefault())
        val d = DatePickerDialog(this, { _, aar, maaned, dag ->
            if (c.isActive) c.resume(naa.with(LocalDate.of(aar, maaned + 1, dag)).toInstant().toEpochMilli().toDouble())
        }, naa.year, naa.monthValue - 1, naa.dayOfMonth)
        d.setOnDismissListener { if (c.isActive) c.resume(null) }
        c.invokeOnCancellation { runOnUiThread { d.dismiss() } }
        d.show()
    }

    private fun framme() { HjemRN.framme(this) { finish() } }
    override fun onResume() { super.onResume(); if (klar) framme() }
    override fun onPause() { if (klar) HjemRN.borte(this); super.onPause() }
    override fun onDestroy() {
        if (klar) { HjemRN.slutt(this); if (rn.side === this) { rn.side = null; rn.kode.lukket(); rn.bro.slutt() } }
        super.onDestroy()
    }
    override fun onConfigurationChanged(ny: Configuration) { super.onConfigurationChanged(ny); if (klar) { HjemRN.innstillingerEndret(this); rn.bro.meldTilstand() } }
    @Deprecated("React Native trenger svaret") override fun onActivityResult(kode: Int, resultat: Int, data: Intent?) {
        @Suppress("DEPRECATION") super.onActivityResult(kode, resultat, data); if (klar) HjemRN.svar(this, kode, resultat, data)
    }
}
