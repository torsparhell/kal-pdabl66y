package no.sparhell.hard75

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.LocalDate

/**
 * Funksjonstester: trykker seg gjennom 75 Hard slik Elisabeth gjør, og sjekker både skjermen og det som er lagret.
 * Kjøres før hvert bygg (.github/workflows/hard75-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Bare OPPDIKTEDE data – ingen nett, ingen database (Elisabeths data er hellige).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()
    private val idag: LocalDate = LocalDate.of(2027, 1, 20)

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        // Oppdiktet konto uten tilgangsnøkkel, så appen prøver ikke å hente noe fra skyen.
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit()
            .putString("id", "test").putString("epost", "test@eksempel.no").commit()
        Konto.init(ctx)
        Lager.nullstill()
        Klokke.idag = { idag }
        angreBoble.value = null
        Oppdatering.nyVersjon.value = null
        Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit()
            .putString("sist_sett", Oppdatering.versjon(ctx)).commit()
    }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    private fun startMed(d: Data) { Lager.erstatt(ctx, d) }

    private fun trykk(tekst: String) {
        val node = rule.onAllNodesWithText(tekst, useUnmergedTree = true).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }

    private fun finnes(tekst: String, substring: Boolean = false) =
        rule.onAllNodesWithText(tekst, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun alt_krysset_av_gir_fullfort_dag() {
        startMed(Data(regler = Regler.HARD.copy(bilde = false), start = idag.minusDays(2),
            dager = (0L..1L).associate { idag.minusDays(2 - it) to Dag(true, true, listOf(true, true), 3800, 10) }))
        rule.setContent { Hard75Tema { Hard75App() } }
        rule.waitForIdle()
        assertTrue("Viser dag 3", finnes("Dag 3 av 75"))
        trykk("Fulgte kostholdet")
        trykk("Ingen alkohol")
        trykk("Økt 1 · 45 min")
        trykk("Økt 2 · 45 min ute")
        repeat(4) { trykk("+1 l") }
        trykk("Alle")
        val dag = data().dag(idag)
        assertTrue("Dagen er lagret som fullført: $dag", dag.fullfort(data().regler))
        assertEquals(4000, dag.vannMl)
        assertTrue(finnes("Dagen er fullført"))
    }

    @Test
    fun ny_vannmengde_i_innstillinger_gjelder_pa_i_dag() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { Hard75Tema { Hard75App() } }
        rule.waitForIdle()
        assertTrue(finnes("av 3,8 l", substring = true))
        trykk("Innstillinger")
        val minus = rule.onAllNodesWithContentDescription("mindre vann per dag").onFirst()
        runCatching { minus.performScrollTo() }
        minus.performClick()
        rule.waitForIdle()
        assertEquals(3.55, data().regler.vannLiter, 0.001)
        assertEquals("Egen", data().regler.variant)
        trykk("I dag")
        assertTrue("I dag viser den nye mengden", finnes("av 3,55 l", substring = true))
    }

    @Test
    fun soft_fortsetter_nar_en_dag_glipper() {
        startMed(Data(regler = Regler.SOFT, start = idag.minusDays(3)))
        rule.setContent { Hard75Tema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("Start er urørt", idag.minusDays(3), data().start)
        assertTrue(finnes("Dag 4 av 75"))
        assertTrue(data().tidligere.isEmpty())
    }

    @Test
    fun hard_starter_pa_nytt_og_kan_angres() {
        val gammel = idag.minusDays(3)
        startMed(Data(regler = Regler.HARD, start = gammel))
        rule.setContent { Hard75Tema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("Ny start fra i dag", idag, data().start)
        assertTrue(finnes("Dag 1 av 75"))
        assertEquals(listOf(gammel), data().tidligere)

        // Angre: tilbake til den gamle starten, og de ufullførte dagene utløser ikke ny start igjen.
        Lager.nullstill(); Lager.erstatt(ctx, Data(regler = Regler.HARD, start = gammel))
        angreBoble.value = null
        sjekkGlipp(ctx, idag)
        val boble = angreBoble.value
        assertNotNull("Angre-boblen vises", boble)
        assertTrue(boble!!.tekst.contains("dag 1 igjen"))
        boble.angre()
        assertEquals(gammel, data().start)
        assertTrue(data().tidligere.isEmpty())
        sjekkGlipp(ctx, idag)
        assertEquals("Ingen ny start etter angre", gammel, data().start)
    }

    @Test
    fun forste_gang_velger_hun_variant_og_starter() {
        startMed(Data())
        rule.setContent { Hard75Tema { Hard75App() } }
        rule.waitForIdle()
        trykk("Soft")
        assertEquals("Soft", data().regler.variant)
        trykk("Start i dag")
        assertEquals(idag, data().start)
        assertTrue(finnes("Dag 1 av 75"))
        assertFalse("Soft krever ikke bilde", finnes("Dagens bilde"))
    }
}
