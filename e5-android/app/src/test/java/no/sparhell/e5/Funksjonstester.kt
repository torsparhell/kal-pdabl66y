package no.sparhell.e5

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.hasText
import org.junit.Assert.assertNull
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
 * Funksjonstester: trykker seg gjennom appen slik hun gjør. Kjøres før hvert bygg (.github/workflows/e5-android.yml).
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
        Lager.nullstill(); Lager.slettFil(ctx, "test"); Sky.glem(ctx, "test"); no.sparhell.felles.angreBoble.value = null
        ctx.getSharedPreferences("varsel", Context.MODE_PRIVATE).edit().clear().commit()
        ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE).edit().putBoolean("spurt", true).commit()
        Klokke.naa = { java.time.Instant.parse("2027-01-20T09:00:00Z") }
        Oppdatering.nyVersjon.value = null; Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
        nettForTest = { metode, _, _ -> if (metode == "GET") 200 to "[]" else 201 to "[{}]" }
    }

    @After fun ferdig() { nettForTest = null; Klokke.naa = { java.time.Instant.now() } }

    private fun start() { rule.setContent { ElisabethTema { SkjulForSkjermbilde { NyApp() } } }; rule.waitForIdle() }
    private fun finnes(tekst: String) = rule.onAllNodesWithText(tekst, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun appen_starter_og_innstillingene_apnes() {
        start()
        assertEquals("e5", AppInfo.nokkel)
        assertTrue("Claude-knappen mangler", finnes("Claude")); assertTrue("Skallet er ikke borte", !AppInfo.tomApp && !finnes("Appen din lages nå"))
        assertTrue("Tomtilstanden mangler", finnes("Ingen planter ennå"))
        rule.onNodeWithContentDescription("Innstillinger").performClick()
        rule.waitForIdle()
        assertTrue("Kontoen vises ikke", finnes("test@eksempel.no"))
        rule.onNodeWithContentDescription("Tilbake").performClick()
        rule.waitForIdle()
        assertTrue("Kom ikke tilbake", finnes("Claude"))
    }

    // ── Testhage: vanning av planter. Alle navn og tall er oppdiktet. ──
    private class Konto2(var e5: org.json.JSONObject? = null) {
        private var nr = 0; private var tid = "t0"
        @Synchronized fun svar(m: String, sti: String, body: String?): Pair<Int, String> {
            if (sti.startsWith("/rest/v1/trening_data") && (m != "GET" || "app=eq.e5" in sti)) {
                if (m == "GET") return 200 to (if (e5 == null) "[]" else org.json.JSONArray().put(org.json.JSONObject().put("data", e5).put("oppdatert", tid)).toString())
                e5 = org.json.JSONObject(body!!).getJSONObject("data"); tid = "e${++nr}"; return 201 to "[{}]"
            }
            return if (m == "GET") 200 to "[]" else 201 to "[{}]"
        }
    }
    private fun medKonto(e5: org.json.JSONObject? = null) = Konto2(e5).also { k -> nettForTest = k::svar }
    private fun data() = Lager.last(ctx)
    private fun plante(navn: String) = data().aktive.single { it.navn == navn }
    private fun idag() = Klokke.idag()
    private fun lag(navn: String, dager: Int, sist: java.time.LocalDate? = null) { val id = nyId(); Handling.lagre(ctx, id, navn, dager); if (sist != null) Lager.endre(ctx) { d -> d.copy(planter = d.planter.map { if (it.id == id) it.copy(sistVannet = sist, endret = stempel()) else it }) } }
    private fun send() = kotlinx.coroutines.runBlocking { Sky.sendAlt(ctx) }
    private fun trykk(tekst: String) {
        val n = rule.onNode(androidx.compose.ui.test.hasText(tekst) and androidx.compose.ui.test.hasClickAction() and androidx.compose.ui.test.hasSetTextAction().not())
        runCatching { n.performScrollTo() }
        n.performClick(); rule.waitForIdle()
    }
    private fun trykkPaa(beskrivelse: String) { rule.onNodeWithContentDescription(beskrivelse).performClick(); rule.waitForIdle() }
    private fun skriv(navn: String, tekst: String) {
        val f = rule.onNode(androidx.compose.ui.test.hasText(navn, substring = true) and androidx.compose.ui.test.hasSetTextAction())
        f.performTextReplacement(tekst); rule.waitForIdle()
    }
    private fun rekkefolge(vararg navn: String): List<String> {
        val y = navn.associateWith { n -> rule.onAllNodesWithText(n, useUnmergedTree = true).fetchSemanticsNodes().first().positionInRoot.y }
        return navn.sortedBy { y[it] }
    }

    @Test
    fun ny_plante_legges_inn_med_navn_og_dager_og_lagres_i_kontoen() {
        val k = medKonto(); start()
        trykkPaa("Ny plante"); skriv("Navn", "Testplante A"); skriv("Dager", "5"); trykk("Lagre")
        assertTrue(finnes("Testplante A")); assertTrue(finnes("Hver 5. dag"))
        val p = plante("Testplante A"); assertEquals(5, p.dagerMellom); assertNull(p.sistVannet)
        assertTrue(send()); assertEquals("Testplante A", k.e5!!.getJSONArray("planter").getJSONObject(0).getString("navn"))
    }

    @Test
    fun plante_uten_navn_eller_med_ugyldig_antall_dager_kan_ikke_lagres() {
        medKonto(); start();
        trykkPaa("Ny plante")
        rule.onNode(androidx.compose.ui.test.hasText("Lagre") and androidx.compose.ui.test.hasClickAction()).assertIsNotEnabled()
        skriv("Navn", "Testplante A"); skriv("Dager", "0")
        rule.onNode(androidx.compose.ui.test.hasText("Lagre") and androidx.compose.ui.test.hasClickAction()).assertIsNotEnabled()
        assertTrue(finnes("mellom 1 og 365")); assertTrue(data().aktive.isEmpty())
    }

    @Test
    fun forsiden_viser_den_som_trenger_vann_forst_og_hver_plante_har_knappen_vannet_na() {
        medKonto(); val i = idag()
        lag("Testplante C", 7, i.minusDays(1)); lag("Testplante A", 3, i.minusDays(5)); lag("Testplante B", 10, i.minusDays(2)); lag("Testplante D", 2)
        start()
        // A er 2 dager over tiden, D er ikke vannet ennå (i dag), C er vannet for 1 dag siden (om 6 dager), B (om 8 dager)
        assertEquals(listOf("Testplante A", "Testplante D", "Testplante C", "Testplante B"), rekkefolge("Testplante A", "Testplante B", "Testplante C", "Testplante D"))
        assertEquals(4, rule.onAllNodesWithText("Vannet nå", useUnmergedTree = true).fetchSemanticsNodes().size)
        assertTrue(finnes("Skulle vært vannet for 2 dager siden")); assertTrue(finnes("Ikke vannet ennå")); assertTrue(finnes("Vannes om 6 dager"))
    }

    @Test
    fun vannet_na_setter_dagen_flytter_planten_nedover_og_kan_angres() {
        val k = medKonto(); val i = idag()
        lag("Testplante A", 3, i.minusDays(5)); lag("Testplante B", 2, i.minusDays(1))
        start()
        assertEquals(listOf("Testplante A", "Testplante B"), rekkefolge("Testplante A", "Testplante B"))
        rule.onAllNodes(androidx.compose.ui.test.hasText("Vannet nå") and androidx.compose.ui.test.hasClickAction())[0].performClick(); rule.waitForIdle()
        assertEquals(i, plante("Testplante A").sistVannet); assertTrue(finnes("Vannes om 3 dager"))
        assertEquals(listOf("Testplante B", "Testplante A"), rekkefolge("Testplante A", "Testplante B"))
        rule.waitUntil(10_000) { finnes("Testplante A er vannet") }
        trykk("Angre"); assertEquals(i.minusDays(5), plante("Testplante A").sistVannet)
        assertTrue(send()); assertEquals(2, k.e5!!.getJSONArray("planter").length())
    }

    @Test
    fun plante_kan_endres_og_slettes_med_angre() {
        medKonto(); lag("Testplante A", 3); start()
        trykk("Testplante A"); skriv("Navn", "Testplante B"); skriv("Dager", "9"); trykk("Lagre")
        assertEquals(9, plante("Testplante B").dagerMellom); assertTrue(finnes("Hver 9. dag"))
        trykk("Testplante B"); trykk("Slett planten"); rule.waitUntil(10_000) { finnes("Testplante B er slettet") }
        assertTrue(data().aktive.isEmpty()); assertTrue(finnes("Ingen planter ennå"))
        trykk("Angre"); assertEquals(1, data().aktive.size)
    }

    @Test
    fun varselet_kommer_bare_nar_noe_trenger_vann_og_klokkeslettet_velges_selv() {
        medKonto(); val i = idag(); lag("Testplante A", 7, i); lag("Testplante B", 3, i.minusDays(4))
        org.robolectric.Shadows.shadowOf(ctx as android.app.Application).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        val nm = org.robolectric.Shadows.shadowOf(ctx.getSystemService(android.app.NotificationManager::class.java))
        fun kjor() = kotlinx.coroutines.runBlocking { androidx.work.testing.TestListenableWorkerBuilder<VarselJobb>(ctx).build().doWork() }
        kjor(); val v = nm.allNotifications.single()
        assertEquals("En plante trenger vann", v.extras.getString("android.title")); assertEquals("Testplante B", v.extras.getString("android.text"))
        ctx.getSystemService(android.app.NotificationManager::class.java).cancelAll(); Handling.vannet(ctx, plante("Testplante B").id, i); kjor(); assertTrue("Ingenting trenger vann", nm.allNotifications.isEmpty())
        ctx.getSystemService(android.app.NotificationManager::class.java).cancelAll(); VarselValg.settPaa(ctx, false); Lager.endre(ctx) { d -> d.copy(planter = d.planter.map { it.copy(sistVannet = i.minusDays(30), endret = stempel()) }) }
        kjor(); assertTrue("Varselet er slått av", nm.allNotifications.isEmpty())
        // Klokkeslettet: første kl. 07:30 når klokka er 08:00 lokal tid er neste dag, ellers samme dag
        val naa = java.time.ZonedDateTime.of(2027, 1, 20, 8, 0, 0, 0, java.time.ZoneId.of("Europe/Oslo"))
        assertEquals(java.time.Duration.ofMinutes(60).toMillis() + 1000, VarselJobb.ventMs(naa, 9 * 60))
        assertEquals(java.time.Duration.ofHours(23).plusMinutes(30).toMillis() + 1000, VarselJobb.ventMs(naa, 7 * 60 + 30))
    }

    @Test
    fun klokkeslett_og_varsel_stilles_i_innstillingene() {
        medKonto(); start(); trykkPaa("Innstillinger")
        assertTrue(finnes("Varsel når noe trenger vann")); assertTrue(finnes("08:00"))
        trykk("Klokkeslett"); assertTrue(finnes("Klokkeslett for varsel"))
        trykk("Lagre klokkeslettet"); assertTrue(finnes("Varsel når noe trenger vann"))
        assertEquals(8 * 60, VarselValg.minutt(ctx))
        VarselValg.settMinutt(ctx, 19 * 60 + 15); assertEquals("19:15", VarselValg.tekst(VarselValg.minutt(ctx)))
        trykk("Varsel når noe trenger vann"); assertTrue(!VarselValg.paa(ctx))
        trykk("Varsel når noe trenger vann"); assertTrue(VarselValg.paa(ctx))
    }

    @Test
    fun to_telefoner_slas_sammen_og_slett_alle_dataene_tommer_kontoen() {
        val annen = Json.tilJson(Data(listOf(Plante("annen", "Testplante B", 4, null, 5, 5)))).put("framtid", "beholdes")
        val k = medKonto(annen); lag("Testplante A", 3); assertTrue(send())
        assertEquals("beholdes", k.e5!!.getString("framtid")); assertEquals(2, Json.fraJson(k.e5!!).aktive.size)
        start(); trykkPaa("Innstillinger"); trykk("Slett alle dataene mine"); trykk("Slett alle plantene")
        rule.waitUntil(10_000) { data().planter.isEmpty() }
        assertEquals(0, k.e5!!.getJSONArray("planter").length()); assertTrue(k.e5!!.getLong("slettetAlt") > 0)
    }

    @Test
    fun fellesmodulen_er_koblet_paa_i_den_ferdige_appen() {
        assertTrue(!AppInfo.tomApp); assertTrue(no.sparhell.felles.Skjul.iDenneAppen)
        assertEquals("trening-claude", AppInfo.claudeFunksjon); assertEquals(R.drawable.ic_varsel, AppInfo.varselIkon)
        assertEquals("Testhage", ctx.getString(R.string.app_navn))
    }

    @Test
    fun appen_heter_testhage_under_ikonet_i_chatten_og_pa_forsiden() {
        assertEquals("Testhage", ctx.getString(R.string.app_navn)); start()
        assertEquals("Testhage", AppInfo.navn); rule.onNode(androidx.compose.ui.test.hasText("Testhage")).assertExists()
    }

    @Test
    fun plantene_leses_fra_lagret_json_ogsa_med_ukjent_innhold() {
        val d = Json.fraJson(org.json.JSONObject("""{"planter":[{"id":"a","navn":"Testplante A","dagerMellom":0,"sistVannet":"2027-01-01"},{"navn":"uten id"}]}"""))
        assertEquals(1, d.planter.size); assertEquals(1, d.planter.single().dagerMellom)
        assertEquals("Trenger vann i dag", vannTekst(Plante("x", "A", 3, java.time.LocalDate.parse("2027-01-17")), java.time.LocalDate.parse("2027-01-20")))
        assertEquals("Vannes i morgen", vannTekst(Plante("x", "A", 3, java.time.LocalDate.parse("2027-01-18")), java.time.LocalDate.parse("2027-01-20")))
    }

    // ── Den tomme appen (23.12.2026): prøver fellesmodulen. Selve skallet er byttet ut med innholdet. ──
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun helhet_skjermbilder() {
        fun bilde(n: String) { rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/helhet-$n.png") }
        medKonto(); val i = idag()
        start(); bilde("0-tom")
        lag("Testplante A", 3, i.minusDays(5)); lag("Testplante B", 10, i.minusDays(2)); lag("Testplante C med et ganske langt navn som ikke skal kuttes", 2)
        rule.waitForIdle(); bilde("1-forside")
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, no.sparhell.felles.Tema.LYST) }; bilde("2-forside-lys")
        trykkPaa("Ny plante"); bilde("3-ny-plante"); trykkPaa("Tilbake")
        trykkPaa("Innstillinger"); bilde("4-innstillinger"); trykk("Klokkeslett"); bilde("5-klokkeslett"); trykkPaa("Tilbake"); trykkPaa("Tilbake")
        trykk("Claude"); bilde("6-claude")
    }

    private fun status(s: String?) { nettForTest = { m, sti, _ -> if (sti.startsWith("/rest/v1/rpc/elisabeth_app_status")) 200 to (if (s == null) "null" else """{"navn":"Testapp A","status":"$s"}""") else if (m == "GET") 200 to "[]" else 201 to "[{}]" } }
    private fun varsler(paa: Boolean) = org.robolectric.Shadows.shadowOf(ctx.getSystemService(android.app.NotificationManager::class.java)).setNotificationsEnabled(paa)
    private fun visStart() { rule.setContent { ElisabethTema { no.sparhell.felles.Startskjerm() } }; rule.waitForIdle() }
    private fun vent(t: String) { rule.waitUntil(10_000) { finnes(t) } }
    private fun tilstand(navn: String, t: String) = rule.onNode(androidx.compose.ui.test.hasText(navn) and androidx.compose.ui.test.SemanticsMatcher.expectValue(androidx.compose.ui.semantics.SemanticsProperties.StateDescription, t)).assertExists()

    /** Med varslene på, og med dobbelt så stor skrift. */
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun tom_app_med_varsler_paa_og_stor_skrift() {
        varsler(true); status("lages"); var skrift by androidx.compose.runtime.mutableStateOf(1f)
        rule.setContent {
            val d = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(d.density, skrift)) { ElisabethTema { no.sparhell.felles.Startskjerm() } }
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
