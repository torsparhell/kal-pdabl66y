package no.sparhell.symptomer

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Skjul
import no.sparhell.felles.angreBoble
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.LocalDate

/**
 * Funksjonstester: trykker seg gjennom Symptomer slik Elisabeth gjør, og sjekker både skjermen og det som er lagret.
 * Kjøres før hvert bygg (.github/workflows/symptomer-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Bare OPPDIKTEDE data – ingen nett, ingen database (Elisabeths data er hellige).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()
    private val naa: Instant = Instant.parse("2027-01-20T09:00:00Z")
    private val idag: LocalDate get() = Klokke.idag()

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        settOppAppInfo()
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit()
            .putString("id", "test").putString("epost", "test@eksempel.no").commit()
        Konto.init(ctx)
        Lager.nullstill()
        Klokke.naa = { naa }
        angreBoble.value = null
        Vaner.perDag.value = emptyMap()
        Helse.sovn.value = emptyMap()
        Oppdatering.nyVersjon.value = null
        Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
    }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    private fun startMed(d: Data) { Lager.erstatt(ctx, d) }
    private fun start() { rule.setContent { ElisabethTema { SymptomerApp() } }; rule.waitForIdle() }

    /** Trykker på knappen/brikken med teksten (sammenslått tre, så det er selve den klikkbare noden som trykkes). */
    private fun trykk(tekst: String) {
        val node = rule.onAllNodesWithText(tekst).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick(); rule.waitForIdle()
    }
    private fun trykkBeskrivelse(tekst: String) {
        rule.onAllNodesWithContentDescription(tekst).onFirst().performClick(); rule.waitForIdle()
    }
    private fun finnes(tekst: String, substring: Boolean = false) =
        rule.onAllNodesWithText(tekst, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private val hodepine = Symptom("h", "Hodepine", Type.EPISODE, rekkefolge = 0, endret = 1)
    private val arm = Symptom("a", "Venstre arm", Type.FAST, vanlig = 3, fysioPerUke = 3, rekkefolge = 1, endret = 1)
    private val klar = Data(symptomer = listOf(hodepine, arm), inn = Innstillinger(oppsettFerdig = true, endret = 1))

    @Test
    fun forste_oppstart_velger_symptomer_og_faste_plager() {
        startMed(Data())
        start()
        assertTrue(finnes("Hva vil du følge med på?"))
        trykk("Arm")
        // «Fast plage» for Arm: den siste av radene (Hodepine, Mage, Arm).
        rule.onAllNodesWithText("Fast plage", useUnmergedTree = true).fetchSemanticsNodes().let { assertEquals(3, it.size) }
        rule.onAllNodesWithText("Fast plage", useUnmergedTree = true)[2].performClick(); rule.waitForIdle()
        trykk("Start")
        val d = data()
        assertTrue(d.inn.oppsettFerdig)
        assertEquals(listOf("Hodepine", "Mage", "Arm"), d.aktive.map { it.navn })
        assertEquals(Type.FAST, d.aktive.first { it.navn == "Arm" }.type)
        assertTrue("Startskjermen vises", finnes("Faste plager", substring = true))
    }

    @Test
    fun hodepine_logges_med_to_trykk_og_avsluttes_med_over() {
        startMed(klar)
        start()
        trykk("Hodepine")
        trykkBeskrivelse("Styrke 6")
        val h = data().logget.single()
        assertEquals(6, h.styrke); assertTrue("Episoder pågår til hun trykker Over", h.pagaar)
        assertTrue(finnes("Hodepine 6 lagret"))
        trykk("Ferdig")
        assertTrue(finnes("Pågår nå"))
        trykk("Over")
        val etter = data().logget.single()
        assertFalse(etter.pagaar); assertNotNull(etter.slutt)
    }

    @Test
    fun fast_plage_logges_som_verre_og_pagaar_ikke() {
        startMed(klar)
        start()
        trykkBeskrivelse("Venstre arm, logg at den er verre")
        trykkBeskrivelse("Styrke 7")
        val h = data().logget.single()
        assertEquals("a", h.symptomId); assertEquals(7, h.styrke); assertFalse(h.pagaar)
    }

    @Test
    fun fysio_gjort_teller_per_uke() {
        startMed(klar)
        start()
        assertTrue(finnes("Fysioøvelser 0 av 3 denne uka", substring = true))
        trykk("Gjort")
        assertEquals(1, data().fysioDenneUka("a", idag))
        assertTrue(finnes("Fysioøvelser 1 av 3 denne uka", substring = true))
    }

    @Test
    fun angre_fjerner_loggingen_igjen() {
        startMed(klar)
        Handling.logg(ctx, hodepine, 5)
        assertEquals(1, data().logget.size)
        angreBoble.value!!.angre!!.invoke()
        assertEquals(0, data().logget.size)
        assertEquals("Slettet ligger igjen som merke, så den ikke kommer tilbake ved synk", 1, data().hendelser.size)
    }

    @Test
    fun bra_dag_og_mens_kan_merkes() {
        startMed(klar.copy(inn = klar.inn.copy(syklusPa = true)))
        start()
        trykk("Bra dag")
        assertTrue("Bra dag lagret", data().erBraDag(idag))
        trykk("Mens startet")
        assertEquals(1, data().mensDag(idag))
        assertTrue(finnes("Mens dag 1"))
    }

    @Test
    fun monstre_viser_sammenheng_med_vann_og_sier_fra_nar_det_er_for_tidlig() {
        // 30 kjente dager: hodepine på 6 av 8 dager med lite vann, 2 av 22 ellers.
        val dager = (0 until 30).map { idag.minusDays(it.toLong()) }
        val liteVann = dager.take(8).toSet()
        val hode = dager.filterIndexed { i, d -> (d in liteVann && i < 6) || (d !in liteVann && i in 10..11) }
        val logget = hode.mapIndexed { i, d -> Hendelse("e$i", "h", d.atTime(10, 0).atZone(Klokke.sone).toInstant(), 5, endret = 1) }
        val gode = (dager.toSet() - hode.toSet()).associateWith { GodDag(true, 1) }
        Vaner.perDag.value = dager.associateWith { Dagsfakta(vannMl = if (it in liteVann) 600 else 2000) }
        val funn = Analyse.funn(klar.copy(hendelser = logget, godeDager = gode), idag)
        val s = funn.filterIsInstance<Analyse.Funn.Sammenheng>().single()
        assertTrue(s.tekst.contains("under 1 l vann"))
        assertEquals(6, s.med); assertEquals(8, s.antallMed); assertEquals(2, s.uten)

        val tidlig = Analyse.funn(klar.copy(hendelser = logget.take(2)), idag)
        assertTrue(tidlig.any { it is Analyse.Funn.ForTidlig })
    }

    @Test
    fun vann_og_kaffe_leses_fra_vaner() {
        val vaner = JSONObject("""{"vaner":[{"id":"v1","type":"TELL","navn":"Drikke vann","enhet":"glass"},{"id":"k1","type":"TELL","navn":"Kaffe","enhet":""}],
            "logg":{"v1":{"2027-01-19":4},"k1":{"2027-01-19":3}}}""")
        val f = Vaner.tolk(vaner)[LocalDate.of(2027, 1, 19)]!!
        assertEquals(1000, f.vannMl); assertEquals(3, f.kaffe)
    }

    @Test
    fun to_telefoner_slas_sammen_uten_at_noe_forsvinner() {
        val a = klar.copy(hendelser = listOf(Hendelse("1", "h", naa, 4, endret = 10)))
        val b = klar.copy(hendelser = listOf(Hendelse("1", "h", naa, 4, endret = 5, slettet = false), Hendelse("2", "a", naa, 6, endret = 6)))
        val f = Flett.flett(a, b)
        assertEquals(setOf("1", "2"), f.hendelser.map { it.id }.toSet())
        val slettetPaB = b.copy(hendelser = listOf(Hendelse("1", "h", naa, 4, endret = 20, slettet = true)))
        assertTrue(Flett.flett(a, slettetPaB).hendelser.single { it.id == "1" }.slettet)
    }

    @Test
    fun data_lagres_og_leses_inn_igjen() {
        val d = klar.copy(
            hendelser = listOf(Hendelse("1", "h", naa, 6, topp = 7, slutt = naa.plusSeconds(3600), sted = "Tinning", tatt = "Paracet", virket = 1, utlosere = listOf("Stress"), endret = 3)),
            fysio = listOf(Fysio("f", "a", naa, 2)), mens = listOf(Mens("m", idag, null, endret = 2)),
            godeDager = mapOf(idag.minusDays(1) to GodDag(true, 2)),
        )
        assertEquals(d, Json.fraJson(Json.tilJson(d)))
    }

    @Test
    fun skjermbildet_til_claude_skjuler_tallene() {
        assertTrue("Symptomer skal alltid skjule tallene i skjermbildet til Claude", Skjul.iDenneAppen)
    }

    @Test
    fun hjalp_det_vises_etter_to_timer_og_lagrer_svaret() {
        startMed(klar.copy(hendelser = listOf(Hendelse("1", "h", naa.minusSeconds(3 * 3600), 6, tatt = "Paracet", endret = 1))))
        start()
        assertTrue(finnes("Hjalp Paracet?"))
        trykk("Litt")
        assertEquals(1, data().logget.single().virket)
        assertNull(rule.onAllNodesWithText("Hjalp Paracet?").fetchSemanticsNodes().firstOrNull())
    }
}
