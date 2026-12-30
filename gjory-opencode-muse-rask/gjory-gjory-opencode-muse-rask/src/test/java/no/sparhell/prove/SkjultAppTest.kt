package no.sparhell.prove
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.*
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.github.takahirom.roborazzi.captureRoboImage
import java.time.LocalDate
import org.junit.Assert.*
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class SkjultAppTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val d = LocalDate.of(2026, 12, 29)
    private val t = MinneTjener(Eksempel.innhold(d))
    private fun start() { val l = Lager(t); rule.setContent { App(l, d, Person.ANNA) }; vent("Kjøkken") }
    private fun finnes(s: String) = rule.onAllNodesWithText(s, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun vent(s: String) = rule.waitUntil(8000) { finnes(s) }
    private fun bilde(n: String) { rule.waitForIdle(); rule.onRoot().captureRoboImage("build/skjermbilder/$n.png") }
    private fun trykk(s: String) { rule.onAllNodes(hasText(s) and hasClickAction()).onFirst().performClick(); rule.waitForIdle() }
    @Test fun a_rom() { start(); for (r in listOf("Stue", "Bad", "Ute")) assertTrue(r, finnes(r)); bilde("1-rom") }
    @Test fun b_kryss_og_angre() {
        start(); trykk("Kjøkken"); vent("Rengjøre vask"); assertTrue("status", finnes("2 dager over")); bilde("2-rommet")
        val n = t.innhold.gjort.size; rule.onNodeWithContentDescription("Gjort: Rengjøre vask").performClick(); vent("Angre"); rule.waitUntil(8000) { t.innhold.gjort.size == n + 1 }; bilde("3-krysset")
        trykk("Angre"); rule.waitUntil(8000) { t.innhold.gjort.size == n }; assertTrue("angre", t.innhold.oppgaver.first { it.id == "k2" }.sistGjort in setOf(d.minusDays(9), d.minusDays(2)))
    }
    @Test fun c_tilbake() { start(); trykk("Kjøkken"); vent("Rengjøre vask"); rule.onNodeWithContentDescription("Tilbake").performClick(); vent("Stue"); trykk("Stue"); vent("Vanne planter"); rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; vent("Kjøkken") }
    @Test fun d_ny_oppgave() {
        start(); trykk("Kjøkken"); vent("Rengjøre vask"); rule.onNodeWithContentDescription("Ny oppgave").performClick(); vent("Lagre")
        rule.onAllNodes(hasSetTextAction() and (hasText("Navn") or hasContentDescription("Navn"))).onFirst().performTextInput("Pusse sølv"); bilde("4-ny"); trykk("Lagre"); rule.waitUntil(8000) { t.innhold.oppgaver.any { it.navn == "Pusse sølv" && it.romId == "k" } }
    }
    @Test fun e_oppgaven() { start(); trykk("Kjøkken"); vent("Rengjøre vask"); rule.onAllNodesWithText("Rengjøre vask", useUnmergedTree = true).onFirst().performTouchInput { click() }; rule.waitForIdle(); rule.waitUntil(8000) { rule.onAllNodes(hasSetTextAction()).fetchSemanticsNodes().isNotEmpty() }; bilde("5-oppgaven") }
    @Test fun f_aa_gjore() { start(); trykk("Å gjøre"); vent("Vaske toalettet"); assertTrue(finnes("Alle")); bilde("6-aa-gjore"); trykk("Anna"); rule.waitForIdle(); assertFalse("Bjørns tur vises hos Anna", finnes("Rengjøre vask")); assertTrue(finnes("Støvsuge stua")) }
    @Test fun g_grafer() { start(); trykk("Grafer"); vent("desember 2026"); assertTrue("Samlet", finnes("Samlet i måneden")); val g = t.innhold.gjort.filter { it.dato.year == 2026 && it.dato.monthValue == 12 }; assertTrue(finnes("Anna ${g.count { it.person == Person.ANNA }}")); assertTrue(finnes("Bjørn ${g.count { it.person == Person.BJORN }}")); bilde("7-grafer"); rule.onNodeWithContentDescription("Forrige måned").performClick(); vent("november 2026") }
}
