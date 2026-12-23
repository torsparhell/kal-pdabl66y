package no.sparhell.APPID

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.test.core.app.ApplicationProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import no.sparhell.felles.AppInfo
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.SkjulForSkjermbilde
import no.sparhell.felles.nettForTest
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

/**
 * Funksjonstester: trykker seg gjennom appen slik hun gjør. Kjøres før hvert bygg (.github/workflows/APPID-android.yml).
 * Bare OPPDIKTEDE data og falske svar – ingen nett, ingen database.
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        settOppAppInfo(ctx)
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("id", "test").putString("epost", "test@eksempel.no")
            .putString("access", "falsk").putLong("utloper", Long.MAX_VALUE).commit()
        FellesTema.glem(ctx)
        no.sparhell.felles.TomApp.glem(ctx); no.sparhell.felles.Chat.meldinger.value = emptyList()
        Konto.init(ctx)
        Oppdatering.nyVersjon.value = null; Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
        nettForTest = { metode, _, _ -> if (metode == "GET") 200 to "[]" else 201 to "[{}]" }
    }

    @After fun ferdig() { nettForTest = null }

    private fun start() { rule.setContent { ElisabethTema { SkjulForSkjermbilde { NyApp() } } }; rule.waitForIdle() }
    private fun finnes(tekst: String) = rule.onAllNodesWithText(tekst, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun appen_starter_og_innstillingene_apnes() {
        start()
        assertEquals("APPID", AppInfo.nokkel)
        assertTrue("Claude-knappen mangler", finnes("Claude"))
        rule.onNodeWithContentDescription("Innstillinger").performClick()
        rule.waitForIdle()
        assertTrue("Kontoen vises ikke", finnes("test@eksempel.no"))
        rule.onNodeWithContentDescription("Tilbake").performClick()
        rule.waitForIdle()
        assertTrue("Kom ikke tilbake", finnes("Claude"))
    }

    // ── Den tomme appen (23.12.2026). «tom_app_i_skallet» tas bort når innholdet lages, resten prøver fellesmodulen og blir stående. ──
    private fun status(s: String?) { nettForTest = { m, sti, _ -> if (sti.startsWith("/rest/v1/rpc/elisabeth_app_status")) 200 to (if (s == null) "null" else """{"navn":"Testapp A","status":"$s"}""") else if (m == "GET") 200 to "[]" else 201 to "[{}]" } }
    private fun varsler(paa: Boolean) = org.robolectric.Shadows.shadowOf(ctx.getSystemService(android.app.NotificationManager::class.java)).setNotificationsEnabled(paa)
    private fun visStart() { rule.setContent { ElisabethTema { no.sparhell.felles.Startskjerm() } }; rule.waitForIdle() }
    private fun vent(t: String) { rule.waitUntil(10_000) { finnes(t) } }
    private fun tilstand(navn: String, t: String) = rule.onNode(androidx.compose.ui.test.hasText(navn) and androidx.compose.ui.test.SemanticsMatcher.expectValue(androidx.compose.ui.semantics.SemanticsProperties.StateDescription, t)).assertExists()

    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun tom_app_i_skallet() {
        varsler(false); status("lages"); start(); vent("Appen din lages nå"); vent("Testapp A"); vent("Få varsel når den er klar")
        tilstand("Bestilt", "Ferdig"); tilstand("Lages", "Pågår"); tilstand("Klar", "Ikke ennå")
        val bilde = { navn: String -> rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/$navn.png") }
        val sett = { s: String -> status(s); kotlinx.coroutines.runBlocking { no.sparhell.felles.TomApp.hent(ctx) }; vent(if (s == "klar") "Appen din er klar" else "Appen din lages nå") }
        val eget = no.sparhell.felles.Fargetema.valgt.value
        for ((navn, tema) in listOf("mork" to eget, "lys" to no.sparhell.felles.Tema.LYST)) {
            rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, tema) }
            for (s in listOf("bestilt", "lages", "kontroll", "sendes", "klar")) { sett(s); bilde("tom-app-$navn-$s") }
        }
        vent("Åpne Google Play")
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, eget) }
        assertEquals("Navnet i chatten og varslene er hennes", "Testapp A", AppInfo.navn)
    }

    /** Med varslene på, og med dobbelt så stor skrift. */
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun tom_app_med_varsler_paa_og_stor_skrift() {
        varsler(true); status("lages"); var skrift by androidx.compose.runtime.mutableStateOf(1f)
        rule.setContent {
            val d = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(d.density, skrift)) { ElisabethTema { NyApp() } }
        }
        vent("Du får et varsel når den er klar."); rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/tom-app-varsler-paa.png")
        rule.runOnUiThread { skrift = 2f }; rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/tom-app-stor-skrift.png")
    }

    @Test
    fun tom_app_stegene_og_ukjent_steg() {
        visStart()
        for ((s, pagar) in listOf("bestilt" to null, "lages" to "Lages", "kontroll" to "Kontrolleres", "sendes" to "Klar", "noe nytt" to "Lages")) {
            status(s); kotlinx.coroutines.runBlocking { no.sparhell.felles.TomApp.hent(ctx) }; vent("Appen din lages nå"); rule.waitForIdle()
            tilstand("Bestilt", "Ferdig"); pagar?.let { tilstand(it, "Pågår") }
            assertTrue("Nevner tid", !finnes("minutt") && !finnes("time"))
        }
        status(null); kotlinx.coroutines.runBlocking { no.sparhell.felles.TomApp.hent(ctx) }; vent("ikke tatt i bruk")
    }

    @Test
    fun tom_app_uten_nett_huskes_det_som_er_kjent() {
        nettForTest = { _, _, _ -> -1 to "" }; visStart(); vent("Får ikke kontakt")
        status("kontroll"); rule.onNode(androidx.compose.ui.test.hasText("Prøv igjen")).performClick(); vent("Appen din lages nå")
        nettForTest = { _, _, _ -> -1 to "" }; no.sparhell.felles.TomApp.last(ctx); kotlinx.coroutines.runBlocking { no.sparhell.felles.TomApp.hent(ctx) }
        assertEquals("kontroll", no.sparhell.felles.TomApp.status.value)
    }

    @Test
    fun tom_app_varselet_sier_at_den_er_klar_og_apner_google_play() {
        val svar = """[{"id":"00000000-0000-4000-8000-000000000001","knapp":"oppdater","varsel":null,"opprettet":"2026-12-23T12:00:00Z"}]"""
        nettForTest = { m, s, _ -> if (s.startsWith("/rest/v1/trening_meldinger")) 200 to svar else if (m == "GET") 200 to "[]" else 200 to "{}" }
        org.robolectric.Shadows.shadowOf(ctx as android.app.Application).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        val foer = AppInfo.tomApp; AppInfo.tomApp = true
        try {
            ctx.getSharedPreferences("svar", Context.MODE_PRIVATE).edit().clear().commit()
            kotlinx.coroutines.runBlocking { androidx.work.testing.TestListenableWorkerBuilder<no.sparhell.felles.SvarSjekk>(ctx).build().doWork() }
            val v = org.robolectric.Shadows.shadowOf(ctx.getSystemService(android.app.NotificationManager::class.java)).allNotifications.single()
            assertEquals("Appen din er klar", v.extras.getString("android.title"))
            assertEquals("market", org.robolectric.Shadows.shadowOf(v.contentIntent).savedIntent.data?.scheme)
        } finally { AppInfo.tomApp = foer }
    }

    // ── App-ikonet hun velger i chatten (23.12.2026) ──
    private val ikonene get() = java.io.File("../../trening/tester/ikoner-lest.json").readText()
    private fun ikonchat(ikonsvar: () -> Pair<Int, String>, spurt: MutableList<String>, sendt: MutableList<String>, knapp: String? = "ikoner") {
        val svar = org.json.JSONArray().put(org.json.JSONObject().put("id", "00000000-0000-4000-8000-000000000001").put("rolle", "claude").put("lest", true).put("status", "behandlet").put("opprettet", "2026-12-23T12:00:00Z").put("knapp", knapp ?: org.json.JSONObject.NULL)
            .put("tekst", "Så gøy! Hva skal appen hete?\n\nTrykk på ikonet du liker best, eller skriv tallet: 1 Glad papirfly, 2 Papirsvane, 3 Målskive med fly. Du kan også be om tre nye, få ett av dem justert, eller la meg velge.")).toString()
        nettForTest = { m, s, b ->
            if (s.startsWith("/rest/v1/elisabeth_ikoner")) { spurt += s; ikonsvar() }
            else if (m == "GET" && s.startsWith("/rest/v1/trening_meldinger")) 200 to svar
            else if (m == "POST" && s.startsWith("/rest/v1/trening_meldinger")) { sendt += org.json.JSONObject(b!!).getString("tekst"); 201 to "" }
            else if (m == "GET") 200 to "[]" else 200 to "{}"
        }
        rule.setContent { ElisabethTema { no.sparhell.felles.ClaudeChatSkjerm(null, "Test") {} } }
        rule.waitForIdle()
    }
    private fun ikon(nr: Int) = rule.onNode(androidx.compose.ui.test.hasContentDescription("Ikon $nr: ", substring = true))
    private fun ikonFinnes(t: String) = rule.onAllNodes(androidx.compose.ui.test.hasText(t, substring = true)).fetchSemanticsNodes().isNotEmpty()

    /** Bildet av valget slik det ser ut i chatten, med en oppdiktet app. Legges ved kjøringen på prøvegrenene. */
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun skjermbilder_ikonvalg() {
        ikonchat({ 200 to ikonene }, mutableListOf(), mutableListOf())
        rule.waitUntil(10_000) { runCatching { ikon(3).assertExists() }.isSuccess }
        com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/ikonvalg-1-forslag.png")
        ikon(2).performClick(); rule.waitForIdle()
        com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/ikonvalg-2-valgt.png")
    }

    @Test
    fun ikon_velges_med_et_trykk_og_sendes_sammen_med_navnet() {
        val spurt = java.util.Collections.synchronizedList(mutableListOf<String>()); val sendt = java.util.Collections.synchronizedList(mutableListOf<String>())
        ikonchat({ 200 to ikonene }, spurt, sendt)
        rule.waitUntil(10_000) { runCatching { ikon(1).assertExists(); ikon(3).assertExists() }.isSuccess }
        assertTrue(spurt.first().contains("melding=eq.00000000-0000-4000-8000-000000000001"))
        fun trykk(nr: Int) { ikon(nr).performClick(); rule.waitForIdle() }
        trykk(1); assertTrue("Valget vises ikke", ikonFinnes("Ikon 1 er valgt"))
        trykk(1); assertTrue("Valget kan ikke tas bort", !ikonFinnes("er valgt"))
        trykk(3); trykk(2); assertTrue(ikonFinnes("Ikon 2 er valgt") && !ikonFinnes("Ikon 3 er valgt"))
        assertTrue("Sendt før hun trykket send", sendt.isEmpty())
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Testapp A"); rule.waitForIdle()
        rule.waitUntil(10_000) { runCatching { rule.onNode(androidx.compose.ui.test.hasContentDescription("Send")).assertIsEnabled() }.isSuccess }
        rule.onNodeWithContentDescription("Send").performClick()
        rule.waitUntil(10_000) { sendt.size == 1 }
        assertEquals("Ikon 2. Testapp A", sendt.single())
        rule.waitUntil(10_000) { !ikonFinnes("er valgt") }
    }

    @Test
    fun ikoner_som_ikke_kan_hentes_vises_aldri_halve_og_kan_hentes_igjen() {
        val spurt = java.util.Collections.synchronizedList(mutableListOf<String>())
        var svar = 200 to org.json.JSONArray(ikonene).apply { remove(2) }.toString()
        ikonchat({ svar }, spurt, mutableListOf())
        rule.waitUntil(10_000) { ikonFinnes("Hent ikonene") }
        ikon(1).assertDoesNotExist()
        svar = 200 to ikonene; rule.onNode(androidx.compose.ui.test.hasText("Hent ikonene")).performClick()
        rule.waitUntil(10_000) { runCatching { ikon(2).assertExists() }.isSuccess }
    }

    @Test
    fun brukte_ikoner_kan_ikke_velges_og_vanlige_svar_spor_ikke_etter_ikoner() {
        val spurt = java.util.Collections.synchronizedList(mutableListOf<String>())
        val brukt = org.json.JSONArray(ikonene).apply { for (i in 0..2) getJSONObject(i).put(if (i == 1) "app" else "lukket", if (i == 1) "e1" else "2026-12-23T12:00:00Z") }.toString()
        ikonchat({ 200 to brukt }, spurt, mutableListOf())
        rule.waitUntil(10_000) { runCatching { ikon(2).assertExists() }.isSuccess }
        ikon(1).performClick(); ikon(2).performClick(); rule.waitForIdle(); assertTrue(!ikonFinnes("er valgt"))
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Ikon 2: Papirsvane, valgt")).assertExists()
    }

    @Test
    fun svar_uten_ikoner_ser_ut_som_for() {
        val spurt = java.util.Collections.synchronizedList(mutableListOf<String>())
        ikonchat({ 200 to ikonene }, spurt, mutableListOf(), knapp = "oppdater")
        rule.waitUntil(10_000) { ikonFinnes("Hva skal appen hete") }
        assertTrue("Spurte etter ikoner", spurt.isEmpty()); ikon(1).assertDoesNotExist()
    }

    /** Har hun «Samme tema i alle appene» på, følger appen det rett etter innloggingen. Ellers gjelder temaet som er valgt for appen. */
    @Test
    fun temaet_folger_det_felles_valget_ellers_appens_eget() {
        assertTrue("Høyst ti temaer", no.sparhell.felles.Tema.entries.size <= 10)
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        var felles = "[]"
        nettForTest = { m, s, _ -> if (m == "GET" && s.contains("app=eq.felles")) 200 to felles else if (m == "GET") 200 to "[]" else 201 to "[{}]" }
        val eget = AppInfo.standardTema; val annet = no.sparhell.felles.Tema.entries.first { it != eget }
        Konto.innlogget.value = null; start()
        assertEquals(eget, no.sparhell.felles.Fargetema.valgt.value)
        felles = """[{"data":{"paa":true,"tema":"${annet.name}","pynt":false,"tid":${System.currentTimeMillis()}}}]"""
        rule.runOnUiThread { Konto.init(ctx) }
        rule.waitUntil(10_000) { no.sparhell.felles.Fargetema.valgt.value == annet }
        assertTrue(FellesTema.paa.value)
    }
}
