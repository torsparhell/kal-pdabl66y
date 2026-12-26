package no.sparhell.symptomer

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.onNodeWithText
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
import java.time.Duration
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
    private val fast = Symptom("a", "Testplage", Type.FAST, vanlig = 3, fysioPerUke = 3, rekkefolge = 1, endret = 1)
    private val klar = Data(symptomer = listOf(hodepine, fast), inn = Innstillinger(oppsettFerdig = true, endret = 1))

    @Test
    fun forste_oppstart_velger_symptomer_og_faste_plager() {
        startMed(Data())
        start()
        assertTrue(finnes("Hva vil du følge med på?"))
        trykk("Kne")
        // «Fast plage» for Kne: den siste av radene (Hodepine, Mage, Kne).
        rule.onAllNodesWithText("Fast plage", useUnmergedTree = true).fetchSemanticsNodes().let { assertEquals(3, it.size) }
        rule.onAllNodesWithText("Fast plage", useUnmergedTree = true)[2].performClick(); rule.waitForIdle()
        trykk("Start")
        val d = data()
        assertTrue(d.inn.oppsettFerdig)
        assertEquals(listOf("Hodepine", "Mage", "Kne"), d.aktive.map { it.navn })
        assertEquals(Type.FAST, d.aktive.first { it.navn == "Kne" }.type)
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
    fun hodepine_detaljer_side_oye_og_sparklies_lagres_og_vises() {
        startMed(klar)
        start()
        trykk("Hodepine")
        trykkBeskrivelse("Styrke 6")
        assertTrue(finnes("Hvilken side av hodet?"))
        trykk("Venstre")
        trykk("Vondt i øyet")
        trykk("Vondt rundt øyet")
        trykk("Ser sparklies")
        val h = data().logget.single()
        assertEquals("Venstre", h.hodeSide); assertTrue(h.ondtOye); assertTrue(h.ondtRundtOye); assertTrue(h.sparklies)
        // Ett trykk til slår av igjen.
        trykk("Vondt i øyet")
        assertFalse(data().logget.single().ondtOye)
        trykk("Ferdig")
        assertTrue("Vises i dagens logg", finnes("venstre side", substring = true))
        assertTrue(finnes("sparklies", substring = true))
    }

    @Test
    fun hodepine_detaljer_telles_i_monstre_og_pdf() {
        val l = (0 until 4).map { Hendelse("x$it", "h", naa.minusSeconds(it * 86400L), 5, hodeSide = if (it < 3) "Høyre" else "Begge", sparklies = it < 2, endret = 1) }
        val t = Analyse.hodeTelling(l).associate { it.first to it.second }
        assertEquals(3, t["høyre side"]); assertEquals(1, t["begge sider"]); assertEquals(2, t["sparklies"])
        val d = klar.copy(hendelser = l)
        val funn = Analyse.funn(d, idag)
        assertTrue(funn.any { it is Analyse.Funn.Hode && it.tekst == "Hodepine: høyre side" && it.antall == 3 && it.av == 4 })
        assertTrue(Analyse.hodeTall(l).contains("Hodepinedetaljer: sparklies 2 av 4 ganger."))
        // PDF-en bruker akkurat hodeTall (selve PDF-tegningen støttes ikke i testmiljøet).
        assertEquals(listOf("Hodepinedetaljer: høyre side 3 av 4 ganger.", "Hodepinedetaljer: begge sider 1 av 4 ganger.", "Hodepinedetaljer: sparklies 2 av 4 ganger."),
            Analyse.hodeTall(l).filter { it.contains("side") || it.contains("sparklies") })
    }

    @Test
    fun fast_plage_logges_som_verre_og_pagaar_ikke() {
        startMed(klar)
        start()
        trykkBeskrivelse("Testplage, logg at den er verre")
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
            hendelser = listOf(Hendelse("1", "h", naa, 6, topp = 7, slutt = naa.plusSeconds(3600), sted = "Tinning", hodeSide = "Begge", ondtOye = true, ondtRundtOye = true, sparklies = true, tatt = "Paracet", virket = 1, utlosere = listOf("Stress"), endret = 3)),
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

    // --- Rettinger fra kodegjennomgangen 21.12.2026 ---

    @Test
    fun bakgrunnsjobber_vet_hvilken_app_de_er() {
        // Appen setter opp fellesmodulen i Application, ikke bare i MainActivity (varsler når appen er lukket).
        assertTrue(ApplicationProvider.getApplicationContext<android.app.Application>() is SymptomerApplication)
        no.sparhell.felles.AppInfo.nokkel = "app"
        settOppAppInfo()
        assertEquals("symptomer", no.sparhell.felles.AppInfo.nokkel)
    }

    @Test
    fun odelagt_fil_blir_ikke_stille_til_tom_data() {
        val fil = java.io.File(ctx.filesDir, "symptomer-test.json")
        fil.writeText("{ikke json") // balanse-ok
        Lager.nullstill()
        val d = Lager.last(ctx)
        assertTrue(d.symptomer.isEmpty())
        assertTrue(Lager.fraOdelagtFil)
        assertTrue(java.io.File(fil.path + ".bad").exists())
    }

    @Test
    fun lagring_skrives_trygt_til_fila() {
        startMed(Data(symptomer = listOf(hodepine), inn = Innstillinger(oppsettFerdig = true, endret = 1)))
        Lager.skrivNaa(ctx)
        Lager.nullstill()
        assertEquals("Hodepine", Lager.last(ctx).symptomer.single().navn)
        assertFalse(java.io.File(ctx.filesDir, "symptomer-test.json.tmp").exists())
    }

    @Test
    fun tid_kan_rettes_i_ettertid_og_slutt_kan_legges_inn() {
        startMed(klar)
        start()
        trykk("Hodepine")
        trykkBeskrivelse("Styrke 6")
        val id = data().logget.single().id
        assertTrue("Tid vises i arket", finnes("Tid") && finnes("Legg inn sluttid"))
        // Åpner dato-velgeren fra skjermen og avbryter: ingenting endres.
        trykk("Legg inn sluttid")
        assertTrue(finnes("Når gikk det over?", substring = true))
        trykk("Avbryt")
        assertNull(data().logget.single().slutt)
        val start0 = data().logget.single().start
        // Slutt før start og fram i tid avvises, og ingenting endres.
        assertEquals("Slutten kan ikke være før starten.", Handling.settTid(ctx, id, start0, start0.minusSeconds(60)))
        assertEquals("Slutten kan ikke være fram i tid.", Handling.settTid(ctx, id, start0, naa.plusSeconds(60)))
        assertEquals("Starten kan ikke være fram i tid.", Handling.settTid(ctx, id, naa.plusSeconds(60), null))
        assertNull(data().logget.single().slutt); assertTrue(data().logget.single().pagaar)
        // Hun glemte å trykke Over: start i går kveld, slutt i natt.
        val nyStart = naa.minusSeconds(14 * 3600); val nySlutt = naa.minusSeconds(10 * 3600)
        assertNull(Handling.settTid(ctx, id, nyStart, nySlutt))
        val h = data().logget.single()
        assertEquals(nyStart, h.start); assertEquals(nySlutt, h.slutt); assertFalse("Slutt satt = pågår ikke", h.pagaar)
        // Varighet og PDF-linjene bruker de nye tidene.
        val d = data()
        assertEquals(240L, Duration.between(h.start, h.slutt).toMinutes())
        assertTrue(d.paDag(nyStart.dato()).any { it.id == id })
        // Angre setter tilbake.
        angreBoble.value?.angre?.invoke()
        assertNull(data().logget.single().slutt); assertTrue(data().logget.single().pagaar); assertEquals(start0, data().logget.single().start)
        // Lagret på fila.
        Lager.skrivNaa(ctx); Lager.nullstill()
        assertEquals(start0, Lager.last(ctx).logget.single().start)
    }

    @Test
    fun mens_kan_legges_inn_rettes_og_slettes_i_ettertid() {
        startMed(klar.copy(inn = klar.inn.copy(syklusPa = true)))
        val a = idag.minusDays(40); val b = a.plusDays(4)
        // Legges inn på tidligere datoer, med start og slutt.
        assertNull(Handling.leggInnMens(ctx, a, b))
        val m = data().aktiveMens().single()
        assertEquals(a, m.start); assertEquals(b, m.slutt)
        assertEquals(3, data().mensDag(a.plusDays(2)))
        // Avvises uten at noe endres: slutt før start, fram i tid, og overlapp.
        assertEquals("Slutten kan ikke være før starten.", Handling.leggInnMens(ctx, idag.minusDays(10), idag.minusDays(11)))
        assertEquals("Starten kan ikke være fram i tid.", Handling.leggInnMens(ctx, idag.plusDays(1), null))
        assertEquals("Slutten kan ikke være fram i tid.", Handling.leggInnMens(ctx, idag.minusDays(1), idag.plusDays(1)))
        assertEquals("Det er allerede lagt inn en mens i denne perioden.", Handling.leggInnMens(ctx, a.plusDays(2), a.plusDays(8)))
        assertEquals(1, data().aktiveMens().size)
        // Rettes: ny start og slutt. Kalenderen (mensDag) og mønstrene bruker de rettede datoene.
        assertNull(Handling.settMens(ctx, m.id, a.plusDays(1), b.plusDays(1)))
        assertEquals(a.plusDays(1), data().aktiveMens().single().start)
        assertNull("Gammel startdag er ikke lenger mens", data().mensDag(a))
        assertEquals(1, data().mensDag(a.plusDays(1)))
        assertEquals("Slutten kan ikke være før starten.", Handling.settMens(ctx, m.id, a.plusDays(1), a))
        assertEquals(b.plusDays(1), data().aktiveMens().single().slutt)
        // Angre setter tilbake.
        assertNull(Handling.settMens(ctx, m.id, a, b))
        angreBoble.value?.angre?.invoke()
        assertEquals(a.plusDays(1), data().aktiveMens().single().start)
        // Slettes, og angre henter den tilbake.
        Handling.slettMens(ctx, m.id)
        assertTrue(data().aktiveMens().isEmpty()); assertNull(data().mensDag(a.plusDays(2)))
        angreBoble.value?.angre?.invoke()
        assertEquals(1, data().aktiveMens().size)
        // Lagret på fila.
        Lager.skrivNaa(ctx); Lager.nullstill()
        assertEquals(a.plusDays(1), Lager.last(ctx).aktiveMens().single().start)
    }

    @Test
    fun monstre_bruker_rettet_mensstart() {
        val dager = (0 until 30).map { idag.minusDays(it.toLong()) }
        val ekte = idag.minusDays(15)
        val hode = (-2L..2L).map { ekte.plusDays(it) }
        val logget = hode.mapIndexed { i, d -> Hendelse("s$i", "h", d.atTime(10, 0).atZone(Klokke.sone).toInstant(), 5, endret = 1) }
        val gode = (dager.toSet() - hode.toSet()).associateWith { GodDag(true, 1) }
        Vaner.perDag.value = emptyMap()
        // Først lagt inn med feil dato: ingen sammenheng med mensstart.
        startMed(klar.copy(inn = klar.inn.copy(syklusPa = true), hendelser = logget, godeDager = gode))
        assertNull(Handling.leggInnMens(ctx, idag.minusDays(25), idag.minusDays(21)))
        val m = data().aktiveMens().single()
        fun syklusFunn() = Analyse.funn(data(), idag).filterIsInstance<Analyse.Funn.Sammenheng>().filter { it.ikon == "syklus" }
        assertTrue(syklusFunn().isEmpty())
        // Rettet til riktig start: mønstrene, kalenderen og siste mensstart følger de nye datoene.
        assertNull(Handling.settMens(ctx, m.id, ekte, ekte.plusDays(4)))
        val f = syklusFunn().single()
        assertEquals(5, f.med); assertEquals(5, f.antallMed)
        assertEquals(1, data().mensDag(ekte))
        assertNull(data().mensDag(idag.minusDays(25)))
        assertEquals(ekte, data().aktiveMens().last().start)
    }

    @Test
    fun pdf_til_legen_bruker_rettet_mensstart() {
        startMed(klar.copy(inn = klar.inn.copy(syklusPa = true)))
        assertNull(Handling.leggInnMens(ctx, idag.minusDays(60), idag.minusDays(56)))
        val m = data().aktiveMens().single()
        val fra = idag.minusDays(20)
        // Mensen ligger utenfor perioden: ingen mensstart i rapporten.
        assertTrue(Rapport.mensstarter(data(), fra, idag).isEmpty())
        // Rettet til en start innenfor perioden: rapporten får den rettede datoen.
        assertNull(Handling.settMens(ctx, m.id, idag.minusDays(10), idag.minusDays(6)))
        assertEquals(listOf(idag.minusDays(10)), Rapport.mensstarter(data(), fra, idag).map { it.start })
        // Slettet: borte fra rapporten.
        Handling.slettMens(ctx, m.id)
        assertTrue(Rapport.mensstarter(data(), fra, idag).isEmpty())
    }

    @Test
    fun mens_rettes_fra_kalenderen() {
        startMed(klar.copy(inn = klar.inn.copy(syklusPa = true), mens = listOf(Mens("m1", idag.minusDays(20), idag.minusDays(16), endret = 1))))
        start()
        trykk("Kalender")
        assertTrue("Mens vises med Rett-knapp", finnes("Mens") && finnes("Rett"))
        trykk("Legg inn mens")
        assertTrue(finnes("Legg inn slutt") && finnes("Endre start"))
        trykk("Endre start")
        assertTrue(finnes("Når startet mensen?", substring = true))
        trykk("Avbryt")
        assertEquals(1, data().aktiveMens().size)
        trykk("Lagre")
        assertEquals("Ny periode fra valgt dag", 2, data().aktiveMens().size)
        trykk("Rett")
        trykk("Slett mens")
        assertEquals(1, data().aktiveMens().size)
    }

    @Test
    fun logg_for_en_tidligere_dag() {
        startMed(Data(symptomer = listOf(hodepine), inn = Innstillinger(oppsettFerdig = true, endret = 1)))
        val igaar = idag.minusDays(1)
        Handling.logg(ctx, hodepine, 6, igaar)
        val h = data().logget.single()
        assertEquals(igaar, h.start.atZone(Klokke.sone).toLocalDate())
        assertFalse(h.pagaar)
    }

    @Test
    fun logg_ut_med_ulagrede_endringer_spor_forst() {
        startMed(Data(symptomer = listOf(hodepine), inn = Innstillinger(oppsettFerdig = true, endret = 1)))
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putBoolean("ulagret-test", true).commit()
        rule.setContent { ElisabethTema { val l = no.sparhell.felles.rememberLoggUt(); androidx.compose.material3.TextButton(onClick = l) { androidx.compose.material3.Text("Logg ut") } } }
        rule.waitForIdle()
        trykk("Logg ut")
        assertTrue(finnes("Logg ut når de er sendt"))
        assertTrue(finnes("Logg ut og kast endringene"))
        assertNotNull(Konto.innlogget.value)
        trykk("Avbryt")
        assertNotNull(Konto.innlogget.value)
    }

    // --- Uavhengig kontroll 22.12.2026 ---

    /** Skjemaet lukkes ved rotering. Teksten skal ikke dukke opp i neste «Nytt symptom». */
    /** Ekte rotering: skjermen lages på nytt (arkene har sitt eget minne, så StateRestorationTester ser ikke feilen). */
    private val appen: @androidx.compose.runtime.Composable () -> Unit = { ElisabethTema { SymptomerApp() } }
    private fun vis() { rule.runOnUiThread { rule.activity.setContent(content = appen) }; rule.waitForIdle() }
    private fun roter() { rule.activityRule.scenario.recreate(); vis() }

    @Test
    fun nytt_symptom_starter_tomt_etter_rotering() {
        startMed(klar)
        vis()
        trykk("Nytt")
        rule.onNodeWithText("Hva kjenner du?").performTextInput("Svimmel")
        rule.waitForIdle()
        roter()
        if (!finnes("Hva kjenner du?")) trykk("Nytt")
        assertTrue(finnes("Hva kjenner du?"))
        assertFalse("Gammel tekst sto i skjemaet", finnes("Svimmel"))
    }

    @Test
    fun hjalp_det_kommer_to_timer_etter_at_hun_tok_noe() {
        val h = Hendelse("h1", hodepine.id, naa.minusSeconds(3 * 3600), 6, pagaar = true, endret = 1)
        startMed(klar.copy(hendelser = listOf(h)))
        Handling.tok(ctx, "h1", "Paracet")
        start()
        assertFalse("Spurte med en gang hun tok det", finnes("Hjalp Paracet?"))
        Klokke.naa = { naa.plusSeconds(2 * 3600 + 60) }
        Lager.endre(ctx) { it.copy(inn = it.inn.copy(endret = 2)) }
        rule.waitForIdle()
        assertTrue("Spurte aldri", finnes("Hjalp Paracet?"))
    }

    @Test
    fun angre_sletter_ikke_det_den_andre_telefonen_logget_imens() {
        startMed(klar)
        val min = Handling.logg(ctx, hodepine, 5)
        val angre = angreBoble.value!!.angre!!
        Lager.flettInn(ctx) { it.copy(hendelser = it.hendelser + Hendelse("annen", fast.id, naa, 3, endret = 5)) }
        angre()
        assertFalse("Det fra den andre telefonen ble slettet", data().hendelser.single { it.id == "annen" }.slettet)
        assertTrue(data().hendelser.single { it.id == min }.slettet)
    }

    @Test
    fun kveldsvarselet_gaar_aldri_foer_kl_20() {
        val sone = java.time.ZoneId.of("Europe/Oslo")
        for (t in listOf("2027-01-20T19:59:30", "2027-01-20T20:00:01", "2027-03-27T21:00:00")) {
            val n = java.time.LocalDateTime.parse(t).atZone(sone)
            val da = n.plusNanos(Kveld.ventMs(n) * 1_000_000)
            assertEquals("Gikk av $da", 20, da.hour); assertEquals(0, da.minute)
        }
    }

    @Test
    fun mensperioden_blir_lengre_naar_health_connect_har_flere_dager() {
        val d = LocalDate.of(2027, 1, 10)
        val m = Mens("hc-$d", d, d, fraHelse = true)
        assertEquals(d.plusDays(4), Helse.medNySlutt(listOf(m), mapOf("hc-$d" to d.plusDays(4))).single().slutt)
        // Det hun har slettet eller skrevet selv, røres ikke.
        assertEquals(d, Helse.medNySlutt(listOf(m.copy(slettet = true)), mapOf("hc-$d" to d.plusDays(4))).single().slutt)
    }

    @Test
    fun bra_dag_etter_midnatt_gjelder_den_nye_dagen() {
        val i = Klokke.idag()
        Klokke.naa = { i.atTime(23, 59, 0).atZone(Klokke.sone).toInstant() }
        startMed(klar)
        start()
        Klokke.naa = { i.plusDays(1).atTime(0, 0, 5).atZone(Klokke.sone).toInstant() }
        rule.mainClock.advanceTimeBy(70_000); rule.waitForIdle()
        trykk("Bra dag")
        assertTrue("Gårsdagen ble merket", data().erBraDag(i.plusDays(1)))
        assertFalse(data().erBraDag(i))
    }

    /** Testene skal aldri nå nettet: feilloggen deres havnet i den ekte tabellen og ga falske alarmer. */
    @Test
    fun testene_sender_aldri_noe_til_nettet() {
        assertTrue(no.sparhell.felles.iTest)
        no.sparhell.felles.nettForTest = null
        assertEquals(0, kotlinx.coroutines.runBlocking { no.sparhell.felles.http("GET", "/rest/v1/").kode })
    }

    // --- Synk mot en oppdiktet konto (aldri nett) ---

    /** Oppfører seg som tabellen i databasen: PATCH gjelder bare når «oppdatert» er lik, POST med on_conflict skriver over. */
    private inner class FalskKonto(val tabell: String, var data: org.json.JSONObject?, var oppdatert: String = "2027-01-01T10:00:00+00:00") {
        /** Den andre telefonen lagrer rett før denne telefonen skriver (én gang). */
        var rettForSkriving: (() -> Unit)? = null
        /** Noe skjer på telefonen mens kontoen leses (én gang). */
        var mensViLeser: (() -> Unit)? = null
        fun svar(metode: String, sti: String, body: String?): Pair<Int, String> {
            if (!sti.startsWith("/rest/v1/$tabell")) return 200 to "[]"
            fun rad() = org.json.JSONArray().put(org.json.JSONObject().put("data", org.json.JSONObject(data.toString())).put("oppdatert", oppdatert)).toString()
            if (metode == "GET") { val r = if (data == null) "[]" else rad(); mensViLeser?.let { mensViLeser = null; it() }; return 200 to r }
            rettForSkriving?.let { rettForSkriving = null; it() }
            val b = org.json.JSONObject(body!!)
            if (metode == "PATCH") {
                val krav = Regex("oppdatert=eq\\.([^&]*)").find(sti)?.let { java.net.URLDecoder.decode(it.groupValues[1], "UTF-8") }
                if (data == null || krav != oppdatert) return 200 to "[]"
            } else if (data != null && !sti.contains("on_conflict")) return 409 to "{}"
            data = b.getJSONObject("data"); oppdatert = b.getString("oppdatert")
            return 200 to rad()
        }
    }

    private fun koble(k: FalskKonto) {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet")
            .putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        no.sparhell.felles.nettForTest = { m, s, b -> k.svar(m, s, b) }
    }

    @org.junit.After
    fun kobleFra() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().remove("access").commit()
        no.sparhell.felles.nettForTest = { _, _, _ -> 0 to "" }
    }

    /** Kjører nettdelen i en egen tråd, mens hovedtråden får gjøre sitt. */
    private fun kjor(f: suspend () -> Unit) {
        var feil: Throwable? = null
        val t = Thread { runCatching { kotlinx.coroutines.runBlocking { f() } }.onFailure { feil = it } }.apply { start() }
        val slutt = System.currentTimeMillis() + 20_000
        while (t.isAlive && System.currentTimeMillis() < slutt) { org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle(); Thread.sleep(5) }
        feil?.let { throw it }
        assertFalse("Nettdelen ble aldri ferdig", t.isAlive)
    }


    /** Går klokka på den andre telefonen foran, skal endringen hun gjør her likevel gjelde. */
    @Test
    fun endring_her_gjelder_selv_om_den_andre_telefonens_klokke_gaar_foran() {
        startMed(klar)
        val foran = naa.plusSeconds(30L * 86400).toEpochMilli()
        val k = FalskKonto("trening_data", Json.tilJson(klar.copy(hendelser = listOf(Hendelse("x", hodepine.id, naa, 4, endret = foran))))); koble(k)
        kjor { Sky.hent(ctx) }
        Handling.endre(ctx, "x") { it.copy(styrke = 8, topp = 8) }
        kjor { Sky.push(ctx) }
        assertEquals("Endringen ble forkastet", 8, data().hendelser.single { it.id == "x" }.styrke)
        assertEquals(8, Json.fraJson(k.data!!).hendelser.single { it.id == "x" }.styrke)
    }

    /** «Slett alle dataene mine»: en annen telefon skal ikke sende dem opp igjen. */
    @Test
    fun slett_alt_kommer_ikke_tilbake_fra_en_annen_telefon() {
        val mitt = klar.copy(hendelser = listOf(Hendelse("x", hodepine.id, naa, 4, endret = 5)))
        startMed(mitt)
        val k = FalskKonto("trening_data", Json.tilJson(mitt)); koble(k)
        kjor { assertTrue(Sky.slettAlt(ctx)) }
        assertTrue(Json.fraJson(k.data ?: JSONObject()).hendelser.isEmpty())
        assertFalse(data().inn.oppsettFerdig)
        // Den andre telefonen har fortsatt alt, og henter.
        startMed(mitt)
        kjor { Sky.hent(ctx) }
        assertTrue("Dataene kom tilbake", data().hendelser.isEmpty() && data().symptomer.isEmpty())
        assertTrue("Dataene ble sendt opp igjen", Json.fraJson(k.data!!).hendelser.isEmpty())
        // Det hun logger etterpå, blir stående.
        val nytt = Handling.nyttSymptom(ctx, "Kne", Type.FAST)
        Handling.logg(ctx, nytt, 3)
        kjor { Sky.push(ctx) }
        assertEquals(1, Json.fraJson(k.data!!).hendelser.size)
    }

    @Test
    fun uleselig_konto_skrives_ikke_over() {
        startMed(klar)
        val k = FalskKonto("trening_data", JSONObject("{}")); koble(k)
        no.sparhell.felles.nettForTest = { m, s, b -> if (m == "GET") 200 to """[{"data":"rart","oppdatert":"2027-01-01T10:00:00+00:00"}]""" else k.svar(m, s, b) }
        kjor { assertFalse(Sky.push(ctx)) }
        assertEquals("Kontoen ble skrevet over", "{}", k.data.toString())
    }

    @Test
    fun angre_ny_styrke_beholder_notatet_hun_skrev_etterpaa() {
        startMed(klar.copy(hendelser = listOf(Hendelse("x", hodepine.id, naa, 4, pagaar = true, endret = 5))))
        Handling.nyStyrke(ctx, "x", 7)
        val angre = angreBoble.value!!.angre!!
        Handling.endre(ctx, "x") { it.copy(notat = "Etter jobb") }
        angre()
        val h = data().hendelser.single()
        assertEquals(4, h.styrke); assertEquals(4, h.topp)
        assertEquals("Notatet ble borte", "Etter jobb", h.notat)
    }

    @Test
    fun utlogging_lar_ingen_helsedata_ligge_igjen() {
        startMed(klar); Lager.skrivNaa(ctx)
        java.io.File(ctx.filesDir, "symptomer-test.json.bad").writeText("gammel kopi")
        java.io.File(ctx.cacheDir, "rapporter").mkdirs()
        java.io.File(ctx.cacheDir, "rapporter/Symptomlogg.pdf").writeText("pdf")
        Sky.forsteHentingFerdig.value = true
        Vaner.perDag.value = mapOf(idag to Dagsfakta(vannMl = 500))
        Konto.loggUt(ctx)
        assertTrue(ctx.filesDir.listFiles().orEmpty().none { it.name.startsWith("symptomer-") })
        assertFalse(java.io.File(ctx.cacheDir, "rapporter/Symptomlogg.pdf").exists())
        assertTrue(Vaner.perDag.value.isEmpty())
        assertFalse("Neste innlogging viser oppstartsskjermen før kontoen er hentet", Sky.forsteHentingFerdig.value)
    }

    /** Tvungen utlogging rett etter en endring: det siste hun skrev, skal ligge i fila til hun logger inn igjen. */
    @Test
    fun tvungen_utlogging_mister_ikke_det_siste() {
        startMed(klar); Lager.skrivNaa(ctx)
        Handling.logg(ctx, hodepine, 6)
        Konto.loggUt(ctx, tvunget = true)
        val lest = Json.fraJson(JSONObject(java.io.File(ctx.filesDir, "symptomer-test.json").readText()))
        assertEquals("Loggingen ble borte", 1, lest.hendelser.size)
    }

    @Test
    fun hoppet_over_vann_i_vaner_er_ikke_under_en_liter() {
        val d = JSONObject("""{"vaner":[{"id":"v","navn":"Vann","type":"TELL","enhet":"glass"}],"logg":{"v":{"2027-01-19":-1,"2027-01-20":3}}}""")
        val f = Vaner.tolk(d)
        assertNull(f[LocalDate.of(2027, 1, 19)]?.vannMl)
        assertEquals(750, f[LocalDate.of(2027, 1, 20)]!!.vannMl)
    }

    @Test
    fun ingen_endring_gir_ingen_lagring() {
        startMed(klar)
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putBoolean("ulagret-test", false).commit()
        Lager.endre(ctx) { it.copy(mens = it.mens + emptyList()) }
        assertFalse("Noe venter på lagring uten at noe er endret", Sky.harUlagret(ctx, "test"))
    }
}
