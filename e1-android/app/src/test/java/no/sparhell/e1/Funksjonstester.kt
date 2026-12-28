package no.sparhell.e1

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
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
 * Funksjonstester: trykker seg gjennom appen slik hun gjør. Kjøres før hvert bygg (.github/workflows/e1-android.yml).
 * Bare OPPDIKTEDE data og falske svar – ingen nett, ingen database.
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val naa = java.time.Instant.parse("2027-01-20T11:30:00Z")
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        settOppAppInfo(ctx); Lager.nullstill(); Lager.glem(ctx, "test"); Valg.glem(ctx); Valg.settMork(ctx, false); Klokke.naa = { naa }; no.sparhell.felles.angreBoble.value = null
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("id", "test").putString("epost", "test@eksempel.no")
            .putString("access", "falsk").putLong("utloper", Long.MAX_VALUE).commit()
        FellesTema.glem(ctx)
        no.sparhell.felles.TomApp.glem(ctx); no.sparhell.felles.Chat.meldinger.value = emptyList()
        Konto.init(ctx)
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
        assertEquals("e1", AppInfo.nokkel)
        assertTrue("Claude-knappen mangler", finnes("Claude"))
        rule.onNode(androidx.compose.ui.test.hasText("Innstillinger") and androidx.compose.ui.test.hasClickAction()).performClick()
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

    // ── Gjøry (28.12.2026). Bare oppdiktede data. ──
    private val idag get() = Klokke.idag()
    private val sendt = java.util.Collections.synchronizedList(mutableListOf<Triple<String, String, String?>>())
    private fun g(o: String, dager: Long, p: String = "a", innsats: Int = 1, nr: Int = 0) = Gjort("g-$o-$dager-$nr", o, p, naa.minusSeconds(dager * 86400 + nr * 600), innsats)
    private fun prove() = Data(
        listOf(Person("a", "Anne", "flaggermus", "#C5B2EE", 1), Person("b", "Bo", "maane", "#F0B99F", 2)),
        listOf("kjokken" to "Kjøkken", "stue" to "Stue", "spisestue" to "Spisestue", "bibliotek" to "Bibliotek", "soverom" to "Soverom", "spillrom" to "Spillrom", "bad" to "Bad", "gang" to "Gang",
            "inngang" to "Inngang", "vaskerom" to "Vaskerom", "kjeller" to "Kjeller", "hage" to "Hage", "hus" to "Hele huset", "annet" to "Bod").mapIndexed { i, (t, n) -> Rom("r$i", n, t, i) },
        listOf(Oppgave("opp", "r0", "Ta oppvasken", NAR_SOM_HELST), Oppgave("vask", "r0", "Rengjøre vasken", hver = 7, innsats = 2, paOmgang = true, tur = "b"),
            Oppgave("benk", "r0", "Tørke benker", hver = 3), Oppgave("ovn", "r0", "Vaske ovnen", hver = 2, enhet = "maneder", innsats = 3), Oppgave("stov", "r1", "Tørke støv", hver = 10, hvem = listOf("a")),
            Oppgave("gress", "r11", "Klippe gresset", hver = 2, enhet = "uker", maneder = listOf(5, 6, 7, 8))) + (2..10).map { Oppgave("t$it", "r$it", "Oppgave $it", hver = 5) },
        listOf(g("vask", 20, "b", 2), g("vask", 31, "a", 2), g("vask", 45, "b", 2), g("benk", 3), g("ovn", 10, "a", 3), g("stov", 12), g("opp", 1, "b"), g("opp", 1, "a", nr = 1), g("opp", 5, "a"), g("t2", 6, "b", 3)) + (3..10).map { g("t$it", it.toLong()) },
        Oppsett(), "b")
    private fun visMed(d: Data = prove()) {
        nettForTest = { m, sti, b -> sendt += Triple(m, sti, b); if (sti.contains("gjory_medlemmer")) 500 to "" else if (m == "GET") 200 to "[]" else 201 to "" }
        sendt.clear(); Lager.erstatt(ctx, d); start()
    }
    private fun data() = Lager.data.value!!
    private fun trykk(t: String) { val n = rule.onAllNodesWithText(t).let { it[0] }; runCatching { n.performScrollTo() }; n.performClick(); rule.waitForIdle() }
    private fun trykkB(t: String) { rule.onNodeWithContentDescription(t).also { runCatching { it.performScrollTo() } }.performClick(); rule.waitForIdle() }
    private fun ventTil(f: () -> Boolean) = rule.waitUntil(10_000) { f() }

    @Test
    fun regnestykkene_for_frist_maaler_og_tur() {
        val d = prove(); fun s(id: String) = d.status(d.oppgave(id)!!, idag)
        assertEquals(Tilstand.OVER, s("vask").tilstand); assertEquals("13 dager over", statusTekst(s("vask"))); assertEquals(10, s("vask").ruter)
        assertEquals(Tilstand.BOR_GJORES, s("benk").tilstand); assertEquals(6, s("benk").ruter)
        assertEquals("Om 50 dager", statusTekst(s("ovn"))); assertEquals(1, s("ovn").ruter)
        assertEquals(Tilstand.UTENFOR_SESONG, s("gress").tilstand)
        assertEquals("a", d.nesteTur(d.oppgave("vask")!!, "b")); assertEquals("b", d.nesteTur(d.oppgave("vask")!!, "a"))
        assertTrue(d.gjelder(d.oppgave("vask")!!, "b") && !d.gjelder(d.oppgave("vask")!!, "a")); assertTrue(!d.gjelder(d.oppgave("stov")!!, "b"))
        assertEquals(13, d.snitt("vask"))
        val f = d.copy(oppsett = Oppsett(ferieFra = idag.minusDays(15), ferieTil = idag.minusDays(6)))
        assertEquals("Ti feriedager legges til", "3 dager over", statusTekst(f.status(f.oppgave("vask")!!, idag)))
        val over = d.copy(oppsett = Oppsett(ferier = listOf(Ferie(idag.minusDays(10), idag.minusDays(1)))))
        assertEquals("Dager over står stille i ferien, også når den er avsluttet", "3 dager over", statusTekst(over.status(over.oppgave("vask")!!, idag)))
        val naaTrengs = over.oppgave("vask")!!.copy(forfall = idag, forfallSatt = idag); assertEquals("Trengs nå virker rett etter ferien", idag, over.frist(naaTrengs, idag))
        val sommer = d.oppgave("gress")!!; assertEquals("Sesongen starter på null", Tilstand.BOR_GJORES, d.copy(historikk = listOf(g("gress", 150))).status(sommer, java.time.LocalDate.of(2027, 5, 1)).tilstand)
        assertEquals(9, d.copy(oppsett = Oppsett(noyaktighet = "rolig")).intervall(d.oppgave("vask")!!)); assertEquals(5, d.copy(oppsett = Oppsett(noyaktighet = "grundig")).intervall(d.oppgave("vask")!!))
    }

    @Test
    fun grafene_stables_og_teller_per_person_og_dag() {
        val d = prove(); val v = perDag(d, idag.withDayOfMonth(1), d.personer)
        assertEquals(1, v[0][18]); assertEquals(1, v[1][18]); assertEquals("Forrige måned er ikke med", 0, v[1][30])
        assertEquals(v.sumOf { it.sum() }, d.historikk.filter { it.tid.dato().monthValue == 1 && it.tid.dato().year == 2027 }.sumOf { it.innsats })
        val kurve = dagerSiden(listOf(idag.minusDays(5), idag.minusDays(2)), idag.minusDays(4), idag)
        assertEquals(listOf(1, 2, 3, 1, 2), kurve.map { it.first }); assertEquals(listOf(false, false, true, false, false), kurve.map { it.second })
        assertEquals(60, rundtOpp(51)); assertEquals(1500, rundtOpp(1200))
    }

    @Test
    fun krysse_av_i_rommet_lagres_bytter_tur_og_kan_angres() {
        visMed(); trykk("Kjøkken"); assertTrue(finnes("13 dager over")); assertTrue(finnes("Bo sin tur"))
        trykkB("Gjort: Rengjøre vasken")
        assertEquals(4, data().gjort("vask").size); assertEquals("b", data().gjort("vask").first().person); assertEquals("a", data().oppgave("vask")!!.tur)
        assertTrue(finnes("Anne sin tur"))
        ventTil { sendt.any { it.first == "POST" && it.second.contains("gjory_historikk") } && sendt.any { it.second.contains("gjory_oppgaver") } }
        assertTrue("Skriver til gjørelista eller Tody", sendt.none { it.second.contains("/tasks") || it.second.contains("/tody") })
        trykk("Angre"); ventTil { data().gjort("vask").size == 3 }; assertEquals("b", data().oppgave("vask")!!.tur)
        ventTil { sendt.any { it.first == "DELETE" && it.second.contains("gjory_historikk") } }
        trykkB("Gjort: Ta oppvasken"); trykkB("Gjort: Ta oppvasken"); assertEquals("Flere ganger samme dag", 5, data().gjort("opp").size)
    }

    @Test
    fun endre_oppgaven_lagres_med_en_gang() {
        visMed(); trykk("Kjøkken"); trykk("Tørke benker"); trykk("Endre")
        trykkB("Høyere tall"); assertEquals(4, data().oppgave("benk")!!.hver); trykk("uker"); assertEquals(28, data().oppgave("benk")!!.dager)
        trykkB("Mer innsats"); assertEquals(2, data().oppgave("benk")!!.innsats)
        trykk("På omgang"); assertEquals("b", data().oppgave("benk")!!.tur); trykk("Anne"); assertEquals(listOf("a"), data().oppgave("benk")!!.hvem); assertTrue(!data().oppgave("benk")!!.paOmgang)
        trykk("Bare noen måneder"); trykk("mai"); assertTrue(5 in data().oppgave("benk")!!.maneder!!)
        trykk("Notater"); rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Bruk mild såpe"); trykkB("Tilbake")
        assertEquals("Skrevet tekst mistes aldri", "Bruk mild såpe", data().oppgave("benk")!!.notat)
        trykk("Tørke benker"); trykk("Endre"); trykk("Slett"); assertEquals(null, data().oppgave("benk"))
        trykk("Angre"); ventTil { data().oppgave("benk") != null }; assertEquals("Historikken kom med", 1, data().gjort("benk").size)
    }

    @Test
    fun pause_og_trengs_naa() {
        visMed(); trykk("Kjøkken"); trykk("Vaske ovnen"); trykk("Trengs nå"); assertEquals(Tilstand.BOR_GJORES, data().status(data().oppgave("ovn")!!, idag).tilstand)
        trykk("Gjort nå"); assertEquals(null, data().oppgave("ovn")!!.forfall); trykk("Pause"); assertEquals(idag, data().oppgave("ovn")!!.pauseSiden)
        Klokke.naa = { naa.plusSeconds(5 * 86400) }; rule.runOnUiThread { Handling.pause(ctx, "ovn") }
        assertEquals("Fem dager på pause legges til", idag.plusDays(60), data().frist(data().oppgave("ovn")!!, idag))
    }

    @Test
    fun aa_gjore_filtrerer_og_bytte_person() {
        visMed(); trykk("Å gjøre"); assertTrue(finnes("Rengjøre vasken")); assertTrue("Annes oppgave vises for Bo", !finnes("Tørke støv"))
        trykk("Anne"); assertTrue(finnes("Tørke støv")); assertTrue(!finnes("Rengjøre vasken")); trykk("Alle"); trykk("Sortert: Dato"); assertTrue(finnes("Sortert: Rom"))
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Gjort: Tørke støv")).performClick(); rule.waitForIdle(); assertEquals("b", data().gjort("stov").first().person)
    }

    @Test
    fun uten_nett_ligger_endringene_i_koen_og_avvist_stopper_ikke_resten() {
        visMed(); nettForTest = { _, _, _ -> -1 to "" }
        rule.runOnUiThread { Handling.gjort(ctx, "vask") }; ventTil { Lager.antallVenter(ctx, "test") == 2 }
        Lager.nullstill(); assertEquals("Køen overlever omstart", 2, Lager.antallVenter(ctx, "test"))
        var forste = true; nettForTest = { m, _, _ -> if (m == "GET") 500 to "" else if (forste) { forste = false; 400 to "{}" } else 201 to "" }
        assertTrue(kotlinx.coroutines.runBlocking { Lager.send(ctx) }); assertEquals(0, Lager.antallVenter(ctx, "test"))
    }

    @Test
    fun faste_maneder_regnes_ut_som_i_kalenderen() {
        fun D(s: String) = java.time.LocalDate.parse(s)
        fun d(sist: String?, vararg m: Int) = Data(oppgaver = listOf(Oppgave("x", "r0", "Dekkskift", FASTE, maneder = m.toList())),
            historikk = listOfNotNull(sist?.let { Gjort("h", "x", "a", D(it).atTime(12, 0).atZone(Klokke.sone).toInstant(), 1) }))
        fun s(sist: String?, naa: String, vararg m: Int) = d(sist, *m).let { it.status(it.oppgaver[0], D(naa)) }
        assertEquals("Neste er 1. mars", 63, s("2026-10-25", "2026-12-28", 3, 10).dagerIgjen)
        assertEquals("Oktober gikk uten at den ble gjort", -58, s("2025-06-09", "2026-12-28", 4, 10).dagerIgjen)
        assertEquals("Gjort for sent teller likevel", 94, s("2026-11-19", "2026-12-28", 4, 10).dagerIgjen)
        assertEquals("Bare én måned i året", 277, s("2026-11-19", "2026-12-28", 10).dagerIgjen)
        assertEquals("Hele måneden", Tilstand.BOR_GJORES, s("2026-10-25", "2027-03-17", 3, 10).tilstand)
        assertEquals("Ny oppgave venter til måneden kommer", Tilstand.VENTER, s(null, "2026-12-28", 3).tilstand)
        assertEquals("Mar og okt", hverTekst(d(null, 3, 10).oppgaver[0]))
    }

    @Test
    fun faste_maneder_velges_i_endre_og_historikk_uten_navn_vises() {
        val d = prove(); visMed(d.copy(historikk = d.historikk + Gjort("gml", "opp", "ukjent", naa, 1)))
        trykk("Kjøkken"); trykk("Vaske ovnen"); trykk("Endre"); trykk("Faste måneder"); assertEquals(FASTE, data().oppgave("ovn")!!.type); assertEquals(listOf(idag.monthValue), data().oppgave("ovn")!!.maneder)
        trykk("Fast intervall"); assertEquals(null, data().oppgave("ovn")!!.maneder); trykkB("Tilbake"); trykkB("Tilbake")
        trykk("Gjort"); trykk("Oversikt"); assertTrue("Søylen for «Uten navn»", finnes("Uten navn"))
    }

    @Test
    fun hentingen_blar_forbi_tusen_rader() {
        fun rad(i: Int) = """{"id":"h$i","oppgave_id":"o","person":"a","tid":"2027-01-01T10:00:00+00:00","innsats":1}"""
        nettForTest = { m, s, _ -> if (m != "GET") 201 to "" else 200 to when {
            s.contains("gjory_historikk") && s.endsWith("offset=0") -> (0 until 1000).joinToString(",", "[", "]") { rad(it) }
            s.contains("gjory_historikk") -> "[" + rad(1000) + "]"; s.contains("gjory_medlemmer") -> """[{"user_id":"x","person":"a"}]"""
            s.contains("gjory_personer") -> """[{"id":"a","navn":"Anne","figur":"maane","farge":"#C5B2EE","rekkefolge":1}]"""
            s.contains("gjory_oppgaver") -> """[{"id":"o","rom_id":"r","navn":"Test","type":"fast","hver":3,"enhet":"dager","maneder":null,"innsats":1,"hvem":["a"],"pa_omgang":false,"tur":null,"notat":"","forfall":"2027-01-05","pause_siden":null,"arkivert":false}]"""
            else -> "[]" } }
        kotlinx.coroutines.runBlocking { Lager.hent(ctx) }
        assertEquals(1001, data().historikk.size); assertEquals(java.time.LocalDate.of(2027, 1, 5), data().oppgaver.single().forfall); assertEquals("a", data().megSelv)
    }

    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun skjermbilder_av_alle_skjermene() {
        fun bilde(n: String) { rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/gjory-$n.png") }
        visMed(); bilde("01-hjemme"); trykk("Kjøkken"); bilde("02-rom"); trykkB("Vis tegningen"); bilde("03-rom-tegning")
        trykk("Rengjøre vasken"); bilde("04-status"); trykk("Endre"); bilde("05-endre"); trykk("Historikk"); bilde("06-historikk"); trykkB("Tilbake"); trykkB("Endre rommet"); bilde("07-endre-rom"); trykkB("Tilbake"); trykkB("Tilbake")
        trykk("Å gjøre"); bilde("08-aa-gjore"); trykkB("Tilbake"); trykk("Gjort"); bilde("09-gjort"); trykk("Oversikt"); bilde("10-oversikt"); trykkB("Forrige måned"); bilde("11-oversikt-forrige"); trykkB("Tilbake")
        trykk("Innstillinger"); bilde("12-innstillinger"); trykk("Personer"); bilde("13-person"); trykkB("Tilbake"); trykk("Rediger alle"); bilde("14-rediger-alle"); trykkB("Tilbake"); trykk("Ferie"); bilde("15-ferie"); trykkB("Tilbake"); trykk("Natt"); trykkB("Tilbake"); bilde("16-natt")
    }

    @Test
    fun bare_det_som_er_endret_sendes_saa_to_telefoner_ikke_overskriver_hverandre() {
        visMed(); rule.runOnUiThread { Handling.gjort(ctx, "vask") }
        ventTil { sendt.any { it.first == "PATCH" && it.second.contains("gjory_oppgaver") } }
        val felt = org.json.JSONObject(sendt.first { it.first == "PATCH" }.third!!)
        assertEquals("Navn, notat og intervall skal ikke være med", setOf("tur"), felt.keys().asSequence().toSet())
        rule.runOnUiThread { Handling.slettGjort(ctx, data().gjort("vask").first()) }; assertEquals("Turen går tilbake", "b", data().oppgave("vask")!!.tur)
    }

    @Test
    fun to_rom_med_samme_navn_kan_sorteres_paa_rom() {
        val d = prove(); visMed(d.copy(rom = d.rom.map { if (it.id == "r1" || it.id == "r0") it.copy(navn = "Nytt rom") else it }))
        trykk("Å gjøre"); trykk("Alle"); trykk("Sortert: Dato"); assertTrue(finnes("Sortert: Rom")); assertTrue(finnes("Rengjøre vasken"))
    }
}
