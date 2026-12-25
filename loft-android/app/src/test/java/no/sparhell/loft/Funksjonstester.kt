package no.sparhell.loft

import no.sparhell.felles.*
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.temporal.ChronoUnit

/**
 * Funksjonstester for Løft: trykker seg gjennom appen slik Elisabeth gjør, og sjekker både skjermen og det som er lagret.
 * Kjøres før HVERT bygg (.github/workflows/loft-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Bare OPPDIKTEDE data – testene går aldri på nett (Illustrasjoner.paa = false, ingen tilgangsnøkkel).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit()
            .putString("id", "test").putString("epost", "test@eksempel.no").commit()
        ctx.getSharedPreferences("feiret", Context.MODE_PRIVATE).edit().clear().commit()
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        Konto.init(ctx)
        Fargetema.last(ctx)
        Lager.nullstill()
        OkterValg.del.intValue = 0
        Illustrasjoner.paa = false
        Bobler.naa.value = null
        Bobler.konfetti.value = 0L
        Bobler.antallKonfetti = 0
        Hvile.slutt.value = null
        Oppdatering.nyVersjon.value = null
        Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
    }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    private fun start() { rule.setContent { LoftTema { LoftApp() } }; rule.waitForIdle() }
    private fun trykk(tekst: String) { rule.onAllNodesWithText(tekst, useUnmergedTree = true).onFirst().performClick(); rule.waitForIdle() }
    /** For rader i Profil som kan ligge under skjermkanten. */
    private fun trykkRull(tekst: String) { rule.onAllNodesWithText(tekst, useUnmergedTree = true).onFirst().performScrollTo().performClick(); rule.waitForIdle() }
    private fun trykkBeskrivelse(t: String) { rule.onAllNodesWithContentDescription(t).onFirst().performClick(); rule.waitForIdle() }
    private fun finnes(tekst: String, substring: Boolean = false) =
        rule.onAllNodesWithText(tekst, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    private fun dagerSiden(n: Long) = Instant.now().minus(n, ChronoUnit.DAYS).toString()

    /** En ferdig økt med knebøy [kg] × [reps] for [dager] dager siden. */
    private fun ferdigOkt(kg: Double, reps: Int, dager: Long) = Okt(
        start = dagerSiden(dager), slutt = dagerSiden(dager),
        ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(kg, reps, ferdig = true)))),
    )

    @Test
    fun loggSett_ogFerdig_lagrerOkta() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Start økt")
        assertTrue("Økta startet ikke", data().aktivOkt != null)
        trykk("Øvelse")
        trykk("Knebøy")
        rule.onNodeWithContentDescription("kg i sett 1").performTextInput("40")
        rule.onNodeWithContentDescription("reps i sett 1").performTextInput("8")
        rule.waitForIdle()
        trykkBeskrivelse("Hak av sett 1")
        assertTrue("Hviletimeren startet ikke etter avhaket sett", Hvile.slutt.value != null)
        trykk("Ferdig")
        assertTrue("Oppsummeringen vises ikke etter Ferdig", finnes("Bra jobba!"))
        assertTrue("Økta ble lagret før hun trykket «Lagre økta»", data().aktivOkt != null)
        trykk("Lagre økta")

        val ferdige = data().ferdigeOkter
        assertEquals("Økta ble ikke lagret som ferdig", 1, ferdige.size)
        val sett = ferdige.single().ovelser.single().sett.single()
        assertEquals(40.0, sett.kg, 0.001)
        assertEquals(8, sett.reps)
        assertTrue("Den ferdige økta vises ikke i historikken", finnes("Knebøy", substring = true))
    }

    @Test
    fun forrigeGang_vises_ogBrukesNaarFeltetErTomt() {
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(40.0, 8, 3))))
        start()
        trykk("Start økt")
        trykk("Øvelse")
        trykk("Knebøy")
        assertTrue("«Forrige» viser ikke 40 × 8", finnes("40 × 8"))
        trykkBeskrivelse("Hak av sett 1")
        val s = data().aktivOkt!!.ovelser.single().sett.single()
        assertEquals("Tomt kg-felt skulle bruke forrige gang", 40.0, s.kg, 0.001)
        assertEquals(8, s.reps)
    }

    @Test
    fun nyOvelse_bareMedNavn() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Øvelser")
        trykkBeskrivelse("Ny øvelse")
        rule.onAllNodes(hasSetTextAction()).onFirst().performTextInput("Bulgarsk splitknebøy")
        rule.waitForIdle()
        trykk("Lagre")
        val o = data().ovelser.singleOrNull { it.navn == "Bulgarsk splitknebøy" }
        assertTrue("Øvelsen ble ikke lagret med bare navnet", o != null)
        assertEquals("", o!!.gruppe)
        assertEquals("bulgarsk-splitkneboy", slug("Bulgarsk splitknebøy"))
        assertTrue("Den nye øvelsen vises ikke i lista", finnes("Bulgarsk splitknebøy"))
    }

    @Test
    fun nyRekord_girBoble_ogKonfetti() {
        val aktiv = Okt(ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(45.0, 8)))))
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(40.0, 8, 3), aktiv)))
        start()
        trykk("Fortsett økt")
        trykkBeskrivelse("Hak av sett 1")
        assertTrue("Rekordkortet kom ikke", finnes("NY PERSONLIG REKORD"))
        assertTrue("Rekordkortet viser ikke 45 kg", finnes("45 kg"))
        assertTrue("Rekordkortet viser ikke økningen", finnes("+5 kg"))
        assertTrue("XP vises ikke på rekordkortet", finnes("+40 XP", substring = true))
        assertTrue("Pokalen vises ikke på rekordsettet", rule.onAllNodesWithContentDescription("Rekordsett").fetchSemanticsNodes().isNotEmpty())
        assertEquals("Konfettien startet ikke", 1, Bobler.antallKonfetti)
    }

    @Test
    fun spillmodusAv_skjulerDen() {
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(40.0, 8, 3))))
        start()
        assertTrue("Nivå vises ikke når XP er på", finnes("Nivå", substring = true))
        trykk("Profil")
        trykkRull("Nivå og XP")
        trykkRull("Rekordfeiring med konfetti")
        assertFalse("XP ble ikke slått av", data().innst.feiring.xp)
        assertFalse("Konfetti ble ikke slått av", data().innst.feiring.konfetti)
        trykk("Hjem")
        assertFalse("Nivå vises selv om XP er slått av", finnes("Nivå", substring = true))

        // Rekord uten konfetti og uten XP: boblen kommer, men ingen konfetti og ingen XP.
        val aktiv = Okt(ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(50.0, 8)))))
        Lager.erstatt(ctx, data().copy(okter = data().okter + aktiv))
        rule.waitForIdle()
        trykk("Fortsett økt")
        trykkBeskrivelse("Hak av sett 1")
        assertTrue("Rekordkortet kom ikke", finnes("NY PERSONLIG REKORD"))
        assertTrue("Rekordkortet viser ikke 50 kg", finnes("50 kg"))
        assertFalse("XP vises selv om det er slått av", finnes("+40 XP", substring = true))
        assertEquals("Konfetti startet selv om den er slått av", 0, Bobler.antallKonfetti)
    }

    @Test
    fun fremgang_viserGraf_ogRekorder() {
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(40.0, 8, 10), ferdigOkt(42.5, 8, 5), ferdigOkt(45.0, 6, 1))))
        start()
        trykk("Fremgang")
        assertTrue("Grafen mangler", rule.onAllNodesWithContentDescription("Graf: Beste kg for Knebøy").fetchSemanticsNodes().isNotEmpty())
        assertTrue("«Beste løft» viser ikke 45 kg", finnes("45 kg"))
        assertTrue("Endringen i perioden vises ikke", finnes("+5 kg"))
        trykk("Rekorder")
        assertTrue("Rekordlista viser ikke tyngste vekt", finnes("45 kg × 6", substring = true))
    }

    @Test
    fun hjem_muskelkart_ogGjenta() {
        val uke = Okt(start = dagerSiden(0), slutt = dagerSiden(0), navn = "Beindag",
            ovelser = listOf(OktOvelse("std-knebøy", List(6) { Sett(40.0, 8, ferdig = true) })))
        Lager.erstatt(ctx, Data(okter = listOf(uke)))
        start()
        assertTrue("Hilsenen mangler", finnes("Hei, Elisabeth"))
        assertTrue("Muskelkartet sier ikke at bein er trent", finnes("Bein"))
        assertTrue("Muskelkartet mangler", rule.onAllNodesWithContentDescription("Muskelkart forfra").fetchSemanticsNodes().isNotEmpty())
        assertTrue("«Dine økter» viser ikke økta", finnes("Beindag"))
        trykk("Gjenta")
        val ny = data().aktivOkt
        assertTrue("«Gjenta» startet ikke en ny økt", ny != null && ny.id != uke.id)
        assertEquals("«Gjenta» tok ikke med øvelsene", listOf("std-knebøy"), ny!!.ovelser.map { it.ovelseId })
        assertEquals("«Gjenta» tok ikke med like mange sett", 6, ny.ovelser.single().sett.size)
        assertTrue("Settene i den nye økta skal være tomme", ny.ovelser.single().sett.none { it.ferdig })
    }

    @Test
    fun forsteOppstart_girSotGoth_ogTemaOgPyntKanByttes() {
        Lager.erstatt(ctx, Data())
        start()
        assertEquals("Søt goth skal være standard første gang", Tema.SOT_GOTH, Fargetema.valgt.value)
        assertTrue("Pynten vises ikke på Hjem i søt goth", rule.onAllNodesWithContentDescription("Pynt").fetchSemanticsNodes().isNotEmpty())

        trykk("Profil")
        trykkRull("Pynt (skaller, flaggermus)")
        assertFalse("Pynt ble ikke slått av", Fargetema.pynt.value)
        trykk("Hjem")
        assertTrue("Pynten vises selv om den er slått av", rule.onAllNodesWithContentDescription("Pynt").fetchSemanticsNodes().isEmpty())

        trykk("Profil")
        trykkRull("Mørk lime")
        assertEquals("Temaet ble ikke byttet til Mørk lime", Tema.MORK_LIME, Fargetema.valgt.value)
        trykkRull("Lyst")
        assertEquals("Temaet ble ikke byttet til Lyst", Tema.LYST, Fargetema.valgt.value)
        assertEquals("Temavalget ble ikke lagret", "LYST",
            ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("tema", null))
        trykkRull("Pynt (skaller, flaggermus)")
        trykkRull("Søt goth")
        trykk("Hjem")
        assertTrue("Pynten kom ikke tilbake", rule.onAllNodesWithContentDescription("Pynt").fetchSemanticsNodes().isNotEmpty())
    }

    @Test
    fun creepyCute_kanVelges_huskes_tegnerBakgrunnOgFlaggermus_ogPyntKanSlaasAv() {
        val skog = "Bakgrunn: silhuett av mørk skog, stjernehimmel og fullmåne"
        Lager.erstatt(ctx, Data())
        start()
        trykk("Profil")
        trykkRull("Creepy-cute")
        assertEquals("Creepy-cute ble ikke valgt", Tema.CREEPY_CUTE, Fargetema.valgt.value)
        assertEquals("Temavalget ble ikke lagret", "CREEPY_CUTE",
            ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("tema", null))
        assertTrue("Skog, stjerner og måne tegnes ikke", rule.onAllNodesWithContentDescription(skog).fetchSemanticsNodes().isNotEmpty())
        assertTrue("Creepy-cute skal være mørkt med lys tekst", Tema.CREEPY_CUTE.palett.mork && Tema.CREEPY_CUTE.palett.tekst.red > 0.8f)
        trykk("Hjem")
        assertTrue("Chibi-flaggermusene vises ikke på Hjem", rule.onAllNodesWithContentDescription("Pynt").fetchSemanticsNodes().isNotEmpty())
        trykk("Profil")
        trykkRull("Pynt (skaller, flaggermus)")
        trykk("Hjem")
        assertTrue("Pynten vises selv om den er slått av", rule.onAllNodesWithContentDescription("Pynt").fetchSemanticsNodes().isEmpty())
        trykk("Profil")
        trykkRull("Søt goth")
        assertTrue("Skogen tegnes fortsatt i et annet tema", rule.onAllNodesWithContentDescription(skog).fetchSemanticsNodes().isEmpty())
    }

    @Test
    fun rekordkort_iSotGoth_harSloyfeskalle() {
        val aktiv = Okt(ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(45.0, 8)))))
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(40.0, 8, 3), aktiv)))
        start()
        trykk("Fortsett økt")
        trykkBeskrivelse("Hak av sett 1")
        assertTrue("Sløyfeskallen mangler på rekordkortet", rule.onAllNodesWithContentDescription("Sløyfeskalle").fetchSemanticsNodes().isNotEmpty())
    }

    @Test
    fun appIkon_standardErSotGoth_ogByttePaaVirker() {
        val pm = ctx.packageManager
        fun paa(i: Ikon) = pm.getComponentEnabledSetting(AppIkon.komponent(ctx, i))
        assertEquals("Søt goth skal være standardikonet", Ikon.GOTH, AppIkon.valgt(ctx))
        Lager.erstatt(ctx, Data())
        start()
        trykk("Profil")
        trykkRull("Lime vektstang")
        assertEquals(Ikon.LIME, AppIkon.valgt(ctx))
        assertEquals("Lime vektstang ble ikke slått på", android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, paa(Ikon.LIME))
        assertEquals("Søt goth ble ikke slått av", android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, paa(Ikon.GOTH))
        assertEquals("Lime pil skal være av", android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, paa(Ikon.PIL))
        trykkRull("Lime pil")
        assertEquals(android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, paa(Ikon.PIL))
        assertEquals(android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, paa(Ikon.LIME))
    }

    @Test
    fun synk_flettingBeholderBeggeTelefonenesOkter() {
        val grunn = Data()
        val a = Lager.stemple(grunn, grunn.copy(okter = listOf(ferdigOkt(40.0, 8, 2))))
        val b = Lager.stemple(grunn, grunn.copy(okter = listOf(ferdigOkt(50.0, 5, 1))))
        val flettet = Flett.flett(grunn, a, b)
        assertEquals("Fletting mistet en økt", 2, flettet.okter.size)
        val slettet = Lager.stemple(a, a.copy(okter = a.okter.map { it.copy(slettet = true) }))
        assertTrue("Sletting ble ikke med i flettingen", Flett.flett(a, slettet, a).okter.all { it.slettet })
    }

    @Test
    fun json_tilOgFra_erLik() {
        val d = Data(okter = listOf(ferdigOkt(40.0, 8, 2)), innst = Innst(Feiring(elefant = false), ukesmaal = 4, hviletid = 120))
        assertEquals(d, Lager.fraJson(Lager.tilJson(d)))
    }

    // ---------- Fanen «Økter» (21.12.2026) ----------
    private fun skriv(beskrivelse: String, tekst: String) {
        rule.onNodeWithContentDescription(beskrivelse).performTextReplacement(tekst); rule.waitForIdle()
    }

    @Test
    fun okter_fanenLiggerMellomFremgangOgProfil() {
        assertEquals(listOf("Hjem", "Øvelser", "Fremgang", "Økter", "Profil"), Fane.entries.map { it.tekst })
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter")
        assertTrue("Tomtilstanden for gjennomførte økter mangler", finnes("Her kan du legge inn økter", substring = true))
        trykk("Bygg økt")
        assertTrue("Tomtilstanden for bygde økter mangler", finnes("Bygg en økt på forhånd", substring = true))
    }

    @Test
    fun okter_leggInnGjennomfortOkt_iEtterkant_tellerSomVanlig() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter")
        trykk("Legg inn økt")
        trykkBeskrivelse("Dagen før"); trykkBeskrivelse("Dagen før")
        skriv("Varighet i minutter", "50")
        trykk("Øvelse"); trykk("Knebøy")
        skriv("kg, Knebøy, sett 1", "60"); skriv("reps, Knebøy, sett 1", "5")
        trykk("Sett")
        skriv("kg, Knebøy, sett 2", "62,5"); skriv("reps, Knebøy, sett 2", "4")
        trykk("Lagre")
        val k = data().ferdigeOkter.single()
        assertEquals("Dato ble ikke satt to dager tilbake", java.time.LocalDate.now().minusDays(2), k.dato)
        assertEquals(listOf(Sett(60.0, 5, 0, true), Sett(62.5, 4, 0, true)), k.ovelser.single().sett)
        assertEquals("Varigheten ble ikke lagret", "50 min", varighet(k))
        assertEquals("Økta teller ikke med i XP", 2 * XP_PER_SETT, xp(data()))
        assertTrue("Økta vises ikke i lista", finnes("Knebøy", substring = true))
        trykk("Fremgang")
        assertTrue("Økta vises ikke i Fremgang", rule.onAllNodesWithContentDescription("Graf: Beste kg for Knebøy").fetchSemanticsNodes().isNotEmpty())
    }

    @Test
    fun okter_redigerOgSlettLoggetOkt() {
        val k = Okt(start = dagerSiden(3), slutt = dagerSiden(3), navn = "Beindag", ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(40.0, 8, ferdig = true)))))
        Lager.erstatt(ctx, Data(okter = listOf(k)))
        start()
        trykk("Økter")
        trykk("Beindag")
        skriv("kg, Knebøy, sett 1", "45")
        trykk("Lagre")
        val ny = data().ferdigeOkter.single()
        assertEquals("Redigering skal beholde samme økt", k.id, ny.id)
        assertEquals(k.start, ny.start)
        assertEquals(45.0, ny.ovelser.single().sett.single().kg, 0.001)
        trykkBeskrivelse("Slett Beindag ${ny.dato.format(java.time.format.DateTimeFormatter.ofPattern("d. MMM", Norsk))}")
        assertTrue("Økta ble ikke slettet", data().ferdigeOkter.isEmpty())
        trykk("Angre")
        assertEquals("Angre brakte ikke økta tilbake", 1, data().ferdigeOkter.size)
    }

    @Test
    fun okter_byggOkt_lagres_redigeres_startes_ogSlettes() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter")
        trykk("Bygg økt")
        trykk("Bygg ny økt")
        skriv("Navn på økta", "Spesialdag")
        trykk("Øvelse"); trykk("Benkpress")
        skriv("kg, Benkpress, sett 1", "30"); skriv("reps, Benkpress, sett 1", "10")
        trykk("Lagre")
        val m = data().synligeMaler.single()
        assertEquals("Spesialdag", m.navn)
        assertEquals(listOf(Sett(30.0, 10)), m.ovelser.single().sett)
        assertTrue("Den bygde økta vises ikke i lista", finnes("Spesialdag"))
        assertEquals("En bygd økt skal ikke telle som gjennomført", 0, data().ferdigeOkter.size)

        trykk("Spesialdag")
        skriv("kg, Benkpress, sett 1", "35")
        trykk("Lagre")
        assertEquals(35.0, data().synligeMaler.single().ovelser.single().sett.single().kg, 0.001)
        assertEquals("Redigering skal ikke lage en ny", 1, data().synligeMaler.size)

        trykk("Start")
        val a = data().aktivOkt
        assertTrue("Økta startet ikke", a != null)
        assertEquals("Spesialdag", a!!.navn)
        assertEquals("Planlagt vekt og reps skal være utfylt", Sett(35.0, 10, 0, false), a.ovelser.single().sett.single())
        assertTrue("Aktiv-skjermen vises ikke", finnes("Ferdig"))
    }

    @Test
    fun okter_slettBygdOkt_medAngre_ogJsonOgFlettingTarMed() {
        val m = Mal(navn = "Armer", ovelser = listOf(OktOvelse("std-skulderpress", listOf(Sett(10.0, 12)))))
        val d = Data(maler = listOf(m))
        assertEquals(d, Lager.fraJson(Lager.tilJson(d)))
        Lager.erstatt(ctx, d)
        start()
        trykk("Økter"); trykk("Bygg økt")
        trykkBeskrivelse("Slett bygd økt Armer")
        assertTrue("Bygd økt ble ikke slettet", data().synligeMaler.isEmpty())
        trykk("Angre")
        assertEquals(1, data().synligeMaler.size)
        val grunn = Data()
        val a = Lager.stemple(grunn, grunn.copy(maler = listOf(m)))
        val b = Lager.stemple(grunn, grunn.copy(maler = listOf(m.copy(id = "x", navn = "Bein"))))
        assertEquals("Fletting mistet en bygd økt", 2, Flett.flett(grunn, a, b).maler.size)
    }

    @Test
    fun okter_startBygdOkt_naarEnPaagaar_gjorIngenting() {
        val m = Mal(navn = "Armer", ovelser = listOf(OktOvelse("std-skulderpress", listOf(Sett(10.0, 12)))))
        Lager.erstatt(ctx, Data(maler = listOf(m), okter = listOf(Okt(navn = "Pågår"))))
        start()
        trykk("Økter"); trykk("Bygg økt"); trykk("Start")
        assertTrue("Meldingen om pågående økt mangler", finnes("Du har en økt som pågår"))
        assertEquals("Pågående økt skal ikke erstattes", "Pågår", data().aktivOkt!!.navn)
    }

    // ---------- Varseltekst etter meldingstype (Tor 15.12.2026). Ren funksjon. ----------
    private fun ulest(id: String, tid: String, knapp: String? = null, varsel: String? = null) = tid to Ulest(id, knapp, varsel)

    /** Slik databasen gir dem: nyeste først. */
    private fun nyesteForst(vararg u: Pair<String, Ulest>) = u.sortedByDescending { it.first }.map { it.second }

    @Test
    fun varsel_vanligSvar_ogIngenNye() {
        assertEquals(null, velgVarsel(emptyList(), false))
        assertEquals(Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i Løft."), velgVarsel(nyesteForst(ulest("1", "2026-12-15T10:00:00Z")), false))
    }

    @Test
    fun varsel_nyesteVarseltekstBrukes_medTittelLoft() {
        val nye = nyesteForst(
            ulest("1", "2026-12-15T09:00:00Z", varsel = "Gammel tekst"),
            ulest("2", "2026-12-15T11:00:00Z", varsel = "Hviletimeren er fikset"),
            ulest("3", "2026-12-15T10:00:00Z", knapp = "oppdater"),
        )
        assertEquals(Varsel.Tekst("Løft", "Hviletimeren er fikset"), velgVarsel(nye, false))
    }

    @Test
    fun varsel_oppdatering_girNyVersjon_ogIkkeDobbeltMedPlay() {
        val nye = nyesteForst(ulest("1", "2026-12-15T10:00:00Z", knapp = "oppdater"), ulest("2", "2026-12-15T09:00:00Z"))
        assertEquals(Varsel.NyVersjon, velgVarsel(nye, false))
        assertEquals("Play-varselet er alt vist: ingen dobbelt", null, velgVarsel(nye, true))
    }

    // --- Rettinger fra kodegjennomgangen 21.12.2026 ---

    @Test
    fun tom_okt_lagres_ikke_som_ferdig() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Start økt")
        trykk("Øvelse")
        trykk("Knebøy")
        trykk("Ferdig")
        trykk("Lagre økta")
        assertEquals("En økt uten avhakede sett ble lagret", 0, data().ferdigeOkter.size)
    }

    @Test
    fun legg_inn_okt_husker_det_hun_har_skrevet_etter_tilbake() {
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter")
        trykk("Legg inn økt")
        rule.onNodeWithContentDescription("Navn på økta").performTextInput("Bein")
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
        trykkBeskrivelse("Tilbake")
        trykk("Legg inn økt")
        assertTrue("Utkastet ble borte etter Tilbake", finnes("Bein"))
        trykk("Avbryt")
        trykk("Legg inn økt")
        assertFalse("Avbryt skal kaste utkastet", finnes("Bein"))
    }

    // --- Uavhengig kontroll 22.12.2026 ---

    private fun kladder() = ctx.getSharedPreferences("okt-kladd", Context.MODE_PRIVATE)

    /** Et urørt skjema tok med seg datoen til neste gang, så økta kunne bli ført på feil dag. */
    @Test
    fun urort_legg_inn_okt_husker_ikke_gammel_dato() {
        kladder().edit().clear().commit()
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter")
        trykk("Legg inn økt")
        rule.mainClock.advanceTimeBy(500)
        rule.waitForIdle()
        trykkBeskrivelse("Tilbake")
        assertTrue("Urørt skjema ble lagret som utkast: ${kladder().all}", kladder().all.isEmpty())
        // Tomme utkast som alt ligger på telefonen fra 0.1.7, brukes heller ikke.
        kladder().edit().putString("okt-ny", """{"navn":"","dato":"2025-03-03","min":0,"ovelser":[]}""").commit()
        trykk("Legg inn økt")
        assertFalse("Den gamle datoen står i skjemaet", finnes("mars 2025", substring = true))
    }

    @Test
    fun hvile_som_er_ferdig_for_lengst_vibrerer_ikke_naar_okta_apnes_igjen() {
        val v = ctx.getSystemService(android.os.VibratorManager::class.java).defaultVibrator
        Lager.erstatt(ctx, Data(okter = listOf(Okt(start = dagerSiden(0)))))
        Hvile.slutt.value = System.currentTimeMillis() - 60_000
        rule.setContent { LoftTema { HvilePille(90) } }
        rule.waitForIdle()
        assertTrue(finnes("Hvilen er ferdig"))
        assertFalse("Telefonen vibrerte på nytt", org.robolectric.Shadows.shadowOf(v).isVibrating)
    }

    // --- Synk mot en oppdiktet konto (aldri nett) ---

    /** Oppfører seg som tabellen i databasen: PATCH gjelder bare når «oppdatert» er lik, POST med on_conflict skriver over. */
    private inner class FalskKonto(val tabell: String, var data: org.json.JSONObject?, var oppdatert: String = "2027-01-01T10:00:00+00:00") {
        /** Den andre telefonen lagrer rett før denne telefonen skriver (én gang). */
        var rettForSkriving: (() -> Unit)? = null
        /** Noe skjer på telefonen mens kontoen leses (én gang). */
        var mensViLeser: (() -> Unit)? = null
        /** Lagringen kommer fram, men svaret blir borte (én gang). */
        var mistSvar = false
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
            if (mistSvar) { mistSvar = false; return 0 to "" }
            return 200 to rad()
        }
    }

    private fun koble(k: FalskKonto) {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet")
            .putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        nettForTest = { m, s, b -> k.svar(m, s, b) }
    }

    @org.junit.After
    fun kobleFra() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().remove("access").commit()
        nettForTest = { _, _, _ -> 0 to "" }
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

    @Test
    fun for_lang_melding_sendes_ikke_og_krasjrapport_beholdes_naar_serveren_sier_nei() {
        var feilet = false; var sendt = false
        ChatUtkast.send(ctx, null, "x".repeat(10_001), { sendt = true; true }, {}, {}, { feilet = true })
        rule.waitForIdle()
        assertTrue("Hun fikk ikke beskjed", feilet)
        assertFalse("En melding som blir avvist, ble sendt", sendt)
        assertFalse(ChatUtkast.forLang("x".repeat(10_000)))
        assertEquals(listOf(true, true, false, false, false), listOf(201, 400, 401, 429, 500).map { Krasj.ferdig(it) })
    }

    /** Lagringen kom fram, men svaret ble borte: det hun så fjernet eller angret, kom tilbake, også med bare én telefon (23.12.2026). */
    @Test
    fun synk_svaret_ble_borte_og_det_hun_angret_kommer_ikke_tilbake() {
        val k = FalskKonto("trening_data", Lager.tilJson(med("a"))); koble(k)
        kjor { Sky.hent(ctx) }
        val foer = data()
        Lager.endre(ctx) { leggTil(it, "herfra") }
        k.mistSvar = true
        kjor { Sky.push(ctx) }
        assertEquals("Lagringen kom ikke fram", setOf("a", "herfra"), navnene(Lager.fraJson(k.data!!)))
        Lager.endre(ctx) { foer }
        kjor { Sky.push(ctx) }
        assertEquals("Det hun angret, kom tilbake", setOf("a"), navnene(data()))
        assertEquals("Det hun angret, ligger i kontoen", setOf("a"), navnene(Lager.fraJson(k.data!!)))
    }

    @Test
    fun synk_to_telefoner_som_lagrer_samtidig_mister_ingenting() {
        val k = FalskKonto("trening_data", Lager.tilJson(med("a"))); koble(k)
        kjor { Sky.hent(ctx) }
        assertEquals(setOf("a"), navnene(data()))
        k.rettForSkriving = { k.data = Lager.tilJson(leggTil(Lager.fraJson(k.data!!), "fra den andre")); k.oppdatert = "2027-01-01T10:05:00.123456+00:00" }
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        val alle = setOf("a", "herfra", "fra den andre")
        assertEquals("Noe ble skrevet over i kontoen", alle, navnene(Lager.fraJson(k.data!!)))
        assertEquals(alle, navnene(data()))
    }

    @Test
    fun synk_klokka_paa_den_andre_telefonen_gaar_sakte() {
        val k = FalskKonto("trening_data", Lager.tilJson(med("a"))); koble(k)
        kjor { Sky.hent(ctx) }
        k.data = Lager.tilJson(leggTil(Lager.fraJson(k.data!!), "fra den andre")); k.oppdatert = "2027-01-01T09:58:00+00:00"
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        assertEquals(setOf("a", "herfra", "fra den andre"), navnene(Lager.fraJson(k.data!!)))
    }

    @Test
    fun synk_endring_mens_kontoen_hentes_forste_gang_sletter_ikke_resten() {
        val k = FalskKonto("trening_data", Lager.tilJson(med("a", "b"))); koble(k)
        k.mensViLeser = { Lager.endre(ctx) { leggTil(it, "herfra") } }
        kjor { Sky.hent(ctx) }
        val alle = setOf("a", "b", "herfra")
        assertEquals("Det i kontoen ble regnet som slettet", alle, navnene(data()))
        assertEquals(alle, navnene(Lager.fraJson(k.data!!)))
    }

    @Test
    fun synk_uleselig_fil_paa_telefonen_toemmer_ikke_kontoen() {
        val k = FalskKonto("trening_data", Lager.tilJson(med("a", "b"))); koble(k)
        kjor { Sky.hent(ctx) }
        java.io.File(ctx.filesDir, "loft-test.json").writeText("x-ikke-json")
        Lager.nullstill()
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        assertEquals("Kontoen ble tømt", setOf("a", "b", "herfra"), navnene(Lager.fraJson(k.data!!)))
    }

    private fun med(vararg n: String) = n.fold(Data()) { d, x -> leggTil(d, x) }
    private fun leggTil(d: Data, n: String) = d.copy(okter = d.okter + ferdigOkt(50.0, 5, 3).copy(id = n))
    private fun navnene(d: Data) = d.okter.map { it.id }.toSet()

    @Test
    fun kvarte_kilo_vises_riktig() {
        assertEquals("61,25", kgTekst(61.25))
        assertEquals("62,5", kgTekst(62.5))
        assertEquals("60", kgTekst(60.0))
    }

    /** Meldingen får sin egen id med en gang, så bildet hun sendte, vises i chatten. */
    @Test
    fun melding_sendes_med_id() {
        val k = FalskKonto("trening_data", null); koble(k)
        var sendt: org.json.JSONObject? = null
        nettForTest = { m, s, b -> if (m == "POST" && s.startsWith("/rest/v1/trening_meldinger")) { sendt = org.json.JSONObject(b!!); 201 to "[]" } else 200 to "[]" }
        kjor { Chat.sendMelding(ctx, "Hei", null, null, "Test") }
        assertTrue("Meldingen mangler id", sendt!!.optString("id").isNotBlank())
    }

    /** Testene skal aldri nå nettet: feilloggen deres havnet i den ekte tabellen og ga falske alarmer. */
    @Test
    fun testene_sender_aldri_noe_til_nettet() {
        assertTrue(iTest)
        nettForTest = null
        assertEquals(0, kotlinx.coroutines.runBlocking { http("GET", "/rest/v1/").kode })
    }

    /** Logger hun ut mens innloggingen fornyes, skal ikke svaret logge henne inn igjen. */
    @Test
    fun utlogging_mens_nokkelen_fornyes_staar() {
        Lager.erstatt(ctx, Data())
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "gammel").putString("refresh", "r1").putLong("utloper", 0).commit()
        nettForTest = { _, s, _ ->
            if (s.contains("grant_type=refresh_token")) {
                Konto.loggUt(ctx)
                200 to """{"access_token":"ny","refresh_token":"r2","expires_in":3600,"user":{"id":"test","email":"test@eksempel.no"}}"""
            } else 200 to "[]"
        }
        kjor { Konto.token(ctx) }
        assertEquals("Hun ble logget inn igjen", null, Konto.id(ctx))
    }

    /** Samme tekst på nytt = samme id (ikke to meldinger). Endret tekst = ny id, ellers ble den nye teksten forkastet. */
    @Test
    fun chat_endret_tekst_etter_mislykket_sending_er_en_ny_melding() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        val ider = java.util.Collections.synchronizedList(mutableListOf<String>())
        nettForTest = { m, s, b ->
            if (m == "POST" && s.startsWith("/rest/v1/trening_meldinger")) { ider += org.json.JSONObject(b!!).optString("id"); 500 to "{}" } else 200 to "[]"
        }
        rule.setContent { LoftTema { ClaudeChatSkjerm(null, "Test") {} } }
        rule.waitForIdle()
        val felt = rule.onNode(androidx.compose.ui.test.hasSetTextAction())
        fun send(n: Int) {
            rule.waitUntil(10_000) { runCatching { rule.onNode(androidx.compose.ui.test.hasContentDescription("Send") and androidx.compose.ui.test.isEnabled()).performClick() }.isSuccess }
            rule.waitUntil(10_000) { ider.size == n }
        }
        felt.performTextInput("Hei"); rule.waitForIdle()
        send(1); send(2)
        assertTrue("Meldingen mangler id", ider[0].isNotBlank())
        assertEquals("Samme melding ble sendt med ny id", ider[0], ider[1])
        felt.performTextInput(" igjen"); rule.waitForIdle()
        send(3)
        assertTrue("Den endrede meldingen fikk samme id", ider[2] != ider[0])
    }

    /** Ekte rotering: skjermen lages på nytt. */
    private val appen: @androidx.compose.runtime.Composable () -> Unit = { LoftTema { LoftApp() } }
    private fun visApp() { rule.runOnUiThread { rule.activity.setContent(content = appen) }; rule.waitForIdle() }

    @Test
    fun rotering_midt_i_okta_beholder_skjermen() {
        Lager.erstatt(ctx, Data())
        visApp()
        trykk("Start økt")
        assertTrue(finnes("Ferdig"))
        rule.activityRule.scenario.recreate(); visApp()
        assertTrue("Hun havnet på Hjem", finnes("Ferdig"))
        assertFalse(finnes("Fortsett økt"))
    }

    @Test
    fun angre_uttak_av_ovelse_beholder_sett_hun_hakte_av_imens() {
        val sett = listOf(Sett(50.0, 5))
        Lager.erstatt(ctx, Data(okter = listOf(Okt(id = "k", start = dagerSiden(0), ovelser = listOf(OktOvelse("std-knebøy", sett), OktOvelse("std-roing", sett))))))
        start()
        trykk("Fortsett økt")
        trykkBeskrivelse("Ta Knebøy ut av økta")
        assertEquals(1, data().aktivOkt!!.ovelser.size)
        Lager.endreOkt(ctx, "k") { k -> k.copy(ovelser = k.ovelser.map { o -> o.copy(sett = o.sett.map { it.copy(ferdig = true) }) }) }
        rule.waitForIdle()
        trykk("Angre")
        val o = data().aktivOkt!!.ovelser
        assertEquals(listOf("std-knebøy", "std-roing"), o.map { it.ovelseId })
        assertTrue("Settet hun hakte av, ble borte", o[1].sett.single().ferdig)
    }

    @Test
    fun angre_fjernet_sett_beholder_haken_paa_det_forste() {
        Lager.erstatt(ctx, Data(okter = listOf(Okt(id = "k", start = dagerSiden(0), ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(50.0, 5), Sett(60.0, 3))))))))
        start()
        trykk("Fortsett økt")
        trykk("Fjern")
        Lager.endreOkt(ctx, "k") { k -> k.copy(ovelser = k.ovelser.map { o -> o.copy(sett = o.sett.map { it.copy(ferdig = true) }) }) }
        rule.waitForIdle()
        trykk("Angre")
        assertEquals(listOf(Sett(50.0, 5, ferdig = true), Sett(60.0, 3)), data().aktivOkt!!.ovelser.single().sett)
    }

    /** Lager hun en ny øvelse fra skjemaet, skal den ha navn og riktig måling der med en gang. */
    @Test
    fun ny_ovelse_laget_fra_skjemaet_vises_med_navn() {
        kladder().edit().clear().commit()
        Lager.erstatt(ctx, Data())
        start()
        trykk("Økter"); trykk("Legg inn økt")
        Lager.lagreOvelse(ctx, Ovelse("ny1", "Planke", maal = Maal.TID))
        rule.waitForIdle()
        trykk("Øvelse")
        assertTrue("Den nye øvelsen står ikke i lista", finnes("Planke"))
        trykk("Planke")
        assertTrue(finnes("Planke"))
        assertTrue("Målingen er ikke sekunder", rule.onAllNodesWithContentDescription("sekunder, Planke, sett 1").fetchSemanticsNodes().isNotEmpty())
    }

    /** Appen har ligget åpen siden forrige uke: ukesmålet gjelder denne uka når hun kommer tilbake. */
    @Test
    fun ny_uke_mens_appen_laa_i_bakgrunnen() {
        Lager.erstatt(ctx, Data(okter = listOf(ferdigOkt(50.0, 5, 0))))
        visApp()
        Idag.dato.value = java.time.LocalDate.now().minusWeeks(1)
        rule.waitForIdle()
        assertTrue(finnes("0 av 3 økter denne uka"))
        rule.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.STARTED)
        rule.activityRule.scenario.moveToState(androidx.lifecycle.Lifecycle.State.RESUMED)
        rule.waitForIdle()
        assertTrue("Hjem viser fortsatt forrige uke", finnes("1 av 3 økter denne uka"))
    }

    /** Uke 53 (2026) og årsskiftet: økter i romjula og på nyåret teller i samme uke, og rekka brytes ikke. */
    @Test
    fun uke_53_og_nyttaar() {
        fun okt(d: String) = Okt(id = d, start = "${d}T12:00:00Z", slutt = "${d}T13:00:00Z", ovelser = listOf(OktOvelse("std-knebøy", listOf(Sett(50.0, 5, ferdig = true)))))
        val d = Data(okter = listOf("2026-12-22", "2026-12-29", "2027-01-02", "2027-01-05").map { okt(it) }, innst = Innst(ukesmaal = 1))
        assertEquals(2, okterDenneUka(d, java.time.LocalDate.of(2027, 1, 1)))
        assertEquals(3, ukerekke(d, java.time.LocalDate.of(2027, 1, 5)))
        assertEquals(listOf("2026-12-28", "2027-01-04"), tonnPerUke(d, 2, java.time.LocalDate.of(2027, 1, 5)).map { it.first.toString() })
    }

    @Test
    fun utlogging_lar_ingenting_ligge_igjen() {
        Lager.erstatt(ctx, Data())
        java.io.File(ctx.filesDir, "loft-test.json.bad").writeText("gammel kopi")
        kladder().edit().putString("okt-ny", "{}").commit()
        Konto.loggUt(ctx)
        assertTrue(ctx.filesDir.listFiles().orEmpty().none { it.name.startsWith("loft-test") })
        assertTrue(kladder().all.isEmpty())
    }

    // ── App-ikonet hun velger i chatten (23.12.2026) ──
    private val ikonene get() = java.io.File("../../trening/tester/ikoner-lest.json").readText()
    private fun ikonchat(ikonsvar: () -> Pair<Int, String>, spurt: MutableList<String>, sendt: MutableList<String>, knapp: String? = "ikoner") {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        val svar = org.json.JSONArray().put(org.json.JSONObject().put("id", "00000000-0000-4000-8000-000000000001").put("rolle", "claude").put("lest", true).put("status", "behandlet").put("opprettet", "2026-12-23T12:00:00Z").put("knapp", knapp ?: org.json.JSONObject.NULL)
            .put("tekst", "Så gøy! Hva skal appen hete?\n\nTrykk på ikonet du liker best, eller skriv tallet: 1 Glad papirfly, 2 Papirsvane, 3 Målskive med fly. Du kan også be om tre nye, få ett av dem justert, eller la meg velge.")).toString()
        nettForTest = { m, s, b ->
            if (s.startsWith("/rest/v1/elisabeth_ikoner")) { spurt += s; ikonsvar() }
            else if (m == "GET" && s.startsWith("/rest/v1/trening_meldinger")) 200 to svar
            else if (m == "POST" && s.startsWith("/rest/v1/trening_meldinger")) { sendt += org.json.JSONObject(b!!).getString("tekst"); 201 to "" }
            else if (m == "GET") 200 to "[]" else 200 to "{}"
        }
        rule.setContent { LoftTema { ClaudeChatSkjerm(null, "Test") {} } }
        rule.waitForIdle()
    }
    private fun ikon(nr: Int) = rule.onNode(androidx.compose.ui.test.hasContentDescription("Ikon $nr: ", substring = true))
    private fun ikonFinnes(t: String) = rule.onAllNodes(androidx.compose.ui.test.hasText(t, substring = true)).fetchSemanticsNodes().isNotEmpty()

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

    // ── Kveldsrettingene 23.12.2026: utlogging bare her, utkastet, svaret, nødstart og uleselig innhold ──

    private fun medNokkel() = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet").putString("refresh", "oppdiktet").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()

    /** Uten «scope=local» ble hun logget ut av alle appene på begge telefonene. */
    @Test
    fun logg_ut_gjelder_bare_denne_appen() {
        medNokkel(); val stier = java.util.concurrent.CopyOnWriteArrayList<String>()
        nettForTest = { _, s, _ -> stier += s; 200 to "[]" }
        Konto.loggUt(ctx)
        rule.waitUntil(10_000) { stier.any { it.startsWith("/auth/v1/logout") } }
        assertEquals(listOf("/auth/v1/logout?scope=local"), stier.filter { it.startsWith("/auth/v1/logout") })
        assertFalse("Hun valgte det selv", Konto.tvungetUt.value)
    }

    @Test
    fun ble_hun_logget_ut_sier_innloggingen_det() {
        medNokkel(); nettForTest = { _, _, _ -> 200 to "[]" }
        Konto.loggUt(ctx, tvunget = true); Konto.init(ctx)
        rule.setContent { LoftTema { LoftApp() } }; rule.waitForIdle()
        assertTrue(finnes("Du ble logget ut. Logg inn igjen, så er alt der som før."))
    }

    /** Teksten ligger der når hun kommer tilbake, også etter at appen er sveipet bort (alt leses fra telefonen). */
    @Test
    fun det_hun_skriver_til_claude_forsvinner_ikke() {
        medNokkel(); nettForTest = { _, _, _ -> 200 to "[]" }
        val vis = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { LoftTema { if (vis.value) ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Halvskrevet ønske"); rule.waitForIdle()
        vis.value = false; rule.waitForIdle(); ChatUtkast.last(ctx, null); assertEquals("", ChatUtkast.tekst)
        vis.value = true; rule.waitForIdle()
        assertTrue("Utkastet er borte", finnes("Halvskrevet ønske"))
        Konto.loggUt(ctx); ChatUtkast.last(ctx, "test"); assertEquals("Logget hun ut selv, skal det ikke ligge igjen", "", ChatUtkast.tekst)
    }

    /** Går hun ut av chatten idet meldingen sendes, skal Claude likevel bli bedt om å svare, og feltet tømmes. */
    @Test
    fun claude_svarer_selv_om_hun_gaar_ut_av_chatten() {
        medNokkel(); val stier = java.util.concurrent.CopyOnWriteArrayList<String>(); val slipp = java.util.concurrent.CountDownLatch(1)
        nettForTest = { m, s, _ -> stier += "$m $s"; if (m == "POST" && s.contains("_meldinger")) slipp.await(10, java.util.concurrent.TimeUnit.SECONDS); 200 to "[]" }
        val vis = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { LoftTema { if (vis.value) ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Hei"); rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Send")).performClick()
        rule.waitUntil(10_000) { stier.any { it.startsWith("POST") && it.contains("_meldinger") } }
        vis.value = false; rule.waitForIdle(); slipp.countDown()
        rule.waitUntil(10_000) { rule.waitForIdle(); stier.any { it.contains("/functions/v1/trening-claude") } }
        assertEquals("", ChatUtkast.tekst)
    }

    @Test
    fun krasjer_appen_to_ganger_ved_oppstart_kommer_hun_likevel_til_chatten() {
        val N = Nodstart
        N.apner(); N.krasjet(ctx); assertFalse("Ett krasj er ikke nok", N.aktiv(ctx))
        N.krasjet(ctx); assertTrue(N.aktiv(ctx))
        rule.setContent { LoftTema { MedNodstart(chat = { ClaudeChatSkjerm(null, "Test", it) }) { error("appen skal ikke åpnes") } } }; rule.waitForIdle()
        assertTrue(finnes("Åpne Google Play"))
        trykk("Skriv til Claude"); assertTrue(rule.onAllNodesWithText("Claude", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).assertExists()
        N.provIgjen(ctx); assertFalse("Hun får prøve igjen", N.aktiv(ctx)); N.krasjet(ctx); assertTrue("og kommer tilbake hit om det krasjer", N.aktiv(ctx))
        ctx.getSharedPreferences("nodstart", Context.MODE_PRIVATE).edit().putString("versjon", "en annen").commit()
        assertFalse("Gjelder bare versjonen som krasjet", N.aktiv(ctx))
    }

    /** Kan ikke det i kontoen leses, skal appen verken krasje eller skrive over det. */
    @Test
    fun uleselig_innhold_i_kontoen_roeres_ikke() {
        medNokkel(); val skrev = java.util.concurrent.CopyOnWriteArrayList<String>()
        nettForTest = { m, s, _ -> if (m != "GET" && s.contains("_data")) skrev += s; 200 to "[{\"data\":{\"okter\":[5]},\"oppdatert\":\"2027-01-01T00:00:00Z\"}]" }
        kjor { Sky.hent(ctx) }; kjor { Sky.push(ctx) }
        assertEquals(emptyList<String>(), skrev.toList())
    }

    /** En nyere versjon på den andre telefonen har lagret noe denne ikke kjenner. Det skal ligge der også etter at denne har lagret. */
    @Test
    fun felt_fra_en_nyere_versjon_blir_liggende_i_kontoen() {
        medNokkel(); val server = org.json.JSONObject("""{"nyFunksjon":{"a":7},"okter":[{"id":"o1","start":"2027-01-01T10:00:00Z","slutt":"2027-01-01T11:00:00Z","navn":"Testøkt","nyttFelt":"behold","ovelser":[]},{"id":"o2","start":"2027-01-02T10:00:00Z","slutt":"2027-01-02T11:00:00Z","navn":"Urørt","ovelser":[{"ovelse":"x","sett":[{"kg":10,"reps":5,"nyttFelt":"behold"}]}]}]}"""); var sendt: org.json.JSONObject? = null
        nettForTest = { m, s, b ->
            if (m == "PATCH" && s.contains("_data?")) { sendt = org.json.JSONObject(b!!).getJSONObject("data"); 200 to "[{\"oppdatert\":\"x\"}]" }
            else if (m == "GET" && s.contains("_data?")) 200 to org.json.JSONArray().put(org.json.JSONObject().put("data", server).put("oppdatert", "2027-01-01T00:00:00Z")).toString()
            else 200 to "[]"
        }
        kjor { Sky.hent(ctx) }
        Lager.endreOkt(ctx, "o1") { it.copy(navn = "Endret") }
        kjor { Sky.push(ctx) }
        val ut = sendt ?: error("ingenting ble lagret")
        assertEquals("nytt felt øverst", 7, ut.getJSONObject("nyFunksjon").getInt("a"))
        val o = ut.getJSONArray("okter").let { a -> (0 until a.length()).map { a.getJSONObject(it) }.associateBy { it.getString("id") } }
        assertEquals("behold", o["o1"]!!.getString("nyttFelt")); assertEquals("Endret", o["o1"]!!.getString("navn"))
        assertEquals("behold", o["o2"]!!.getJSONArray("ovelser").getJSONObject(0).getJSONArray("sett").getJSONObject(0).getString("nyttFelt"))
    }

    // ── Over på fellesmodulen (25.12.2026) ──

    /** Oppdateringen skal ikke logge henne ut, og temaet hun hadde, skal stå. */
    @Test
    fun oppdatering_til_fellesmodulen_beholder_innlogging_og_tema() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().putString("tema", "LYST").commit()
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putString("refresh", "r1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        Konto.init(ctx)
        assertEquals("test", Konto.innlogget.value?.id)
        kjor { assertEquals("a1", Konto.token(ctx)) }
        assertEquals(Tema.LYST, Fargetema.last(ctx))
    }

    /** «Samme tema i alle appene»: valget fra en annen app følges her, også et tema denne appen ikke hadde fra før. */
    @Test
    fun samme_tema_fra_en_annen_app_folges() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        Fargetema.last(ctx); FellesTema.glem(ctx)
        nettForTest = { m, s, _ -> if (m == "GET" && s.contains("app=eq.felles")) 200 to """[{"data":{"paa":true,"tema":"HALLOWEEN","pynt":true,"tid":5}}]""" else 200 to "[]" }
        kjor { FellesTema.synk(ctx) }
        assertEquals(Tema.HALLOWEEN, Fargetema.valgt.value); assertTrue(FellesTema.paa.value)
        rule.setContent { LoftTema { LoftApp() } }; rule.waitForIdle()
        assertTrue("Appen skal virke med temaet", finnes("Profil"))
        FellesTema.glem(ctx); Fargetema.sett(ctx, Tema.SOT_GOTH)
    }

    /** Et bilde fra Claude vises i svaret, og kan hentes på nytt når nettet sviktet. */
    @Test
    fun bilde_fra_claude_vises_i_chatten() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        val ut = java.io.ByteArrayOutputStream()
        android.graphics.Bitmap.createBitmap(40, 60, android.graphics.Bitmap.Config.ARGB_8888).compress(android.graphics.Bitmap.CompressFormat.PNG, 100, ut)
        val b64 = android.util.Base64.encodeToString(ut.toByteArray(), android.util.Base64.NO_WRAP)
        val id = "00000000-0000-4000-8000-0000000000b1"; var nede = true
        nettForTest = { m, s, _ ->
            if (m == "GET" && s.contains("select=bilde&id=eq.$id")) { if (nede) 500 to "{}" else 200 to """[{"bilde":"$b64"}]""" }
            else if (m == "GET" && s.contains("_meldinger?select=id,rolle")) 200 to """[{"id":"$id","rolle":"claude","tekst":"Slik kan det se ut","lest":true,"status":"behandlet","har_bilde":true,"opprettet":"2026-12-25T01:00:00Z"}]"""
            else 200 to "[]"
        }
        rule.setContent { LoftTema { ClaudeChatSkjerm(null, "Test") {} } }
        rule.waitUntil(10_000) { finnes("Hent bildet") }
        nede = false; trykk("Hent bildet")
        rule.waitUntil(10_000) { rule.onAllNodes(androidx.compose.ui.test.hasContentDescription("Bilde fra Claude")).fetchSemanticsNodes().isNotEmpty() }
    }

    /** Tor kan sende en utgave i stillhet. Uten svar fra serveren ventes det til neste sjekk. */
    @Test
    fun stille_utgave_varsles_ikke() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        var svar = 200 to "false"; nettForTest = { _, s, _ -> if (s.endsWith("/rpc/elisabeth_versjonsvarsel")) svar else 200 to "[]" }
        kjor { assertEquals(false, Chat.versjonsvarselPaa(ctx)) }
        svar = 200 to "true"; kjor { assertEquals(true, Chat.versjonsvarselPaa(ctx)) }
        svar = 404 to "{}"; kjor { assertEquals("Mangler funksjonen, varsles det som før", true, Chat.versjonsvarselPaa(ctx)) }
        svar = -1 to ""; kjor { assertEquals(null, Chat.versjonsvarselPaa(ctx)) }
    }
}
