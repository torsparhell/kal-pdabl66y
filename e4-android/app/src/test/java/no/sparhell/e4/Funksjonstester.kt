package no.sparhell.e4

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
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import no.sparhell.felles.Tema
import org.json.JSONObject
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import java.time.Instant
import java.time.LocalDate
import java.time.YearMonth

/**
 * Funksjonstester: trykker seg gjennom appen slik hun gjør. Kjøres før hvert bygg (.github/workflows/e4-android.yml).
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
        // Henting og lagring som fortsatt er i gang fra forrige test, kunne lagt de gamle dataene tilbake i minnet.
        kotlinx.coroutines.runBlocking { Sky.scope.coroutineContext[kotlinx.coroutines.Job]!!.children.toList().forEach { it.cancel(); it.join() } }
        Lager.nullstill(); Handling.kladd.value = Kladd(); no.sparhell.felles.angreBoble.value = null; Sky.forsteHentingFerdig.value = false
        Klokke.naa = { naa }
        nettForTest = { metode, _, _ -> if (metode == "GET") 200 to "[]" else 201 to "[{}]" }
    }

    @After fun ferdig() { nettForTest = null; Klokke.naa = { Instant.now() } }

    private fun start() { rule.setContent { ElisabethTema { SkjulForSkjermbilde { NyApp() } } }; rule.waitForIdle() }
    private fun finnes(tekst: String) = rule.onAllNodesWithText(tekst, substring = true, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun appen_starter_og_innstillingene_apnes() {
        start()
        assertEquals("e4", AppInfo.nokkel)
        assertTrue("Claude-knappen mangler", finnes("Claude"))
        rule.onNodeWithContentDescription("Innstillinger").performClick()
        rule.waitForIdle()
        assertTrue("Kontoen vises ikke", finnes("test@eksempel.no"))
        rule.onNodeWithContentDescription("Tilbake").performClick()
        rule.waitForIdle()
        assertTrue("Kom ikke tilbake", finnes("Claude"))
    }

    // ── Innholdet: inntekter, utgifter og rammer. Bare oppdiktede tall. ──
    private val naa: Instant = Instant.parse("2027-01-20T09:00:00Z")
    private val dag = LocalDate.of(2027, 1, 20)
    private val januar = YearMonth.of(2027, 1)
    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    /** Trykker på den øverste (fremste) noden med teksten: et ark nedenfra ligger etter skjermen bak. */
    private fun trykk(tekst: String) { val n = rule.onAllNodesWithText(tekst).onLast(); runCatching { n.performScrollTo() }; n.performClick(); rule.waitForIdle() }
    private fun trykkB(tekst: String) { val n = rule.onAllNodesWithContentDescription(tekst).onFirst(); runCatching { n.performScrollTo() }; n.performClick(); rule.waitForIdle() }
    private fun skriv(merke: String, tekst: String) { val n = rule.onNodeWithTag(merke); runCatching { n.performScrollTo() }; n.performTextReplacement(tekst); rule.waitForIdle() }
    private fun nytt(slag: String, belop: String, kategori: String?) {
        trykkB("Nytt beløp"); trykk(slag); skriv("belop", belop); if (kategori != null) trykk(kategori); trykk("Lagre beløpet")
    }
    private val mat = Kategori("std-mat", "Mat", Slag.UTGIFT, 100_000, 0, 1)
    private val lonn = Kategori("std-lonn", "Lønn", Slag.INNTEKT, 0, 0, 1)
    private val eksempel = Data(listOf(mat, lonn), listOf(
        Post("a", Slag.UTGIFT, 40_000, mat.id, dag, "Testkjøp A", 1), Post("b", Slag.INNTEKT, 500_000, lonn.id, dag.minusDays(5), "", 1), Post("c", Slag.UTGIFT, 7_000, mat.id, dag.minusMonths(1), "Testkjøp C", 1)))
    private fun kjor(f: suspend () -> Unit) {
        var feil: Throwable? = null
        val t = Thread { runCatching { kotlinx.coroutines.runBlocking { f() } }.onFailure { feil = it } }.apply { start() }
        val slutt = System.currentTimeMillis() + 20_000
        while (t.isAlive && System.currentTimeMillis() < slutt) { org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle(); Thread.sleep(5) }
        feil?.let { throw it }; assertFalse("Nettdelen ble aldri ferdig", t.isAlive)
    }

    @Test
    fun appen_heter_paeng_og_har_lommeboka_som_ikon() {
        assertEquals("Pæng", AppInfo.navn)
        val ikon = ctx.getDrawable(R.mipmap.ikon)
        assertTrue("Ikonet er ikke et tilpasset ikon", ikon is android.graphics.drawable.AdaptiveIconDrawable)
        assertEquals("Bakgrunnen er ikke fra tegningen", 0xFFFFC8DD.toInt(), ctx.getColor(R.color.ikon_bakgrunn))
        start(); assertTrue(finnes("Pæng"))
    }

    @Test
    fun forste_gang_viser_hva_hun_kan_begynne_med() {
        start(); vent("Klar når du er"); assertTrue(finnes("Januar 2027")); assertTrue(finnes("Mat") && finnes("Lønn"))
        assertFalse("Skallet er igjen", finnes("Appen din lages nå"))
        assertTrue("Ingenting skal lages før hun gjør noe", data().tom)
    }

    @Test
    fun inntekt_legges_inn_og_vises_i_oversikten() {
        start(); nytt("Inntekt", "12 500", "Lønn")
        assertEquals("Uventede beløp: ${data().poster}", 1, data().poster.size)
        val p = data().poster.single()
        assertEquals(Slag.INNTEKT, p.slag); assertEquals(1_250_000L, p.belop); assertEquals("std-lonn", p.kategoriId); assertEquals(dag, p.dato)
        assertEquals("Lønn", data().aktive(Slag.INNTEKT).single().navn)
        assertTrue(finnes("Igjen av inntektene")); assertTrue(finnes(kr(1_250_000)))
        assertFalse(finnes("Klar når du er"))
    }

    @Test
    fun utgift_legges_inn_og_trekkes_fra_i_oversikten() {
        Lager.erstatt(ctx, Data(listOf(lonn), listOf(Post("b", Slag.INNTEKT, 500_000, lonn.id, dag, "", 1))))
        start(); trykkB("Nytt beløp"); trykk("Utgift"); skriv("belop", "99,50"); trykk("Mat"); trykk("I går"); skriv("notat", "Testkjøp B"); trykk("Lagre beløpet")
        val p = data().poster.single { it.slag == Slag.UTGIFT }
        assertEquals(9_950L, p.belop); assertEquals(dag.minusDays(1), p.dato); assertEquals("Testkjøp B", p.notat); assertEquals("std-mat", p.kategoriId)
        assertTrue("Utgiften vises ikke", finnes(kr(9_950))); assertTrue("Resten stemmer ikke", finnes(kr(490_050)))
    }

    @Test
    fun dobbelttrykk_paa_lagre_gir_bare_ett_belop() {
        start(); trykkB("Nytt beløp"); skriv("belop", "80")
        val lagre = rule.onAllNodesWithText("Lagre beløpet").onLast().fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsActions.OnClick].action!!
        rule.runOnUiThread { lagre(); lagre() }; rule.waitForIdle()
        assertEquals(1, data().poster.size)
    }

    @Test
    fun ramme_per_kategori_settes_og_viser_hva_som_er_igjen_og_over() {
        start(); trykk("Mat"); skriv("ramme", "1000"); trykk("Lagre kategorien")
        assertEquals(100_000L, data().aktive(Slag.UTGIFT).single().ramme)
        assertTrue(finnes("${kr(100_000)} igjen av ${kr(100_000)}"))
        nytt("Utgift", "400", "Mat")
        assertTrue("Igjen av rammen vises ikke", finnes("${kr(60_000)} igjen av ${kr(100_000)}"))
        nytt("Utgift", "650", "Mat")
        assertTrue("Over rammen vises ikke", finnes("${kr(5_000)} over rammen på ${kr(100_000)}"))
        assertTrue("Alle rammene samlet vises ikke", finnes("Alle rammene:"))
        // Rammen endres og tas bort i det samme arket.
        trykk("Mat"); skriv("ramme", "2000"); trykk("Ferdig")
        assertTrue(finnes("${kr(95_000)} igjen av ${kr(200_000)}"))
        trykk("Mat"); skriv("ramme", ""); trykk("Ferdig")
        assertEquals(0L, data().kategori("std-mat")!!.ramme); assertTrue(finnes("Ingen ramme"))
    }

    @Test
    fun hver_kategori_har_sin_egen_ramme() {
        val moro = Kategori("std-moro", "Moro", Slag.UTGIFT, 30_000, 1, 1)
        Lager.erstatt(ctx, eksempel.copy(kategorier = listOf(mat, moro, lonn), poster = eksempel.poster + Post("d", Slag.UTGIFT, 10_000, moro.id, dag, "", 1)))
        start()
        assertTrue(finnes("${kr(60_000)} igjen av ${kr(100_000)}")); assertTrue(finnes("${kr(20_000)} igjen av ${kr(30_000)}"))
        assertTrue(finnes("Alle rammene: ${kr(80_000)} igjen av ${kr(130_000)}"))
    }

    @Test
    fun egen_kategori_lages_mens_belopet_legges_inn() {
        start(); trykkB("Nytt beløp"); skriv("belop", "50"); trykk("Egen kategori"); skriv("egen-kategori", "Testgruppe A"); trykk("Legg til"); trykk("Lagre beløpet")
        val k = data().aktive(Slag.UTGIFT).single()
        assertEquals("Testgruppe A", k.navn); assertEquals(k.id, data().poster.single().kategoriId); assertTrue(finnes("Testgruppe A"))
        trykk("Ny utgiftskategori"); skriv("navn", "Testgruppe B"); skriv("ramme", "300"); trykk("Lagre kategorien")
        assertEquals(listOf("Testgruppe A" to 0L, "Testgruppe B" to 30_000L), data().aktive(Slag.UTGIFT).map { it.navn to it.ramme })
        trykk("Ny inntektskategori"); skriv("navn", "Testgruppe C"); trykk("Lagre kategorien")
        assertEquals("Testgruppe C", data().aktive(Slag.INNTEKT).single().navn)
    }

    @Test
    fun maanedene_holdes_fra_hverandre() {
        Lager.erstatt(ctx, eksempel); start()
        assertTrue(finnes("${kr(60_000)} igjen av ${kr(100_000)}"))
        trykkB("Forrige måned"); assertTrue(finnes("Desember 2026")); assertTrue(finnes("${kr(93_000)} igjen av ${kr(100_000)}")); assertTrue(finnes("Brukt mer enn inntektene"))
        trykk("Alle beløp"); assertTrue("Måneden følger ikke med", finnes("Testkjøp C")); assertFalse(finnes("Testkjøp A"))
        trykkB("Neste måned"); assertTrue(finnes("Testkjøp A")); assertFalse(finnes("Testkjøp C"))
    }

    @Test
    fun alle_belop_filtreres_endres_slettes_og_angres() {
        Lager.erstatt(ctx, eksempel); start(); trykk("Alle beløp")
        trykk("Inntekter"); assertFalse(finnes("Testkjøp A")); assertTrue(finnes("+" + kr(500_000)))
        trykk("Utgifter"); assertTrue(finnes("Testkjøp A")); assertTrue(finnes("−" + kr(40_000)))
        rule.onNode(hasText("Testkjøp A", substring = true)).performClick(); rule.waitForIdle()
        skriv("belop", "abc"); assertEquals("Et uleselig beløp skal ikke lagres", 40_000L, data().poster.first { it.id == "a" }.belop)
        skriv("belop", "450"); skriv("notat", "Testkjøp Å"); trykk("Ferdig")
        data().poster.first { it.id == "a" }.let { assertEquals(45_000L, it.belop); assertEquals("Testkjøp Å", it.notat); assertEquals(mat.id, it.kategoriId) }
        rule.onNode(hasText("Testkjøp Å", substring = true)).performClick(); rule.waitForIdle(); trykk("Slett beløpet")
        assertTrue(data().poster.first { it.id == "a" }.slettet); assertFalse(finnes("Testkjøp Å")); vent("Beløpet er slettet")
        trykk("Angre"); rule.waitForIdle(); assertFalse(data().poster.first { it.id == "a" }.slettet); vent("Testkjøp Å")
    }

    @Test
    fun fjernet_kategori_beholder_belopene_og_kan_angres() {
        Lager.erstatt(ctx, eksempel); start(); trykk("Mat"); trykk("Fjern kategorien")
        assertTrue(finnes("Uten kategori")); assertEquals(40_000L, data().utenKategori(januar, Slag.UTGIFT)); assertEquals(40_000L, data().sum(januar, Slag.UTGIFT))
        vent("Mat er fjernet"); trykk("Angre"); assertEquals(100_000L, data().kategori(mat.id)!!.ramme); assertEquals(0L, data().utenKategori(januar, Slag.UTGIFT))
    }

    @Test
    fun halvferdig_belop_blir_liggende_men_avbryt_tommer_det() {
        start(); trykkB("Nytt beløp"); skriv("belop", "77")
        assertEquals("77", Handling.kladd.value.belop); assertTrue(data().tom)
        trykk("Avbryt"); assertEquals(Kladd(), Handling.kladd.value); assertTrue(data().tom)
    }

    @Test
    fun lagres_og_leses_igjen_etter_omstart() {
        Lager.erstatt(ctx, eksempel); Lager.skrivNaa(ctx); Lager.nullstill()
        assertEquals(eksempel, Lager.last(ctx)); assertEquals(eksempel, Json.fraJson(JSONObject(Json.tilJson(eksempel).toString())))
        start(); assertTrue(finnes(kr(40_000)))
    }

    @Test
    fun belop_leses_slik_folk_skriver_dem() {
        for ((t, ore) in listOf("250" to 25_000L, "99,5" to 9_950L, "99.50" to 9_950L, "1 234,50" to 123_450L, "1.234" to 123_400L, "1.234,50" to 123_450L, "300 kr" to 30_000L, ",50" to 50L)) assertEquals(t, ore, lesBelop(t))
        for (t in listOf("", "abc", "0", "-5", "1,2,3", "1,999", "99999999999")) assertNull(t, lesBelop(t))
        assertEquals("1\u00A0234\u00A0567,05\u00A0kr", kr(123_456_705)); assertEquals("1234,50", feltBelop(123_450)); assertEquals("", feltBelop(0))
    }

    /** Kontoen i databasen, for to telefoner. */
    private inner class FalskKonto(var data: JSONObject?, var oppdatert: String = "2027-01-01T10:00:00+00:00") {
        fun svar(metode: String, sti: String, body: String?): Pair<Int, String> {
            if (!sti.startsWith("/rest/v1/trening_data") || sti.contains("app=eq.felles")) return 200 to "[]"
            fun rad() = org.json.JSONArray().put(JSONObject().put("data", JSONObject(data.toString())).put("oppdatert", oppdatert)).toString()
            if (metode == "GET") { assertTrue("Feil app: $sti", sti.contains("app=eq.e4")); return 200 to (if (data == null) "[]" else rad()) }
            val b = JSONObject(body!!)
            if (metode == "PATCH") {
                val krav = Regex("oppdatert=eq\\.([^&]*)").find(sti)?.let { java.net.URLDecoder.decode(it.groupValues[1], "UTF-8") }
                if (data == null || krav != oppdatert) return 200 to "[]"
            } else { assertEquals("e4", b.getString("app")); if (data != null && !sti.contains("on_conflict")) return 409 to "{}" }
            data = b.getJSONObject("data"); oppdatert = b.getString("oppdatert")
            return 200 to rad()
        }
    }
    private fun koble(k: FalskKonto) { nettForTest = { m, s, b -> k.svar(m, s, b) } }

    @Test
    fun to_telefoner_slaas_sammen_i_kontoen() {
        Lager.erstatt(ctx, eksempel)
        val annen = eksempel.copy(kategorier = listOf(mat.copy(ramme = 150_000, endret = 5), lonn), poster = eksempel.poster.map { if (it.id == "c") it.copy(slettet = true, endret = 5) else it } + Post("x", Slag.UTGIFT, 1_000, mat.id, dag, "", 5))
        val k = FalskKonto(Json.tilJson(annen).put("nyttfelt", "beholdes")); koble(k)
        val her = Handling.nyPost(ctx, Slag.UTGIFT, 2_000, mat.id, dag, "")
        kjor { assertTrue(Sky.push(ctx)) }
        for (d in listOf(data(), Json.fraJson(k.data!!))) {
            assertEquals(150_000L, d.kategori(mat.id)!!.ramme); assertTrue(d.poster.first { it.id == "c" }.slettet)
            assertEquals(setOf("a", "b", "x", her), d.poster.filter { !it.slettet }.map { it.id }.toSet())
        }
        assertEquals("beholdes", k.data!!.getString("nyttfelt")); assertFalse(Sky.harUlagret(ctx, "test"))
    }

    @Test
    fun slett_alt_kommer_ikke_tilbake_fra_en_annen_telefon() {
        Lager.erstatt(ctx, eksempel); val k = FalskKonto(Json.tilJson(eksempel)); koble(k)
        kjor { assertTrue(Sky.slettAlt(ctx)) }
        assertTrue(data().tom); assertTrue(Json.fraJson(k.data!!).tom)
        Lager.erstatt(ctx, eksempel); kjor { Sky.hent(ctx) }
        assertTrue("Dataene kom tilbake", data().tom); assertTrue("Dataene ble sendt opp igjen", Json.fraJson(k.data!!).tom)
        Handling.nyPost(ctx, Slag.UTGIFT, 100, "", dag, ""); kjor { Sky.push(ctx) }
        assertEquals(1, Json.fraJson(k.data!!).poster.size)
    }

    @Test
    fun slett_alt_finnes_i_innstillingene_og_utlogging_rydder_telefonen() {
        Lager.erstatt(ctx, eksempel); Lager.skrivNaa(ctx); start(); trykkB("Innstillinger")
        trykk("Slett alle dataene mine"); assertTrue(finnes("Slett alt i Pæng")); trykk("Avbryt"); assertFalse(data().tom)
        rule.runOnUiThread { Konto.loggUt(ctx) }
        assertTrue(ctx.filesDir.listFiles().orEmpty().none { it.name.startsWith("e4-") })
    }

    @Test
    fun de_samme_temaene_som_i_de_andre_appene_kan_velges() {
        start(); trykkB("Innstillinger")
        for (t in Tema.entries) assertTrue("${t.tekst} mangler", finnes(t.tekst))
        assertTrue(finnes("Samme tema i alle appene"))
        for (t in listOf(Tema.CREEPY_CUTE, Tema.STJERNE)) { trykk(t.tekst); assertEquals(t, no.sparhell.felles.Fargetema.valgt.value) }
    }

    private fun bokser() = rule.onAllNodes(hasTestTag("lesebakgrunn")).fetchSemanticsNodes().size

    /** Teksten med denne ordlyden skal ligge inni en boks (en forelder med testTag «lesebakgrunn»). */
    private fun iBoks(tekst: String) = rule.onAllNodes(hasText(tekst, substring = false) and androidx.compose.ui.test.hasAnyAncestor(hasTestTag("lesebakgrunn"))).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun temaer_med_tegning_faar_halvgjennomsiktige_bokser_bak_teksten() {
        Lager.erstatt(ctx, eksempel); start()
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, Tema.CREEPY_CUTE) }; rule.waitForIdle()
        // Toppen, månedvelgeren, overskriftene og kortene på Oversikt har boks bak seg.
        assertTrue("Oversikt mangler bokser", bokser() >= 4)
        assertTrue("Tallene ligger uten boks", iBoks("Inntekter") || iBoks("Utgifter og rammer"))
        trykk("Alle beløp"); assertTrue("Alle beløp mangler bokser", bokser() >= 3)
        for (t in listOf("Alle", "Inntekter", "Utgifter")) assertTrue("Filterknappen $t ligger uten boks", iBoks(t))
        trykk("Kontoer"); assertTrue("Kontoer mangler bokser", bokser() >= 4)
        trykk("Rapport"); assertTrue("Rapport mangler bokser", bokser() >= 3)
        rule.runOnUiThread { no.sparhell.felles.Skjul.aktiv.value = true }; rule.waitForIdle()
        assertTrue(finnes("Tallene dine er skjult"))
        rule.runOnUiThread { no.sparhell.felles.Skjul.aktiv.value = false }; rule.waitForIdle()
        trykkB("Innstillinger")
        for (t in listOf("Innstillinger", "Tema", "Hva er nytt", "Konto")) assertTrue("$t i Innstillinger ligger uten boks", iBoks(t))
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, Tema.LYST) }; rule.waitForIdle()
        assertEquals("Temaer uten tegning skal være uendret", 0, bokser())
    }

    @Test
    fun belopene_vises_aldri_i_skjermbildet_til_claude() {
        Lager.erstatt(ctx, eksempel); start(); assertTrue(no.sparhell.felles.Skjul.iDenneAppen)
        rule.runOnUiThread { no.sparhell.felles.Skjul.aktiv.value = true }; rule.waitForIdle(); assertTrue(finnes("Tallene dine er skjult"))
        rule.runOnUiThread { no.sparhell.felles.Skjul.aktiv.value = false }; rule.waitForIdle(); assertFalse(finnes("Tallene dine er skjult"))
    }

    /** Fra Claude-knappen på hovedskjermen: meldingen lagres på denne appen, og funksjonen som svarer, får vite hvilken app det er. */
    @Test
    fun chatten_aapnes_fra_appen_og_sender_som_e4() {
        val sendt = java.util.Collections.synchronizedList(mutableListOf<Pair<String, JSONObject>>())
        nettForTest = { m, s, b -> if (m == "POST" && b != null) sendt += s to JSONObject(b); if (m == "GET") 200 to "[]" else 201 to "[{}]" }
        start(); rule.runOnUiThread { no.sparhell.felles.apneClaude.value = true }
        rule.waitUntil(10_000) { rule.onAllNodesWithContentDescription("Send").fetchSemanticsNodes().isNotEmpty() }
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Testmelding"); rule.waitForIdle()
        rule.waitUntil(10_000) { runCatching { rule.onNodeWithContentDescription("Send").assertIsEnabled() }.isSuccess }
        rule.onNodeWithContentDescription("Send").performClick()
        // Sendingen går videre på hovedtråden etter hvert nettkall, så den må få kjøre mens testen venter.
        rule.waitUntil(10_000) { rule.waitForIdle(); sendt.any { it.first.startsWith("/functions/v1/trening-claude") } }
        assertEquals("e4", sendt.first { it.first.startsWith("/rest/v1/trening_meldinger") }.second.getString("app"))
        assertEquals("e4", sendt.first { it.first.startsWith("/functions/v1/trening-claude") }.second.getString("app"))
    }

    /** Hun kan ha den tomme appen fra før: første gang innholdet åpnes, får hun se hva som er nytt. */
    @Test
    fun hva_er_nytt_vises_etter_oppdatering_fra_den_tomme_appen() {
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", "0.1.0").commit(); Oppdatering.boblenLukket.value = false
        start(); vent("Ny versjon installert"); trykk("Trykk for å se hva som er nytt"); vent("Versjon ${Oppdatering.versjon(ctx)}"); assertTrue(finnes("ramme per kategori"))
    }

    /** Dobbelt så stor skrift: det viktigste kan fortsatt nås og brukes. */
    @Test
    fun stor_skrift_hindrer_ikke_bruk() {
        Lager.erstatt(ctx, eksempel)
        rule.setContent {
            val t = androidx.compose.ui.platform.LocalDensity.current
            androidx.compose.runtime.CompositionLocalProvider(androidx.compose.ui.platform.LocalDensity provides androidx.compose.ui.unit.Density(t.density, 2f)) { ElisabethTema { NyApp() } }
        }
        rule.waitForIdle(); nytt("Utgift", "10", "Mat"); assertEquals(3_000L + 38_000L, data().sum(januar, Slag.UTGIFT))
        trykkB("Innstillinger"); assertTrue(finnes("Samme tema i alle appene"))
    }

    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun skjermbilder_med_oppdiktede_data() {
        val bilde = { navn: String -> rule.waitForIdle(); com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/paeng-$navn.png") }
        start(); vent("Klar når du er"); bilde("1-tom")
        val moro = Kategori("std-moro", "Moro", Slag.UTGIFT, 30_000, 1, 1); val bolig = Kategori("std-bolig", "Bolig", Slag.UTGIFT, 0, 2, 1)
        rule.runOnUiThread { Lager.erstatt(ctx, eksempel.copy(kategorier = listOf(mat, moro, bolig, lonn), poster = eksempel.poster + Post("d", Slag.UTGIFT, 34_550, moro.id, dag.minusDays(1), "Testkjøp D", 1) + Post("e", Slag.UTGIFT, 210_000, bolig.id, dag.minusDays(8), "", 1))) }
        bilde("2-oversikt"); trykkB("Nytt beløp"); skriv("belop", "120"); bilde("3-nytt-belop"); trykk("Avbryt")
        trykk("Mat"); bilde("4-ramme"); trykk("Ferdig"); trykk("Alle beløp"); bilde("5-alle-belop")
        val eget = no.sparhell.felles.Fargetema.valgt.value
        for (t in listOf(Tema.LYST, Tema.CREEPY_CUTE)) { rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, t) }; trykk("Oversikt"); bilde("6-${t.name.lowercase()}") }
        rule.runOnUiThread { no.sparhell.felles.Fargetema.sett(ctx, eget) }
    }

    // ── Den tomme appen (23.12.2026). Skallet er byttet ut med innholdet; disse prøver fellesmodulen. ──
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

    // ── Kontoer og rapport. Bare oppdiktede tall. ──
    @Test
    fun kontoer_legges_til_endres_og_slettes_og_rapporten_regner_beholdning_minus_gjeld() {
        start(); trykk("Kontoer")
        assertTrue("Tomtilstand mangler", finnes("Ingen kontoer ennå"))
        // Ny brukskonto
        trykkB("Ny konto"); skriv("navn", "Testkonto A"); skriv("saldo", "1000"); trykk("Lagre kontoen")
        // Ny sparing
        trykk("Ny sparing"); skriv("navn", "Testsparing B"); skriv("saldo", "500"); trykk("Lagre kontoen")
        // Ny gjeld
        trykk("Ny gjeld"); skriv("navn", "Testgjeld C"); skriv("saldo", "300"); trykk("Lagre kontoen")
        assertEquals(listOf(KontoType.BRUK, KontoType.SPARING, KontoType.GJELD), data().aktiveKontoer().map { it.type })
        assertEquals(120_000L, data().beholdning())
        assertTrue(finnes("Testkonto A") && finnes("Testsparing B") && finnes("Testgjeld C"))
        // Rapport
        trykk("Rapport")
        assertTrue("Totalen mangler", finnes(kr(120_000)))
        assertTrue("Oppdeling mangler", finnes(kr(100_000)) && finnes(kr(50_000)) && finnes("−" + kr(30_000)))
        // Endre navn, type og saldo
        trykk("Kontoer"); trykk("Testkonto A")
        skriv("navn", "Nytt navn A"); trykk("Sparing"); skriv("saldo", "2000")
        val k = data().aktiveKontoer().first { it.navn == "Nytt navn A" }
        assertEquals(KontoType.SPARING, k.type); assertEquals(200_000L, k.saldo)
        assertEquals(220_000L, data().beholdning())
        // Slett, og angre
        trykk("Slett kontoen")
        assertTrue(data().aktiveKontoer().none { it.id == k.id })
        assertEquals(20_000L, data().beholdning())
        trykk("Angre")
        assertEquals(220_000L, data().beholdning())
    }

    @Test
    fun kontoene_lagres_pa_telefonen_og_i_kontoen_og_flettes() {
        val a = Konto("k1", "Testkonto A", KontoType.BRUK, 10_000, 0, 5)
        val d = Data(kontoer = listOf(a))
        assertEquals(d, Json.fraJson(JSONObject(Json.tilJson(d).toString())))
        Lager.erstatt(ctx, d); Lager.skrivNaa(ctx); Lager.nullstill()
        assertEquals(d, Lager.last(ctx))
        val b = a.copy(saldo = 20_000, endret = 9); val c = Konto("k2", "Testgjeld B", KontoType.GJELD, 5_000, 0, 6)
        assertEquals(setOf(b, c), Flett.flett(d, Data(kontoer = listOf(b, c))).kontoer.toSet())
        assertFalse(d.tom); assertEquals(15_000L, Flett.flett(d, Data(kontoer = listOf(b, c))).beholdning())
    }
}
