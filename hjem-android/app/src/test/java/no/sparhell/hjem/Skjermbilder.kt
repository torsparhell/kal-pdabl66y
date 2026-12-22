package no.sparhell.hjem

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Card
import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasScrollToNodeAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasText
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import com.github.takahirom.roborazzi.captureRoboImage
import com.github.takahirom.roborazzi.captureScreenRoboImage
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.runBlocking
import no.sparhell.handlefelles.HandleLager
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.Instant
import java.time.LocalDate
import java.time.temporal.ChronoUnit

/** Skjermene med OPPDIKTEDE data. Kilden er FalskKilde: ingenting hentes, og ingenting i huset styres. */
@RunWith(AndroidJUnit4::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Skjermbilder {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()

    private class Hus : HjemmeKilde by FalskKilde() {
        var spiller = false
        override suspend fun innstillinger(ider: List<String>) = JSONArray()
            .put(JSONObject().put("id", "ha-standard").put("data", JSONObject().put("musikk", "media_player.stue")))
            .put(JSONObject().put("id", "sparemal").put("data", JSONObject().put("mal", JSONArray()
                .put(Sparemal("m1", "Sommerferie", "1", 40000.0, LocalDate.now().plusDays(200).toString()).tilJson())
                .put(Sparemal("m2", "Platting", "2", 60000.0, null).tilJson()))))
        override suspend fun haStatus(): JSONObject {
            fun e(id: String, n: String, s: String, vararg a: Pair<String, Any>) = JSONObject().put("id", id).put("navn", n).put("state", s).put("attr", JSONObject(a.toMap()))
            return JSONObject().put("entiteter", JSONArray(listOf(
                e("light.stue", "Stue", "on"), e("light.kjokken", "Kjøkken", "on", "brightness" to 153), e("light.spisebord", "Spisebord", "off"),
                e("light.bad", "Bad", "off"), e("light.gang", "Gang", "on"), e("light.soverom", "Lampen ved vinduet på soverommet", "off"),
                e("vacuum.v", "Støvsuger", if (spiller) "cleaning" else "docked", "battery_level" to 100),
                if (spiller) e("media_player.stue", "Stue", "playing", "media_title" to "En oppdiktet sang", "media_artist" to "Eksempelbandet", "volume_level" to 0.4)
                else e("media_player.stue", "Stue", "idle"))))
        }
        override suspend fun sparing(): JSONObject = JSONObject().put("kontoer", JSONArray()
            .put(JSONObject().put("id", "1").put("navn", "Feriekonto").put("saldo", 24800)).put(JSONObject().put("id", "2").put("navn", "Buffer").put("saldo", 31000)))
            .put("historikk", JSONArray((52 downTo 0).map { n -> val v = 55800 - n * 610 + (n % 5) * 400
                JSONObject().put("dato", LocalDate.now().minusWeeks(n.toLong()).toString()).put("sum", v).put("kontoer", JSONObject().put("1", v * 0.44).put("2", v * 0.56)) }))
    }
    private val hus = Hus()

    @Before fun oppsett() {
        // Vanlige innstillinger i stedet for Android Keystore, som ikke finnes i testen. «refresh» gjør at forsiden vises.
        val p = ctx.getSharedPreferences("test", Context.MODE_PRIVATE)
        p.edit().clear().putString("refresh", "oppdiktet")
            .putString("cache-sted", """{"lat":0.0,"lon":0.0,"navn":"Eksempel"}""")
            .putString("cache-liste", JSONArray().put(JSONObject().put("id", "l1").put("liste", "huske").put("tekst", "Hent pakken på Coop").put("frist", LocalDate.now().toString()).put("done", false).put("created_at", "2026-01-01T10:00:00Z")).toString())
            .putString("cache-beskjed", JSONArray().put(JSONObject().put("id", "b1").put("fra", "Tor").put("til", "Alle").put("tekst", "Jeg handler på vei hjem").put("created_at", Instant.now().toString())).toString())
            .commit()
        for (f in listOf("prefs", "hemmelig")) Api::class.java.getDeclaredField(f).apply { isAccessible = true }.set(Api, p)
        HandleLager.init(ctx)
    }

    private fun modell(hvem: String, visning: String): HjemModell {
        // Settes før modellen lages: settHvem/settVisning ville hentet fra den ekte kilden
        Api.prefs.edit().putString("hvem", hvem).putString("visning", visning).commit()
        val m = HjemModell()
        val t = Instant.now().truncatedTo(ChronoUnit.HOURS)
        m.vaer = Vaer(System.currentTimeMillis(), 0.0, 0.0, (0L..20L).map { VaerTime(t.plusSeconds(it * 3600), -2.0 - it % 4, 3.0, "partlycloudy_day", 0.0) })
        // Den ekte modellen, men med det oppdiktede huset under
        val d = HjemmeData(CoroutineScope(Dispatchers.Main), hus, { _, _, _, _ -> })
        runBlocking { d.hent() }
        HjemModell::class.java.getDeclaredField("hjemme").apply { isAccessible = true }.set(m, d)
        return m
    }
    private fun vis(m: HjemModell) { rule.setContent { HjemTema(m.erEink) { HjemApp(m) } }; rule.waitForIdle() }
    private fun bilde(navn: String) { rule.waitForIdle(); rule.onRoot().captureRoboImage("build/skjermbilder/$navn.png") }
    private fun rull(t: String) = rule.onAllNodes(hasScrollToNodeAction()).onFirst().performScrollToNode(hasText(t))

    @Test fun torSerHjemmeOgSidene() {
        vis(modell("Tor", "auto")); bilde("01-forside")
        rull("Sparing"); bilde("02-forside-nederst")
        rule.onNodeWithText("3 lys på").assertExists(); rule.onNodeWithText("Sommerferie 62 %").assertExists()
        rule.onNodeWithText("Huset").performClick(); bilde("03-huset")
        rule.onNodeWithText("Alle av").assertExists(); rule.onNodeWithText("I laderen · 100 %").assertExists()
        rule.onNodeWithContentDescription("Tilbake").performClick(); rule.waitForIdle()
        rule.onNodeWithText("Hjemme").assertExists()   // forsiden er der han var
        rule.onNodeWithText("Sparing").performClick(); bilde("04-sparing")
        rull("Sparemål"); bilde("05-sparing-nederst")
        rule.onNodeWithContentDescription("Endre Sommerferie").performClick(); rule.waitForIdle()
        captureScreenRoboImage("build/skjermbilder/06-sparemal.png")
        rule.onNodeWithText("Endre sparemål").assertExists()
    }

    @Test fun husetNaarNoeSpilles() {
        hus.spiller = true
        vis(modell("Tor", "auto")); rull("Sparing"); rule.onNodeWithText("Huset").performClick(); rull("Musikk"); bilde("07-huset-spiller")
        rule.onNodeWithText("Send hjem").assertExists(); rule.onNodeWithText("Pause").assertExists()
    }

    @Test @Config(qualifiers = "w412dp-h915dp-night-xxhdpi") fun husetMorkt() {
        vis(modell("Tor", "auto")); rull("Sparing"); rule.onNodeWithText("Huset").performClick(); bilde("08-huset-morkt")
    }

    @Test fun elisabethSerIkkeHusetEllerSparing() {
        vis(modell("Elisabeth", "auto")); bilde("09-elisabeth")
        for (t in listOf("Hjemme", "Huset", "Sparing", "Kalenderen")) rule.onAllNodesWithText(t).assertCountEquals(0)
        rull("Handleliste"); bilde("10-elisabeth-nederst")
        for (t in listOf("Hjemme", "Huset", "Sparing")) rule.onAllNodesWithText(t).assertCountEquals(0)
    }

    @Test @Config(qualifiers = "w1280dp-h900dp-land-mdpi") fun einkErSomFor() {
        vis(modell("Tor", "eink")); bilde("11-eink")
        for (t in listOf("Hjemme", "Huset", "Sparing", "Kalenderen")) rule.onAllNodesWithText(t).assertCountEquals(0)
    }

    @Test @Config(qualifiers = "w700dp-h1000dp-mdpi") fun veggskjermErSomFor() {
        vis(modell("Tor", "vegg")); bilde("12-vegg")
        for (t in listOf("Hjemme", "Huset", "Sparing", "Kalenderen")) rule.onAllNodesWithText(t).assertCountEquals(0)
    }

    @Test fun kalenderrader() {
        val naa = LocalDate.now().atTime(12, 0).atZone(java.time.ZoneId.systemDefault()).toInstant()
        val h = listOf(Hendelse("Middag", naa.plusSeconds(5 * 3600), naa.plusSeconds(6 * 3600), false, 0xFF2F5D8A.toInt()),
            Hendelse("Pynte juletreet", naa.plusSeconds(26 * 3600), naa.plusSeconds(27 * 3600), false, 0xFF1E7D3C.toInt()))
        rule.setContent { HjemTema(false) { Card { Column { KalenderRader(h, naa) } } } }
        bilde("13-kalenderrader")
        rule.onNodeWithText("17:00").assertExists(); rule.onNodeWithText("i morgen").assertExists()
    }
}
