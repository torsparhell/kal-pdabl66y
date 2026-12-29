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
/** Tar bildene som kontrolleres. Låst for den som bygger. */
class SkjermbilderTest {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val d = LocalDate.of(2026, 12, 29)
    private val t = MinneTjener(Eksempel.innhold(d))
    private fun start() { val l = Lager(t); rule.setContent { App(l, d, Person.ANNA) }; vent("Kjøkken") }
    private fun finnes(s: String) = rule.onAllNodesWithText(s, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun vent(s: String) = rule.waitUntil(8000) { finnes(s) }
    private fun bilde(n: String) { rule.waitForIdle(); rule.onRoot().captureRoboImage("build/skjermbilder/$n.png") }
    private fun trykk(s: String) { rule.onAllNodes(hasText(s) and hasClickAction()).onFirst().performClick(); rule.waitForIdle() }
    @Test fun b1_rom() { start(); bilde("1-rom") }
    @Test fun b2_rommet() { start(); trykk("Kjøkken"); vent("Rengjøre vask"); bilde("2-rommet") }
    @Test fun b3_oppgaven() { start(); trykk("Kjøkken"); vent("Rengjøre vask"); rule.onAllNodesWithText("Rengjøre vask", useUnmergedTree = true).onFirst().performTouchInput { click() }; bilde("3-oppgaven") }
    @Test fun b4_aa_gjore() { start(); trykk("Å gjøre"); vent("Vaske toalettet"); bilde("4-aa-gjore") }
    @Test fun b5_grafer() { start(); trykk("Grafer"); vent("desember 2026"); bilde("5-grafer") }
    @Test @Config(sdk = [35], qualifiers = "w412dp-h915dp-night-xxhdpi") fun b6_rommet_moerkt() { start(); trykk("Kjøkken"); vent("Rengjøre vask"); bilde("6-rommet-moerkt") }
}
