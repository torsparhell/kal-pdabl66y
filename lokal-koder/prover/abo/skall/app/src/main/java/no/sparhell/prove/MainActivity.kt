package no.sparhell.prove

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import java.time.LocalDate

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val p = getPreferences(MODE_PRIVATE)
        setContent { App(p.getString("alle", "") ?: "", LocalDate.now()) { p.edit().putString("alle", it).apply() } }
    }
}

/** Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring. */
@Composable
fun App(lagret: String, iDag: LocalDate, lagre: (String) -> Unit) { Text("Tom app") }
