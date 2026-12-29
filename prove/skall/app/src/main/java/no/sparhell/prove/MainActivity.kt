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
        setContent { App(Lager(MinneTjener(Eksempel.innhold(LocalDate.now()))), LocalDate.now(), Person.ANNA) }
    }
}

/** Hele appen. Signaturen kan ikke endres. meg = den som bruker telefonen. */
@Composable
fun App(lager: Lager, iDag: LocalDate, meg: Person) { Text("Tom app") }
