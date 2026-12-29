package no.sparhell.hjem

import androidx.compose.ui.graphics.Color
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

/** Kontrollrunden 26.12.2026: «Sett» og svart strek skal virke som på iPhone og Mac. Oppdiktede beskjeder. */
@RunWith(AndroidJUnit4::class)
@org.robolectric.annotation.Config(sdk = [35])
class SettOgStrekTest {
    private fun beskjed(id: String, til: String, sett: String? = null) =
        Beskjed(id, "Kari", til, "Hei", null, sett, "2026-12-26T10:00:00Z")

    @Test
    fun bareBeskjederPaaSkjermenMerkesSett() {
        val alle = listOf(beskjed("a", "Ola"), beskjed("b", "Ola"), beskjed("c", "Ola", sett = "2026-12-26T10:05:00Z"), beskjed("d", "Kari"))
        val tilMeg = { b: Beskjed -> b.til == "Ola" }
        assertEquals("ingenting på skjermen: ingenting merkes", emptyList<String>(), skalMerkesSett(alle, emptySet(), emptySet(), tilMeg))
        assertEquals("bare den som vises, er ulest og er til meg", listOf("a"), skalMerkesSett(alle, setOf("a", "c", "d"), emptySet(), tilMeg))
        assertEquals("ikke to ganger", emptyList<String>(), skalMerkesSett(alle, setOf("a"), setOf("a"), tilMeg))
    }

    @Test
    fun svartStrekErHvitPaaMorkFlate() {
        assertEquals(Color.White, strekFarge("#000000", mork = true))
        assertEquals(Color.White, strekFarge("1C1C1E", mork = true))
        assertEquals(farge("#000000"), strekFarge("#000000", mork = false))
        assertEquals(farge("#FF2D55"), strekFarge("#FF2D55", mork = true))
    }
}
