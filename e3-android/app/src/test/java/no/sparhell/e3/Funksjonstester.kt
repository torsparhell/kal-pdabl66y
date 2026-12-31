package no.sparhell.e3

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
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
 * Funksjonstester: trykker seg gjennom appen slik hun gjør. Kjøres før hvert bygg (.github/workflows/e3-android.yml).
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
        Lager.nullstill(); Bilder.slettPaaTelefonen(ctx, "test"); Lager.slettFil(ctx, "test"); Sky.glem(ctx, "test")
        Vaner.glem(ctx, "test"); Hard75.glem(ctx, "test"); no.sparhell.felles.angreBoble.value = null; webForTest = null
        ctx.getSharedPreferences("valg", Context.MODE_PRIVATE).edit().clear().commit()
        ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE).edit().putBoolean("spurt", true).commit()
        Klokke.naa = { java.time.Instant.parse("2027-01-20T09:00:00Z") }
        Oppdatering.nyVersjon.value = null; Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
        nettForTest = { metode, _, _ -> if (metode == "GET") 200 to "[]" else 201 to "[{}]" }
    }

    @After fun ferdig() { nettForTest = null; webForTest = null }

    // ── Ønskelistene. Alle navn og tall er oppdiktet. ──

    /** En liten falsk konto: radene i trening_data og vaner_data og filene i bildebøtta. */
    private class Konto2(var vaner: org.json.JSONObject? = null, var hard: org.json.JSONObject? = null, var e3: org.json.JSONObject? = null) {
        val bilder: MutableMap<String, String> = java.util.Collections.synchronizedMap(mutableMapOf<String, String>())
        @Volatile var paaNett = true
        @Volatile var vanerSkrevet = 0
        private var nr = 0
        private var vanerTid = "t0"; private var e3Tid = "t0"
        private fun rad(d: org.json.JSONObject?, tid: String) = if (d == null) "[]" else org.json.JSONArray().put(org.json.JSONObject().put("data", d).put("oppdatert", tid)).toString()
        private fun skrivVaner(b: org.json.JSONObject): Pair<Int, String> { vaner = b.getJSONObject("data"); vanerTid = "v${++nr}"; vanerSkrevet++; return 200 to "[{}]" }
        private fun skrivE3(b: org.json.JSONObject): Pair<Int, String> { e3 = b.getJSONObject("data"); e3Tid = "e${++nr}"; return 201 to "[{}]" }
        private fun slettBilder(b: org.json.JSONObject): Pair<Int, String> { val a = b.getJSONArray("prefixes"); for (i in 0 until a.length()) bilder.remove(a.getString(i)); return 200 to "[]" }
        @Synchronized fun svar(m: String, sti: String, body: String?): Pair<Int, String> {
            if (!paaNett) return -1 to ""
            val b = { org.json.JSONObject(body!!) }
            return when {
                sti.startsWith("/rest/v1/vaner_data") -> if (m == "GET") 200 to rad(vaner, vanerTid) else if ("oppdatert=eq.$vanerTid" !in sti) 200 to "[]" else skrivVaner(b())
                sti.startsWith("/rest/v1/trening_data") && "app=eq.hard75" in sti -> 200 to rad(hard, "t0")
                sti.startsWith("/rest/v1/trening_data") && "app=eq.felles" in sti -> 200 to "[]"
                sti.startsWith("/rest/v1/trening_data") -> if (m == "GET") 200 to rad(e3, e3Tid) else if (m == "PATCH") { if ("oppdatert=eq.$e3Tid" !in sti) 200 to "[]" else skrivE3(b()) }
                    else if (b().getString("app") != "e3") 201 to "[{}]" else skrivE3(b())
                sti == "/storage/v1/object/list/e3-bilder" -> 200 to org.json.JSONArray(bilder.keys.toList().map { org.json.JSONObject().put("name", it.substringAfter('/')).put("created_at", "2027-01-01T00:00:00Z") }).toString()
                m == "DELETE" && sti == "/storage/v1/object/e3-bilder" -> slettBilder(b())
                sti.startsWith("/storage/v1/object/authenticated/e3-bilder/") -> bilder[sti.substringAfter("e3-bilder/")]?.let { 200 to it } ?: (400 to "{}")
                m == "POST" && sti.startsWith("/storage/v1/object/e3-bilder/") -> { bilder[sti.substringAfter("e3-bilder/")] = body!!; 200 to "{}" }
                m == "GET" -> 200 to "[]"
                else -> 201 to "[{}]"
            }
        }
    }
    private fun medKonto(vaner: org.json.JSONObject? = null, hard: org.json.JSONObject? = null) = Konto2(vaner, hard).also { k -> nettForTest = k::svar }
    private fun vanerMed(tjent: Int, brukt: Int = 0) = org.json.JSONObject("""{"poeng":{"v:a:2027-01-01":{"dato":"2027-01-01","p":$tjent,"tekst":"","navn":"Testvane"}},"brukt":[{"id":"b1","dato":"2027-01-02","navn":"Testbelønning","pris":$brukt,"type":"LANG"},{"id":"b2","dato":"2027-01-02","navn":"Dagsting","pris":7,"type":"DAG"}],"annet":{"behold":1},"tider":{}}""")
    /** 75 Hard med fullførte dager på rad til og med i går. */
    private fun hardMed(dager: Int): org.json.JSONObject {
        val start = Klokke.idag().minusDays(dager.toLong())
        val d = org.json.JSONObject()
        for (i in 0 until dager) d.put(start.plusDays(i.toLong()).toString(), org.json.JSONObject("""{"kosthold":true,"ingenAlkohol":true,"okter":[true,true],"vannMl":2500,"sider":10,"bilde":true}"""))
        return org.json.JSONObject().put("regler", org.json.JSONObject("""{"dager":75,"vannLiter":2.5,"okter":2,"sider":10,"bilde":true,"kosthold":true,"alkohol":true}""")).put("start", start.toString()).put("dager", d)
    }
    private fun data() = Lager.last(ctx)
    private fun onske(navn: String) = data().aktive.single { it.navn == navn }
    private fun ferdigOnske(navn: String, f: (Onske) -> Onske = { it }): Onske {
        val id = nyId(); Handling.sett(ctx, id, FORSTE_LISTE) { f(it.copy(navn = navn)) }; return data().onske(id)!!
    }
    private fun trykk(tekst: String) {
        val n = rule.onNode(androidx.compose.ui.test.hasText(tekst) and androidx.compose.ui.test.hasClickAction() and androidx.compose.ui.test.hasSetTextAction().not())
        runCatching { n.performScrollTo() }
        n.performClick(); rule.waitForIdle()
    }
    private fun trykkPaa(beskrivelse: String) { rule.onNodeWithContentDescription(beskrivelse).performClick(); rule.waitForIdle() }
    private fun skriv(navn: String, tekst: String) {
        val f = rule.onNode(androidx.compose.ui.test.hasText(navn, substring = true) and androidx.compose.ui.test.hasSetTextAction())
        runCatching { f.performScrollTo() }; f.performTextReplacement(tekst); rule.waitForIdle()
    }
    private fun jpeg(farge: Int, b: Int = 400, h: Int = 300, format: android.graphics.Bitmap.CompressFormat = android.graphics.Bitmap.CompressFormat.JPEG): ByteArray {
        val bmp = android.graphics.Bitmap.createBitmap(b, h, android.graphics.Bitmap.Config.ARGB_8888); bmp.eraseColor(farge)
        return java.io.ByteArrayOutputStream().also { bmp.compress(format, 90, it) }.toByteArray()
    }
    /** Bildelesingen i testverktøyet må brukes én gang på testtråden først. Er to tråder først samtidig, stopper hele testprosessen (kode 134). */
    private fun lastGrafikk() {
        val b = jpeg(android.graphics.Color.GRAY); assertTrue(Bilder.krymp { b.inputStream() }!!.isNotEmpty())
        val f = java.io.File(ctx.cacheDir, "grafikk.jpg"); f.writeBytes(b)
        assertEquals(400, android.graphics.BitmapFactory.decodeFile(f.path).width); f.delete()
    }
    private fun send() = kotlinx.coroutines.runBlocking { Sky.sendAlt(ctx) }

    private fun start() { rule.setContent { ElisabethTema { SkjulForSkjermbilde { NyApp() } } }; rule.waitForIdle() }
    private fun finnes(tekst: String) = rule.onAllNodesWithText(tekst, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun appen_starter_og_innstillingene_apnes() {
        start()
        assertEquals("e3", AppInfo.nokkel)
        assertTrue("Claude-knappen mangler", finnes("Claude"))
        rule.onNodeWithContentDescription("Innstillinger").performClick()
        rule.waitForIdle()
        assertTrue("Kontoen vises ikke", finnes("test@eksempel.no"))
        rule.onNodeWithContentDescription("Tilbake").performClick()
        rule.waitForIdle()
        assertTrue("Kom ikke tilbake", finnes("Claude"))
    }

    /** Kategori, pris og lenke: fylles inn på siden, lagres mens hun skriver, vises på lista og ligger i kontoen. */
    @Test
    fun nytt_onske_med_kategori_pris_og_lenke() {
        val k = medKonto(); start()
        assertEquals("Ønskeliste", AppInfo.navn)
        vent("Hva ønsker du deg?")
        trykkPaa("Nytt ønske")
        skriv("Hva ønsker du deg?", "Testvare A"); skriv("Pris", "1 299,50"); skriv("Kategori", "Testkategori"); skriv("Lenke", "www.eksempel.no/vare/1")
        trykk("Ferdig")
        val o = onske("Testvare A")
        assertEquals(129950L, o.pris); assertEquals("Testkategori", o.kategori); assertEquals("www.eksempel.no/vare/1", o.lenke)
        vent("Testkategori · 1\u00a0299,50\u00a0kr")
        trykkPaa("Åpne lenken til Testvare A")
        val i = org.robolectric.Shadows.shadowOf(rule.activity).nextStartedActivity
        assertEquals("https://www.eksempel.no/vare/1", i.dataString)
        assertTrue(send()); assertEquals("Testvare A", k.e3!!.getJSONArray("onsker").getJSONObject(0).getString("navn"))
        // Telefonen startes på nytt: alt er der fortsatt, også uten nett.
        k.paaNett = false; Lager.skrivNaa(ctx); Lager.nullstill()
        assertEquals(o, Lager.last(ctx).aktive.single())
    }

    @Test
    fun tomt_onske_lagres_ikke_og_feltene_kan_endres_etterpaa() {
        medKonto(); start()
        trykkPaa("Nytt ønske"); trykk("Ferdig")
        assertTrue("Et tomt ønske ble lagret", data().onsker.isEmpty())
        ferdigOnske("Testvare B") { it.copy(pris = 10000) }; rule.waitForIdle()
        trykk("Testvare B"); skriv("Pris", "abc"); vent("Skriv prisen med tall")
        assertEquals("Ugyldig pris skal ikke slette den gamle", 10000L, onske("Testvare B").pris)
        skriv("Pris", "250"); trykk("Bøker"); trykkPaa("Tilbake")
        assertEquals(25000L, onske("Testvare B").pris); assertEquals("Bøker", onske("Testvare B").kategori)
    }

    @Test
    fun kategoriene_filtrerer_lista() {
        medKonto(); ferdigOnske("Testvare A") { it.copy(kategori = "Gruppe 1", pris = 10000) }; ferdigOnske("Testvare B") { it.copy(kategori = "Gruppe 2", pris = 20000) }
        start(); vent("2 ønsker · 300\u00a0kr")
        trykk("Gruppe 2")
        assertTrue(finnes("Testvare B") && !finnes("Testvare A")); vent("1 ønske · 200\u00a0kr")
        trykk("Alle"); assertTrue(finnes("Testvare A"))
    }

    @Test
    fun flere_onskelister_lages_endres_og_slettes_med_angre() {
        medKonto(); ferdigOnske("Testvare A"); start()
        trykk("Ny liste"); skriv("Navn på lista", "Testliste 2"); trykk("Lag lista")
        assertEquals(listOf(FORSTE_LISTE_NAVN, "Testliste 2"), data().aktiveLister.map { it.navn })
        assertTrue("Den nye lista er tom", !finnes("Testvare A"))
        trykkPaa("Nytt ønske"); skriv("Hva ønsker du deg?", "Testvare B"); trykk("Ferdig")
        val l2 = data().aktiveLister[1]
        assertEquals(l2.id, onske("Testvare B").listeId)
        trykk("Testvare B"); trykk(FORSTE_LISTE_NAVN); trykk("Ferdig") // flyttes
        assertEquals(FORSTE_LISTE, onske("Testvare B").listeId)
        trykk("Testliste 2"); trykkPaa("Endre lista"); skriv("Navn på lista", "Nytt navn"); trykk("Ferdig")
        assertEquals("Nytt navn", data().aktiveLister[1].navn)
        trykk(FORSTE_LISTE_NAVN); trykkPaa("Endre lista"); trykk("Slett lista og ønskene i den")
        assertEquals(listOf("Nytt navn"), data().aktiveLister.map { it.navn }); assertTrue(data().aktive.isEmpty())
        vent("Angre"); trykk("Angre")
        assertEquals(2, data().aktive.size); assertEquals(2, data().aktiveLister.size)
    }

    /** Kameraet: bildet hun tar, krympes, vises og havner i kontoen, og den andre telefonen får det derfra. */
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun bilde_fra_kamera() {
        lastGrafikk(); val k = medKonto(); ferdigOnske("Testvare A")
        val filer = ctx.packageManager.resolveContentProvider("${ctx.packageName}.filer", android.content.pm.PackageManager.GET_META_DATA)!!
        assertTrue("Kameraet får ikke skrive bildet", filer.grantUriPermissions && filer.metaData.getInt("android.support.FILE_PROVIDER_PATHS") == R.xml.filer)
        val vanlig = Bilder.uri; Bilder.uri = { _, f -> android.net.Uri.parse("content://test/${f.name}") }
        val register = object : androidx.activity.result.ActivityResultRegistry() {
            override fun <I, O> onLaunch(requestCode: Int, contract: androidx.activity.result.contract.ActivityResultContract<I, O>, input: I, options: androidx.core.app.ActivityOptionsCompat?) {
                val uri = input as android.net.Uri
                java.io.File(ctx.cacheDir, "kamera/${uri.lastPathSegment}").writeBytes(jpeg(android.graphics.Color.RED, 2400, 1200))
                @Suppress("UNCHECKED_CAST") dispatchResult(requestCode, true as O)
            }
        }
        val eier = object : androidx.activity.result.ActivityResultRegistryOwner { override val activityResultRegistry = register }
        rule.setContent { androidx.compose.runtime.CompositionLocalProvider(androidx.activity.compose.LocalActivityResultRegistryOwner provides eier) { ElisabethTema { NyApp() } } }
        rule.waitForIdle()
        trykk("Testvare A"); trykk("Kamera")
        rule.waitUntil(10_000) { onske("Testvare A").bilde.isNotEmpty() }
        rule.waitUntil(10_000) { runCatching { rule.onNodeWithContentDescription("Bilde av Testvare A").assertExists() }.isSuccess }
        val id = onske("Testvare A").bilde
        val b = android.graphics.BitmapFactory.decodeFile(Bilder.fil(ctx, id).path)
        assertEquals(1024, b.width); assertEquals(512, b.height)
        assertTrue(send()); assertTrue("Bildet er ikke i kontoen", "test/$id" in k.bilder)
        // Den andre telefonen har ikke fila.
        Bilder.slettPaaTelefonen(ctx, "test")
        assertEquals(1024, kotlinx.coroutines.runBlocking { Bilder.last(ctx, id) }!!.width)
        trykkPaa("Fjern bildet"); assertEquals("", onske("Testvare A").bilde)
        Bilder.uri = vanlig
    }

    /** Bilde fra nett: lenken åpnes, bildene på siden vises (ikke små knapper), og det hun trykker på, blir bildet av ønsket. */
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun bilde_fra_nett() {
        lastGrafikk(); medKonto(); ferdigOnske("Testvare A") { it.copy(lenke = "eksempel.no/vare") }
        val html = """<html><head><meta property="og:image" content="https://bilder.eksempel.no/a.jpg?x=1&amp;y=2"><script type="application/ld+json">{"@type":"Product","image":["/b.png"]}</script></head><body><img src="ikon.png"><img src="logo.svg"></body></html>"""
        val spurt = java.util.Collections.synchronizedList(mutableListOf<String>())
        val rod = jpeg(android.graphics.Color.RED); val liten = jpeg(android.graphics.Color.GREEN, 32, 32)
        val bla = jpeg(android.graphics.Color.BLUE, 300, 300, android.graphics.Bitmap.CompressFormat.PNG)
        webForTest = { a ->
            spurt += a
            when (a) {
                "https://eksempel.no/vare" -> NettFil("text/html; charset=utf-8", html.toByteArray(), a)
                "https://bilder.eksempel.no/a.jpg?x=1&y=2" -> NettFil("image/jpeg", rod, a)
                "https://eksempel.no/b.png" -> NettFil("image/png", bla, a)
                "https://eksempel.no/ikon.png" -> NettFil("image/png", liten, a)
                else -> null
            }
        }
        start(); trykk("Testvare A"); trykk("Fra nett")
        vent("Trykk på bildet du vil ha")
        assertTrue("SVG skal ikke hentes", spurt.none { it.endsWith(".svg") })
        rule.onNodeWithContentDescription("Bilde 3").assertDoesNotExist()
        trykkPaa("Bilde 2")
        rule.waitUntil(10_000) { onske("Testvare A").bilde.isNotEmpty() }
        val farge = android.graphics.BitmapFactory.decodeFile(Bilder.fil(ctx, onske("Testvare A").bilde).path).getPixel(150, 150)
        assertTrue("Feil bilde", android.graphics.Color.blue(farge) > 200 && android.graphics.Color.red(farge) < 60)
        vent("Åpne eksempel.no")
    }

    @Test
    fun nettsted_som_ikke_svarer_sier_hva_hun_kan_gjore() {
        medKonto(); start(); trykkPaa("Nytt ønske"); trykk("Fra nett")
        skriv("Adressen til siden eller bildet", "eksempel.no/borte"); trykk("Finn bilder")
        vent("Fikk ikke åpnet siden"); vent("under Galleri")
        trykkPaa("Tilbake"); assertTrue(finnes("Kamera"))
    }

    /** Langtidspoengene regnes som i Vaner (dagsbelønninger teller ikke), og dagene på rad som i 75 Hard. Begge huskes uten nett. */
    @Test
    fun langtidspoeng_fra_vaner_og_dager_paa_rad_fra_75_hard_vises() {
        val k = medKonto(vanerMed(150, 30), hardMed(12)); start()
        vent("120"); vent("langtidspoeng"); vent("12"); vent("dager på rad"); vent("Dag 13 av 75 i 75 Hard")
        k.paaNett = false; Vaner.poeng.value = null; Hard75.hard.value = null
        rule.runOnUiThread { Vaner.vis(ctx); Hard75.vis(ctx) }; rule.waitForIdle()
        assertTrue(finnes("120") && finnes("Dag 13 av 75 i 75 Hard"))
    }

    @Test
    fun uten_vaner_og_75_hard_virker_appen_som_vanlig() {
        medKonto(); start(); vent("Ingen poeng i Vaner ennå"); vent("Ikke startet i 75 Hard")
        trykkPaa("Nytt ønske"); assertTrue(!finnes("Har fått den")); skriv("Hva ønsker du deg?", "Testvare A"); trykk("Har fått den")
        assertEquals(Klokke.idag(), onske("Testvare A").fatt)
        trykk("Fått (1)"); vent("Fått 20. januar 2027")
    }

    /** Belønning med poeng: klar når hun har nok, trekkes fra i Vaner én gang, og tilbake på lista gir poengene igjen. */
    @Test
    fun onske_som_belonning_bruker_langtidspoeng_i_vaner() {
        val k = medKonto(vanerMed(150, 30), hardMed(3)); start(); vent("120")
        trykkPaa("Nytt ønske"); skriv("Hva ønsker du deg?", "Testvare A"); skriv("Langtidspoeng", "200")
        vent("120 av 200 poeng"); assertTrue("Ikke nok poeng ennå", !finnes("Unn deg den"))
        skriv("Langtidspoeng", "100"); vent("Da har du 20 igjen"); trykk("Unn deg den")
        vent("100 poeng brukt")
        assertEquals("Saldoen vises med en gang", 20, Vaner.poeng.value)
        assertTrue(send()); send()
        assertEquals(1, k.vanerSkrevet); assertEquals(20, Vaner.saldo(k.vaner!!)); assertEquals(1, k.vaner!!.getJSONObject("annet").getInt("behold"))
        val b = k.vaner!!.getJSONArray("brukt").getJSONObject(2)
        assertEquals("LANG", b.getString("type")); assertEquals("Testvare A", b.getString("navn")); assertEquals(100, b.getInt("pris"))
        assertTrue("Vaner må se at det er nytt", k.vaner!!.getJSONObject("tider").has("b:" + b.getString("id")))
        trykk("Fått (1)"); trykk("Testvare A"); trykk("Legg tilbake på lista"); assertTrue(send())
        assertEquals(120, Vaner.saldo(k.vaner!!)); assertEquals(120, Vaner.poeng.value); assertEquals(null, onske("Testvare A").fatt)
    }

    /** Uten nett venter trekket på telefonen. Kom det fram uten at telefonen fikk svar, trekkes det ikke en gang til. */
    @Test
    fun poeng_brukt_uten_nett_trekkes_bare_en_gang() {
        val k = medKonto(vanerMed(50)); kotlinx.coroutines.runBlocking { Vaner.hent(ctx) }
        k.paaNett = false
        val o = ferdigOnske("Testvare A") { it.copy(poeng = 40) }; Handling.fatt(ctx, o, belonning = true)
        assertEquals(10, Vaner.poeng.value); assertTrue(!send()); assertTrue(Sky.harUlagret(ctx, "test"))
        k.vaner = Vaner.medTrekk(k.vaner!!, onske("Testvare A").brukId, org.json.JSONObject("""{"inn":true,"dato":"2027-01-20","navn":"Testvare A","pris":40}"""), "x")
        k.paaNett = true
        assertTrue(send()); assertEquals(0, k.vanerSkrevet); assertEquals(10, Vaner.poeng.value); assertTrue(!Sky.harUlagret(ctx, "test"))
    }

    /** Belønning med dager på rad: rekker fra før kravet ble satt teller ikke, og det hun har nådd, mister hun ikke. */
    @Test
    fun onske_som_belonning_for_dager_paa_rad_i_75_hard() {
        medKonto(null, hardMed(12)); start(); vent("Dag 13 av 75 i 75 Hard")
        trykkPaa("Nytt ønske"); skriv("Hva ønsker du deg?", "Testvare A"); skriv("Dager på rad", "20")
        vent("12 av 20 dager på rad"); assertTrue(!finnes("Unn deg den"))
        skriv("Dager på rad", "10"); trykk("Unn deg den")
        assertEquals(Klokke.idag(), onske("Testvare A").fatt); assertEquals("", onske("Testvare A").brukId)
        val i = Klokke.idag(); val dager = { fra: Long, til: Long -> (fra..til).map { i.minusDays(it) }.toSet() }
        assertTrue("Gammel rekke teller ikke", !Hard(i.minusDays(30), emptySet(), 75, dager(10, 25)).naadd(10, i, i))
        assertTrue("Nådd etter at kravet ble satt", Hard(i.minusDays(30), emptySet(), 75, dager(3, 15)).naadd(10, i.minusDays(8), i))
        assertTrue("Ny start bryter rekka", !Hard(i.minusDays(5), setOf(i.minusDays(9)), 75, dager(0, 9)).naadd(8, i, i))
        assertEquals(6, Hard(i.minusDays(5), setOf(i.minusDays(9)), 75, dager(0, 9)).paRad(i))
    }

    @Test
    fun slettet_onske_kan_angres_og_to_telefoner_slas_sammen() {
        val k = medKonto(); ferdigOnske("Testvare A"); assertTrue(send())
        val annen = Lager.last(ctx).let { d -> d.copy(onsker = d.onsker + Onske("annen", navn = "Testvare B", opprettet = 5, endret = 5)) }
        k.e3 = Json.tilJson(annen).put("framtid", "beholdes")
        start(); vent("Testvare B")
        trykk("Testvare A"); trykk("Slett"); vent("Testvare A er slettet"); assertEquals(1, data().aktive.size)
        trykk("Angre"); assertEquals(2, data().aktive.size)
        assertTrue(send()); assertEquals("beholdes", k.e3!!.getString("framtid"))
        assertEquals(2, Json.fraJson(k.e3!!).aktive.size)
    }

    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun slett_alle_dataene_tommer_telefonen_og_kontoen() {
        lastGrafikk(); val k = medKonto(vanerMed(50)); val o = ferdigOnske("Testvare A")
        assertTrue(Handling.settBilde(ctx, o.id, jpeg(android.graphics.Color.RED))); assertTrue(send()); assertEquals(1, k.bilder.size)
        start(); trykkPaa("Innstillinger"); trykk("Slett alle dataene mine"); trykk("Slett alle ønskene")
        rule.waitUntil(10_000) { data().onsker.isEmpty() }
        assertTrue(k.bilder.isEmpty()); assertEquals(0, k.e3!!.getJSONArray("onsker").length()); assertTrue(k.e3!!.getLong("slettetAlt") > 0)
        assertEquals("Vaner skal ikke røres", 0, k.vanerSkrevet)
    }

    @Test
    fun temaene_er_de_samme_og_kan_folge_de_andre_appene() {
        medKonto(); ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit(); start()
        assertEquals(no.sparhell.felles.Tema.CREEPY_CUTE, no.sparhell.felles.Fargetema.valgt.value)
        trykkPaa("Innstillinger"); assertTrue(finnes("Samme tema i alle appene"))
        no.sparhell.felles.Tema.entries.forEach { assertTrue("Mangler ${it.tekst}", finnes(it.tekst)) }
        trykk("Kawaii"); assertEquals(no.sparhell.felles.Tema.KAWAII, no.sparhell.felles.Fargetema.valgt.value)
        trykk("Samme tema i alle appene"); assertTrue(FellesTema.paa.value)
        rule.runOnUiThread { FellesTema.glem(ctx); no.sparhell.felles.Fargetema.sett(ctx, no.sparhell.felles.Tema.CREEPY_CUTE) }
    }

    /** Fellesmodulen i den ferdige appen: skallet er borte, chatten åpnes, «Hva er nytt» viser denne utgaven, og feilbanneret kan prøve igjen. */
    @Test
    fun fellesmodulen_er_koblet_paa_i_den_ferdige_appen() {
        val k = medKonto()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", "0.1.0").commit()
        assertTrue("Skallet er ikke borte", !AppInfo.tomApp); assertTrue(no.sparhell.felles.Skjul.iDenneAppen)
        assertEquals("trening-claude", AppInfo.claudeFunksjon); assertEquals(R.drawable.ic_varsel, AppInfo.varselIkon)
        start(); assertTrue(!finnes("Appen din lages nå"))
        vent("Ny versjon installert"); assertEquals(Oppdatering.versjon(ctx), Oppdatering.nytt.value.first().versjon)
        rule.onNode(androidx.compose.ui.test.hasText("Claude") and androidx.compose.ui.test.hasClickAction()).performClick()
        rule.waitUntil(10_000) { runCatching { rule.onNodeWithContentDescription("Send").assertExists() }.isSuccess }
        nettForTest = { m, s, b -> if (s.startsWith("/rest/v1/trening_data") && "app=eq.e3" in s) 503 to "" else k.svar(m, s, b) }
        no.sparhell.felles.FeilBanner.lukk(); ferdigOnske("Testvare A"); assertTrue(!send())
        assertEquals("HTTP 503", no.sparhell.felles.FeilBanner.naa.value?.kode); assertTrue(no.sparhell.felles.FeilBanner.naa.value?.provIgjen != null)
        assertTrue(AppInfo.harUlagret(ctx, "test")); nettForTest = k::svar
        assertTrue(kotlinx.coroutines.runBlocking { AppInfo.sendNaa(ctx) }); assertTrue(!AppInfo.harUlagret(ctx, "test")); no.sparhell.felles.FeilBanner.lukk()
    }

    @Test
    fun priser_og_lenker_leses_slik_folk_skriver_dem() {
        assertEquals(listOf<Long?>(29900, 129900, 129900, 129950, 1250, 1250, null, null), listOf("299 kr", "1.299,-", "1 299", "1.299,50", "12,50", "12.5", "gratis", "").map(::lesPris))
        assertEquals("https://eksempel.no/a", helLenke("Se på denne: http://eksempel.no/a")); assertEquals("https://eksempel.no", helLenke("eksempel.no"))
        assertEquals(null, helLenke("ikke en lenke")); assertEquals(null, helLenke("file:///data")); assertEquals("eksempel.no", nettsted("https://www.eksempel.no/x"))
    }

    /** Skjermbilder med oppdiktede ønsker (legges ved kjøringen på prøvegrenene). */
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun skjermbilder() {
        lastGrafikk(); medKonto(vanerMed(150, 30), hardMed(12)); start(); vent("120")
        val bilde = { n: String -> rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/$n.png") }
        bilde("1-tom")
        val a = ferdigOnske("Testlampe med et ganske langt navn som går over to linjer") { it.copy(kategori = "Hjem", pris = 129900, lenke = "eksempel.no/a", poeng = 200) }
        assertTrue(Handling.settBilde(ctx, a.id, jpeg(android.graphics.Color.rgb(230, 160, 90))))
        ferdigOnske("Testbok") { it.copy(kategori = "Bøker", pris = 29900, poeng = 100, dager = 10, dagerFra = Klokke.idag()) }
        ferdigOnske("Testtur") { it.copy(kategori = "Opplevelser", dager = 30, dagerFra = Klokke.idag()) }
        ferdigOnske("Testgenser") { it.copy(kategori = "Klær", pris = 59900, lenke = "eksempel.no/b") }
        vent("Testgenser"); Thread.sleep(500); bilde("2-liste")
        trykk("Testbok"); bilde("3-onske"); rule.onNode(androidx.compose.ui.test.hasText("Har fått den")).performScrollTo(); bilde("4-belonning"); trykkPaa("Tilbake")
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, no.sparhell.felles.Tema.LYST) }; bilde("5-lyst")
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, no.sparhell.felles.Tema.CREEPY_CUTE) }
    }

    // ── Den tomme appen (23.12.2026): prøver fellesmodulen. Selve skallet er byttet ut med innholdet. ──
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
