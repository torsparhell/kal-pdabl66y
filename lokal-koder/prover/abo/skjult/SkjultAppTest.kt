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
    private val d = LocalDate.of(2027, 1, 12); private val gammel = "a1;Strøm;1299,50;2026-10-31\na2;Avis;99;2026-02-20"; private var sist: String? = null
    private fun start(t: String = gammel) { rule.setContent { App(t, d) { sist = it } }; rule.waitForIdle() }
    private fun finnes(s: String) = rule.onAllNodesWithText(s, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun vent(s: String) = rule.waitUntil(8000) { finnes(s) }
    private fun bilde(n: String) { rule.waitForIdle(); rule.onRoot().captureRoboImage("build/skjermbilder-skjult/$n.png") }
    private fun y(s: String) = rule.onAllNodesWithText(s, substring = true, useUnmergedTree = true).fetchSemanticsNodes().first().boundsInRoot.top
    private fun trykk(s: String) { rule.onAllNodes(hasText(s) and hasClickAction()).onFirst().performClick(); rule.waitForIdle() }
    private fun fyll(pris: String) { trykk("Nytt abonnement"); vent("Lagre abonnementet"); rule.onAllNodes(hasSetTextAction() and hasText("Navn")).onFirst().performTextInput("Musikk"); rule.onAllNodes(hasSetTextAction() and hasText("Pris")).onFirst().performTextInput(pris) }
    @Test fun s8_liste() { start(); vent("Strøm"); bilde("1-liste"); assertTrue("sum", finnes("Denne måneden: 1 398,50 kr")); assertTrue("dato", finnes("Trekkes 31. januar")); assertTrue("rekkefølge", y("Avis") < y("Strøm")) }
    @Test fun s9_tom() { start(""); vent("Ingen abonnementer ennå"); bilde("2-tom") }
    @Test fun s10_nytt() { start(""); fyll("119,50"); bilde("3-nytt"); trykk("Lagre abonnementet"); vent("Trekkes 12. januar"); val a = Lagring.les(sist!!).single(); assertEquals(listOf("Musikk", 11950, d), listOf(a.navn, a.prisOre, a.start)) }
    @Test fun s10_tull_krasjer_ikke() { start(""); fyll("abc"); trykk("Lagre abonnementet"); assertTrue(sist == null || Lagring.les(sist!!).isEmpty()) }
    @Test fun s11_stopp_og_angre() { start(); vent("Avis"); rule.onNodeWithContentDescription("Stopp Avis").performClick(); vent("Angre"); bilde("4-stoppet"); assertEquals(d, Lagring.les(sist!!).first { it.id == "a2" }.stoppet); trykk("Angre"); rule.waitUntil(8000) { Lagring.les(sist!!).first { it.id == "a2" }.stoppet == null }; vent("Avis") }
}
