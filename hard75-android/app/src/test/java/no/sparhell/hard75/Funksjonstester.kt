package no.sparhell.hard75

import androidx.compose.ui.graphics.luminance
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.onNodeWithTag
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.LocalDate
import no.sparhell.felles.CreepyCute
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.Fargetema
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Ulest
import no.sparhell.felles.Varsel
import no.sparhell.felles.angreBoble
import no.sparhell.felles.velgVarsel
import no.sparhell.felles.Tema

/**
 * Funksjonstester: trykker seg gjennom 75 Hard slik Elisabeth gjør, og sjekker både skjermen og det som er lagret.
 * Kjøres før hvert bygg (.github/workflows/hard75-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Bare OPPDIKTEDE data – ingen nett, ingen database (Elisabeths data er hellige).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()
    private val idag: LocalDate = LocalDate.of(2027, 1, 20)

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        settOppAppInfo()
        // Oppdiktet konto uten tilgangsnøkkel, så appen prøver ikke å hente noe fra skyen.
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit()
            .putString("id", "test").putString("epost", "test@eksempel.no").commit()
        Konto.init(ctx)
        Lager.nullstill()
        Klokke.idag = { idag }
        angreBoble.value = null
        VanerVann.kobling.value = null
        Oppdatering.nyVersjon.value = null
        Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit()
            .putString("sist_sett", Oppdatering.versjon(ctx)).commit()
    }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    private fun startMed(d: Data) { Lager.erstatt(ctx, d) }

    private fun trykk(tekst: String) {
        val node = rule.onAllNodesWithText(tekst, useUnmergedTree = true).onFirst()
        runCatching { node.performScrollTo() }
        node.performClick()
        rule.waitForIdle()
    }

    private fun finnes(tekst: String, substring: Boolean = false) =
        rule.onAllNodesWithText(tekst, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    @Test
    fun alt_krysset_av_gir_fullfort_dag() {
        startMed(Data(regler = Regler.HARD.copy(bilde = false), start = idag.minusDays(2),
            dager = (0L..1L).associate { idag.minusDays(2 - it) to Dag(true, true, listOf(true, true), 3800, 10) }))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertTrue("Viser dag 3", finnes("Dag 3"))
        assertTrue(finnes("av 75 · 72 igjen"))
        trykk("Fulgte kostholdet")
        trykk("Ingen alkohol")
        trykk("Økt 1"); trykk("Hopp over")
        trykk("Økt 2"); trykk("Hopp over")
        repeat(3) { trykk("+4 glass") }
        trykk("Alle"); trykk("Hopp over")
        val dag = data().dag(idag)
        assertTrue("Dagen er lagret som fullført: $dag", dag.fullfort(data().regler))
        assertEquals(3000, dag.vannMl)
        assertTrue(finnes("Dagen er fullført"))
    }

    private fun skriv(tekst: String) { rule.onNodeWithTag("loggFelt").performTextInput(tekst); rule.waitForIdle() }

    @Test
    fun bok_spores_nar_leseoppgaven_krysses_av_og_lagres() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertFalse("Ingen dialog før hun har lest", finnes("Hvilken bok leste du?"))
        trykk("Alle")
        assertTrue("Spørsmålet står på skjermen og spør om boka", finnes("Hvilken bok leste du?"))
        skriv("Fortellingen om Pi")
        trykk("Lagre")
        assertFalse(finnes("Hvilken bok leste du?"))
        assertEquals("Fortellingen om Pi", data().dag(idag).bok)
        assertTrue(finnes("Bok: Fortellingen om Pi"))
        // Lagres i JSON (skyen og telefonen) og leses inn igjen.
        assertEquals("Fortellingen om Pi", Lager.fraJson(Lager.tilJson(data())).dag(idag).bok)
        // Reisen viser boka i statistikken.
        trykk("Reisen")
        assertTrue(finnes("Logg og statistikk"))
        assertTrue(finnes("Fortellingen om Pi", substring = true))
        assertTrue(finnes("1 dag med lesing"))
    }

    @Test
    fun bok_kan_hoppes_over_og_gamle_data_uten_bok_leses() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Alle")
        trykk("Hopp over")
        assertEquals("", data().dag(idag).bok)
        assertTrue("Oppgaven er likevel krysset av", data().dag(idag).siderOk(data().regler))
        val gammel = org.json.JSONObject(Lager.tilJson(data()).toString())
        gammel.getJSONObject("dager").getJSONObject(idag.toString()).remove("bok")
        gammel.getJSONObject("dager").getJSONObject(idag.toString()).remove("trente")
        assertEquals("", Lager.fraJson(gammel).dag(idag).bok)
        assertTrue(Lager.fraJson(gammel).dag(idag).trente.isEmpty())
    }

    @Test
    fun trening_spores_per_okt_foreslar_tidligere_svar_og_lagres() {
        startMed(Data(regler = Regler.HARD.copy(bilde = false), start = idag.minusDays(1),
            dager = mapOf(idag.minusDays(1) to Dag(okter = listOf(true, true), trente = listOf("Løping", "Styrke")))))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Økt 1")
        assertTrue("Spørsmålet står på skjermen og spør hva hun trente", finnes("Hva trente du?"))
        assertTrue("Forslag fra tidligere svar", finnes("Løping"))
        trykk("Løping")
        trykk("Lagre")
        trykk("Økt 2")
        skriv("Yoga")
        trykk("Lagre")
        assertEquals(listOf("Løping", "Yoga"), data().dag(idag).trente)
        assertTrue(finnes("Økt 2: Yoga"))
        // Statistikk: Løping to økter, Styrke og Yoga én hver.
        val l = data().logg()
        assertEquals(2, l.treningstyper.first { it.first == "Løping" }.second)
        assertEquals(1, l.treningstyper.first { it.first == "Yoga" }.second)
        trykk("Reisen")
        assertTrue(finnes("Løping: 2 økter"))
        assertTrue(finnes("Yoga: 1 økt"))
        assertEquals("Yoga", Lager.fraJson(Lager.tilJson(data())).dag(idag).trente(1))
    }

    @Test
    fun statistikk_er_tom_uten_logg() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Reisen")
        assertTrue(finnes("Ingen bøker logget ennå"))
        assertTrue(finnes("Ingen treningsøkter logget ennå"))
    }

    @Test
    fun ny_vannmengde_i_innstillinger_gjelder_pa_i_dag() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertTrue(finnes("av 10 glass", substring = true))
        trykk("Profil")
        val minus = rule.onAllNodesWithContentDescription("mindre vann per dag").onFirst()
        runCatching { minus.performScrollTo() }
        minus.performClick()
        rule.waitForIdle()
        assertEquals(2.25, data().regler.vannLiter, 0.001)
        assertEquals("Egen", data().regler.variant)
        trykk("I dag")
        assertTrue("I dag viser den nye mengden", finnes("av 9 glass", substring = true))
    }

    @Test
    fun soft_fortsetter_nar_en_dag_glipper() {
        startMed(Data(regler = Regler.SOFT, start = idag.minusDays(3)))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("Start er urørt", idag.minusDays(3), data().start)
        assertTrue(finnes("Dag 4"))
        assertTrue(data().tidligere.isEmpty())
    }

    @Test
    fun hard_starter_pa_nytt_og_kan_angres() {
        val gammel = idag.minusDays(3)
        startMed(Data(regler = Regler.HARD, start = gammel))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("Ny start fra i dag", idag, data().start)
        assertTrue(finnes("Dag 1"))
        assertEquals(listOf(gammel), data().tidligere)

        // Angre: tilbake til den gamle starten, og de ufullførte dagene utløser ikke ny start igjen.
        Lager.nullstill(); Lager.erstatt(ctx, Data(regler = Regler.HARD, start = gammel))
        angreBoble.value = null
        sjekkGlipp(ctx, idag)
        val boble = angreBoble.value
        assertNotNull("Angre-boblen vises", boble)
        assertTrue(boble!!.tekst.contains("dag 1 igjen"))
        boble.angre!!.invoke()
        assertEquals(gammel, data().start)
        assertTrue(data().tidligere.isEmpty())
        sjekkGlipp(ctx, idag)
        assertEquals("Ingen ny start etter angre", gammel, data().start)
    }

    @Test
    fun forste_gang_velger_hun_variant_og_starter() {
        startMed(Data())
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Soft")
        assertEquals("Soft", data().regler.variant)
        trykk("Start i dag")
        assertEquals(idag, data().start)
        assertTrue(finnes("Dag 1"))
        assertFalse("Soft krever ikke bilde", finnes("Dagens bilde"))
    }

    // ---------- Vann fra Vaner (Tor 14.12.2026): samme konto, vannvanen i Vaner. Oppdiktede data, ingen nett. ----------

    private fun vanerData() = org.json.JSONObject().put("vaner", org.json.JSONArray()
        .put(org.json.JSONObject().put("id", "kaffe").put("navn", "Kaffe").put("type", "TELL").put("enhet", "kopper"))
        .put(org.json.JSONObject().put("id", "v1").put("navn", "Drikke VANN").put("type", "TELL").put("enhet", "glass")))
        .put("logg", org.json.JSONObject().put("v1", org.json.JSONObject().put(idag.toString(), 10)))
        .put("tider", org.json.JSONObject())

    @Test
    fun vann_fra_vaner_leses_regnes_om_og_skrives_tilbake() {
        val data = vanerData()
        val k = VanerVann.finnVane(data)
        assertNotNull("Finner vannvanen", k)
        assertEquals("v1", k!!.vaneId)
        assertEquals(250, k.mlPerEnhet)
        assertEquals(2500, VanerVann.mlFor(data, k, idag))
        assertEquals(100, VanerVann.mlPerEnhet("dl")); assertEquals(1000, VanerVann.mlPerEnhet("Liter")); assertEquals(1, VanerVann.mlPerEnhet("ml"))
        // 2,8 l = 11,2 glass → rundes opp til 12, og tidsstempel for Vaners sammenslåing.
        val ny = VanerVann.medVerdi(data, k, idag, 2800, "2027-01-20T10:00:00Z")
        assertEquals(12, ny.getJSONObject("logg").getJSONObject("v1").getInt(idag.toString()))
        assertEquals("2027-01-20T10:00:00Z", ny.getJSONObject("tider").getString("l:v1:$idag"))
        assertEquals("Originalen er urørt", 10, data.getJSONObject("logg").getJSONObject("v1").getInt(idag.toString()))
        // Uten vannvane: ingen kobling.
        assertEquals(null, VanerVann.finnVane(org.json.JSONObject().put("vaner", org.json.JSONArray())))
    }

    @Test
    fun vannmal_er_10_glass_og_2_55_l_rettes_til_2_5_l() {
        assertEquals(2.5, Regler.HARD.vannLiter, 0.0001)
        assertEquals(2.5, snapVann(2.55), 0.0001)
        assertEquals(2.5, snapVann(3.8), 0.0001)
        assertEquals("2,5 l", literTekst(snapVann(2.55)))
        // Lagret 2,55 l (fra gammel versjon) leses som 2,5 l.
        val lagret = Data(regler = Regler.HARD.copy(vannLiter = 2.55), start = idag)
        val tilbake = Lager.fraJson(Lager.tilJson(lagret))
        assertEquals(2.5, tilbake.regler.vannLiter, 0.0001)
        startMed(tilbake)
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Profil")
        assertTrue("Profil viser 2,5 l", finnes("10 glass · 2,5 l"))
        assertFalse(finnes("2,55", substring = true))
    }

    @Test
    fun vann_vises_i_glass_og_krysses_av_nar_10_glass_er_nadd() {
        startMed(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 2250))))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertTrue(finnes("9 av 10 glass"))
        assertFalse(data().dag(idag).vannOk(data().regler))
        trykk("+1 glass")
        assertEquals(2500, data().dag(idag).vannMl)
        assertTrue(finnes("10 av 10 glass"))
        assertTrue("Vann er avkrysset", data().dag(idag).vannOk(data().regler))
    }

    @Test
    fun overskrifter_er_lyse_pa_mork_bakgrunn() {
        var farge: androidx.compose.ui.graphics.Color? = null
        rule.setContent { ElisabethTema { farge = androidx.compose.material3.LocalContentColor.current } }
        rule.waitForIdle()
        assertEquals(CreepyCute.tekst, farge)
        assertTrue(farge!!.red > 0.8f && farge!!.green > 0.8f)
    }

    @Test
    fun vann_fra_vaner_vises_pa_i_dag() {
        startMed(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 1000))))
        val k = VanerVann.finnVane(vanerData())!!
        VanerVann.kobling.value = k
        VanerVann.bruk(ctx, idag, VanerVann.mlFor(vanerData(), k, idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("Det største av egen logg og Vaner", 2500, data().dag(idag).vannMl)
        assertTrue(finnes("10 av 10 glass"))
        assertTrue(finnes("2,5 l av 2,5 l", substring = true))
        assertTrue(finnes("Synkes med Vaner"))
        // Mindre i Vaner enn i 75 Hard: 75 Hard beholder sitt.
        VanerVann.bruk(ctx, idag, 500)
        assertEquals(2500, data().dag(idag).vannMl)
    }

    @Test
    fun creepy_cute_er_standard_og_tema_kan_byttes() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals(Tema.CREEPY_CUTE, Fargetema.valgt.value)
        assertTrue(Tema.CREEPY_CUTE.palett.tegning)
        assertTrue(Fargetema.pynt.value)
        assertTrue(finnes("Dag 1"))
        // Bakgrunnen med skog, stjerner og fullmåne tegnes bak skjermen.
        assertTrue(rule.onAllNodesWithContentDescription("Bakgrunn: silhuett av mørk skog, stjernehimmel og fullmåne", useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        trykk("Reisen"); assertTrue(finnes("Lengste rekke"))
        trykk("Profil")
        assertTrue(finnes("Creepy-cute"))
        trykk("Søt goth")
        assertEquals(Tema.SOT_GOTH, Fargetema.valgt.value)
        assertEquals("SOT_GOTH", ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("tema", null))
        trykk("Mørk lime")
        assertEquals(Tema.MORK_LIME, Fargetema.valgt.value)
        assertTrue(rule.onAllNodesWithContentDescription("Bakgrunn: silhuett av mørk skog, stjernehimmel og fullmåne", useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
        trykk("Pynt (skaller, flaggermus)")
        assertFalse(Fargetema.pynt.value)
    }

    @Test
    fun creepy_cute_tegner_flere_flaggermus_og_ingen_vampyr_i_tom_tilstand_og_valget_huskes() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        startMed(Data(regler = Regler.HARD, start = idag.plusDays(1)))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals(Tema.CREEPY_CUTE, Fargetema.valgt.value)
        assertTrue(finnes("Du starter i morgen"))
        // Figurene tegnes faktisk (skjermen har dem som egne noder).
        assertTrue(rule.onAllNodesWithContentDescription("Chibi-vampyr", useUnmergedTree = true).fetchSemanticsNodes().isEmpty())
        // Flere flaggermus: tre i toppen og fire i tom tilstand.
        assertTrue(rule.onAllNodesWithContentDescription("Chibi-flaggermus", useUnmergedTree = true).fetchSemanticsNodes().size >= 7)
        // Overskriften bruker lys tekstfarge (ikke svart) i det mørke temaet.
        assertTrue(Tema.CREEPY_CUTE.palett.tekst.luminance() > 0.6f)
        // Palett: svart, mørk rød og mørk blå.
        val p = Tema.CREEPY_CUTE.palett
        assertTrue(p.bakgrunn.red < 0.1f && p.bakgrunn.green < 0.1f && p.bakgrunn.blue < 0.15f)
        assertTrue(p.aksent.red > p.aksent.blue && p.aksent.red > p.aksent.green)
        assertTrue(p.kort2.blue > p.kort2.red)
        // Valgt tema huskes: et senere valg overstyres ikke ved neste oppstart.
        Fargetema.sett(ctx, Tema.LYST)
        assertEquals(Tema.LYST, Fargetema.last(ctx))
    }

    // ---------- App-ikon (Tor 15.12.2026): fire ikoner som activity-alias, Flaggermus er standard ----------

    private fun pa(i: AppIkon.Ikon): Boolean {
        val tilstand = ctx.packageManager.getComponentEnabledSetting(AppIkon.komponent(ctx, i))
        // Standard i manifestet: bare Flaggermus er slått på.
        return if (tilstand == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT) i == AppIkon.Ikon.FLAGGERMUS
        else tilstand == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
    }

    private fun bareDenne(i: AppIkon.Ikon) = AppIkon.Ikon.entries.forEach { assertEquals("$it", it == i, pa(it)) }

    @Test
    fun app_ikon_er_flaggermus_og_kan_byttes() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().remove("app_ikon").remove("app_ikon_sikret").commit()
        assertEquals(AppIkon.Ikon.FLAGGERMUS, AppIkon.valgt(ctx))
        bareDenne(AppIkon.Ikon.FLAGGERMUS)
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Profil")
        trykk("Ring")
        assertEquals(AppIkon.Ikon.RING, AppIkon.valgt(ctx))
        bareDenne(AppIkon.Ikon.RING)
        trykk("Skalle med 75")
        bareDenne(AppIkon.Ikon.SKALLE_MED)
        AppIkon.velg(ctx, AppIkon.Ikon.SKALLE_PA)
        bareDenne(AppIkon.Ikon.SKALLE_PA)
    }

    @Test
    fun gammelt_ikonvalg_ryddes_etter_oppdatering() {
        // Et ikon som ikke finnes lenger (f.eks. «GOTH» fra 0.1.2) gir Flaggermus, og bare den er på.
        val prefs = ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE)
        prefs.edit().putString("app_ikon", "GOTH").remove("app_ikon_sikret").commit()
        ctx.packageManager.setComponentEnabledSetting(AppIkon.komponent(ctx, AppIkon.Ikon.RING),
            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, android.content.pm.PackageManager.DONT_KILL_APP)
        AppIkon.sikre(ctx)
        assertEquals(AppIkon.Ikon.FLAGGERMUS, AppIkon.valgt(ctx))
        bareDenne(AppIkon.Ikon.FLAGGERMUS)
    }

    // ---------- Varseltekst etter meldingstype (Tor 15.12.2026) ----------

    @Test
    fun varselet_folger_meldingstypen() {
        assertEquals(null, velgVarsel(emptyList(), false))
        // Varseltekst på det nyeste svaret vinner, med tittelen «75 Hard».
        assertEquals(Varsel.Tekst("75 Hard", "Vannmengden er endret til 2 liter"),
            velgVarsel(listOf(Ulest("b", null, "Vannmengden er endret til 2 liter"), Ulest("a", "oppdater", null)), false))
        // Ny versjon: varselet om ny versjon, ikke «Claude har svart».
        assertEquals(Varsel.NyVersjon, velgVarsel(listOf(Ulest("a", "oppdater", null)), false))
        // Play har alt varslet om samme versjon: ikke noe dobbelt varsel.
        assertEquals(null, velgVarsel(listOf(Ulest("a", "oppdater", null)), true))
        // Vanlig svar uten varseltekst.
        assertEquals(Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i 75 Hard."), velgVarsel(listOf(Ulest("a", null, null)), false))
        // Tom varseltekst teller ikke.
        assertEquals(Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i 75 Hard."), velgVarsel(listOf(Ulest("a", null, "  ")), false))
    }

    // ---------- Kosthold med navn og daglig påminnelse (19.12.2026) ----------

    private fun ventende(): List<androidx.work.WorkInfo> =
        androidx.work.WorkManager.getInstance(ctx).getWorkInfosForUniqueWork("paminnelse").get()
            .filter { it.state == androidx.work.WorkInfo.State.ENQUEUED }

    @Test
    fun kostholdsnavn_skrives_i_profil_lagres_og_vises_pa_i_dag() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals("", data().regler.kostholdNavn)
        trykk("Profil")
        rule.onNodeWithTag("kostholdFelt").performScrollTo().performTextInput("Lavkarbo")
        rule.mainClock.advanceTimeBy(600)
        rule.waitForIdle()
        assertEquals("Lavkarbo", data().regler.kostholdNavn)
        // Lagres i JSON (kontoen) og leses inn igjen.
        assertEquals("Lavkarbo", Lager.fraJson(Lager.tilJson(data())).regler.kostholdNavn)
        // Bytter hun variant, beholdes kostholdet.
        trykk("Medium")
        assertEquals("Lavkarbo", data().regler.kostholdNavn)
        trykk("I dag")
        assertTrue("Kostholdet står på kostholdspunktet", finnes("Lavkarbo"))
        // Eldre data uten navn gir tomt navn og «I dag» under punktet.
        assertEquals("", Lager.fraJson(org.json.JSONObject("{\"regler\":{\"kosthold\":true}}")).regler.kostholdNavn)
    }

    @Test
    fun paminnelse_er_pa_kl_20_som_standard_og_kan_endres_i_profil() {
        startMed(Data(regler = Regler.HARD, start = idag))
        ctx.getSharedPreferences("paminnelse", Context.MODE_PRIVATE).edit().clear().commit()
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertTrue(Paminnelse.pa(ctx))
        assertEquals(20 * 60, Paminnelse.minutt(ctx))
        assertEquals(1, ventende().size)
        trykk("Profil")
        assertTrue(finnes("Minn meg på å fylle inn dagen"))
        assertTrue(finnes("20:00"))
        // Slår det av: ingen planlagt varsel, valget er lagret.
        trykk("Minn meg på å fylle inn dagen")
        assertFalse(Paminnelse.pa(ctx))
        assertEquals(0, ventende().size)
        assertFalse(finnes("20:00"))
        // Slår det på igjen: planlagt på nytt.
        trykk("Minn meg på å fylle inn dagen")
        assertTrue(Paminnelse.pa(ctx))
        assertEquals(1, ventende().size)
        // Nytt klokkeslett lagres og planlegges på nytt.
        Paminnelse.sett(ctx, true, 7 * 60 + 30)
        assertEquals(7 * 60 + 30, Paminnelse.minutt(ctx))
        assertEquals("07:30", Paminnelse.tekst(Paminnelse.minutt(ctx)))
        assertEquals(1, ventende().size)
    }

    @Test
    fun paminnelsen_gar_i_dag_hvis_klokkeslettet_ikke_er_passert_ellers_i_morgen() {
        val kl = 20 * 60
        assertEquals(java.time.LocalDateTime.of(2027, 1, 20, 20, 0), Paminnelse.neste(java.time.LocalDateTime.of(2027, 1, 20, 9, 0), kl))
        assertEquals(java.time.LocalDateTime.of(2027, 1, 21, 20, 0), Paminnelse.neste(java.time.LocalDateTime.of(2027, 1, 20, 20, 0), kl))
        assertEquals(java.time.LocalDateTime.of(2027, 1, 21, 20, 0), Paminnelse.neste(java.time.LocalDateTime.of(2027, 1, 20, 23, 0), kl))
        // Bare når runden er i gang og dagen ikke er fullført.
        assertFalse(Paminnelse.skalMinne(Data(), idag))
        assertTrue(Paminnelse.skalMinne(Data(regler = Regler.HARD, start = idag), idag))
        val ferdig = Dag(true, true, listOf(true, true), 2500, 10, true)
        assertFalse(Paminnelse.skalMinne(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to ferdig)), idag))
    }

    // --- Uavhengig kontroll 22.12.2026 ---

    /** Hun skrev kosthold og endret vannet i samme besøk: da hun forlot Profil, gikk reglene tilbake. */
    @Test
    fun regler_endret_etter_kosthold_gaar_ikke_tilbake() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Profil")
        rule.onNodeWithTag("kostholdFelt").performScrollTo().performTextInput("Lavkarbo")
        rule.mainClock.advanceTimeBy(600)
        rule.waitForIdle()
        val minus = rule.onAllNodesWithContentDescription("mindre vann per dag").onFirst()
        runCatching { minus.performScrollTo() }
        minus.performClick()
        rule.waitForIdle()
        assertEquals(2.25, data().regler.vannLiter, 0.001)
        trykk("I dag")
        assertEquals("Vannet gikk tilbake da hun forlot Profil", 2.25, data().regler.vannLiter, 0.001)
        assertEquals("Lavkarbo", data().regler.kostholdNavn)
    }

    /** Kosthold skrevet rett før hun bytter fane, lagres også. */
    @Test
    fun kosthold_lagres_ogsaa_naar_hun_bytter_fane_med_en_gang() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Profil")
        rule.onNodeWithTag("kostholdFelt").performScrollTo()
        rule.mainClock.autoAdvance = false
        rule.onNodeWithTag("kostholdFelt").performTextInput("Lavkarbo")
        rule.mainClock.advanceTimeByFrame()
        rule.mainClock.autoAdvance = true
        trykk("I dag")
        assertEquals("Lavkarbo", data().regler.kostholdNavn)
    }

    @Test
    fun svaret_for_okt_1_havner_ikke_paa_okt_2() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Økt 1")
        skriv("Styrke")
        trykk("Økt 2")
        assertTrue(finnes("Hva trente du?"))
        assertFalse("Teksten for økt 1 står i feltet for økt 2", finnes("Styrke"))
    }

    @Test
    fun sporsmaalet_og_teksten_staar_naar_hun_bytter_fane() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        trykk("Økt 1")
        skriv("Styrke")
        trykk("Reisen")
        // Fanen nederst: «I dag» står også som forklaring under kalenderen på Reisen.
        rule.onAllNodesWithText("I dag", useUnmergedTree = true).onLast().performClick()
        rule.waitForIdle()
        assertTrue("Spørsmålet ble borte", finnes("Hva trente du?"))
        assertTrue("Teksten ble borte", finnes("Styrke"))
        trykk("Lagre")
        assertEquals("Styrke", data().dag(idag).trente(0))
    }

    @Test
    fun fjernet_bilde_kan_angres_men_blir_ikke_liggende_etter_omstart() {
        Bilder.fil(ctx, idag).writeText("bilde")
        Bilder.tilKurv(ctx, idag)
        assertFalse(Bilder.finnes(ctx, idag))
        Bilder.fraKurv(ctx, idag)
        assertTrue("Angre ga ikke bildet tilbake", Bilder.finnes(ctx, idag))
        Bilder.tilKurv(ctx, idag)
        Bilder.tomKurv(ctx)
        assertTrue("Det fjernede bildet ligger igjen på telefonen",
            java.io.File(ctx.filesDir, "bilder").listFiles().orEmpty().none { it.name.contains(idag.toString()) })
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
        java.io.File(ctx.filesDir, "hard75-test.json").writeText("x-ikke-json")
        Lager.nullstill()
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        assertEquals("Kontoen ble tømt", setOf("a", "b", "herfra"), navnene(Lager.fraJson(k.data!!)))
    }

    private fun med(vararg n: String) = n.fold(Data(regler = Regler.HARD.copy(glipp = Glipp.FORTSETT), start = idag)) { d, x -> leggTil(d, x) }
    /** Én dag per navn, med navnet som boktittel. */
    private fun leggTil(d: Data, n: String): Data {
        val dato = idag.minusDays(10L + listOf("a", "b", "herfra", "fra den andre").indexOf(n))
        return d.copy(dager = d.dager + (dato to Dag(bok = n)), tider = d.tider + ("d:$dato" to "2027-01-01T10:00:00Z"))
    }
    private fun navnene(d: Data) = d.dager.values.map { it.bok }.toSet()
    private val fullDag = Dag(true, true, listOf(true, true), 2500, 10, true)

    @Test
    fun strengere_regler_starter_ikke_runden_paa_nytt() {
        val start = idag.minusDays(2)
        startMed(Data(regler = Regler.HARD, start = start, dager = mapOf(start to fullDag, start.plusDays(1) to fullDag)))
        Lager.settRegler(ctx, Regler.HARD.copy(vannLiter = 3.0))
        sjekkGlipp(ctx, idag)
        assertEquals("Runden startet på nytt av en regelendring", start, data().start)
    }

    @Test
    fun uten_nett_i_dag_startes_ikke_runden_paa_nytt() {
        val start = idag.minusDays(1)
        startMed(Data(regler = Regler.HARD, start = start))
        // Telefonen leste kontoen sist i går: den andre telefonen kan ha fullført dagen.
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putString("kontakt-test", start.toString()).commit()
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        assertEquals(start, data().start)
    }

    @Test
    fun vann_logget_i_vaner_i_gaar_teller_foer_dagen_vurderes() {
        val start = idag.minusDays(1)
        val d = Data(regler = Regler.HARD, start = start, dager = mapOf(start to fullDag.copy(vannMl = 0)))
        startMed(d)
        val vaner = org.json.JSONObject("""{"vaner":[{"id":"v","navn":"Vann","type":"TELL","enhet":"glass"}],"logg":{"v":{"$start":10}}}""")
        val k = FalskKonto("trening_data", Lager.tilJson(d)); koble(k)
        no.sparhell.felles.nettForTest = { m, s, b ->
            if (s.startsWith("/rest/v1/vaner_data")) 200 to org.json.JSONArray().put(org.json.JSONObject().put("data", vaner).put("oppdatert", "2027-01-20T06:00:00+00:00")).toString()
            else k.svar(m, s, b)
        }
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitUntil(20_000) { data().start != start || data().dag(start).vannMl == 2500 }
        rule.waitForIdle()
        assertEquals("Runden startet på nytt selv om vannet var logget i Vaner", start, data().start)
        assertEquals(2500, data().dag(start).vannMl)
    }

    @Test
    fun paaminnelsen_gaar_kl_20_ogsaa_naar_klokka_stilles() {
        val sone = java.time.ZoneId.of("Europe/Oslo")
        val naa = java.time.LocalDateTime.of(2027, 3, 27, 21, 0) // natt til 28.3 stilles klokka fram
        assertEquals(java.time.LocalDateTime.of(2027, 3, 28, 20, 0),
            naa.atZone(sone).plusNanos(Paminnelse.ventMs(naa, 20 * 60, sone) * 1_000_000).toLocalDateTime())
    }

    /** Testene skal aldri nå nettet: feilloggen deres havnet i den ekte tabellen og ga falske alarmer. */
    @Test
    fun testene_sender_aldri_noe_til_nettet() {
        assertTrue(no.sparhell.felles.iTest)
        no.sparhell.felles.nettForTest = null
        assertEquals(0, kotlinx.coroutines.runBlocking { no.sparhell.felles.http("GET", "/rest/v1/").kode })
    }

    /** Logger hun ut mens innloggingen fornyes, skal ikke svaret logge henne inn igjen. */
    @Test
    fun utlogging_mens_nokkelen_fornyes_staar() {
        startMed(Data(regler = Regler.HARD, start = idag))
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "gammel").putString("refresh", "r1").putLong("utloper", 0).commit()
        no.sparhell.felles.nettForTest = { _, s, _ ->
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
        no.sparhell.felles.nettForTest = { m, s, b ->
            if (m == "POST" && s.startsWith("/rest/v1/trening_meldinger")) { ider += org.json.JSONObject(b!!).optString("id"); 500 to "{}" } else 200 to "[]"
        }
        rule.setContent { ElisabethTema { no.sparhell.felles.ClaudeChatSkjerm(null, "Test") {} } }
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

    /** Hun går fra «Bare fortsett» til «Start på nytt»: dager som alt er passert, skal ikke starte runden på nytt. */
    @Test
    fun bytte_til_start_paa_nytt_starter_ikke_runden_paa_nytt_for_gamle_dager() {
        val start = idag.minusDays(10)
        startMed(Data(regler = Regler.SOFT, start = start))
        Lager.settRegler(ctx, Regler.HARD)
        sjekkGlipp(ctx, idag)
        assertEquals(start, data().start)
        // En ny dag som glipper etterpå, teller.
        sjekkGlipp(ctx, idag.plusDays(1))
        assertEquals(idag.plusDays(1), data().start)
    }

    /** Kryss på den ene telefonen og vann på den andre samme dag: begge deler skal stå. */
    @Test
    fun samme_dag_paa_to_telefoner_slaas_sammen_felt_for_felt() {
        val g = Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 500, okter = listOf(true))))
        fun med(d: Dag, t: String) = g.copy(dager = mapOf(idag to d), tider = mapOf("d:$idag" to t))
        val l = med(Dag(vannMl = 500, okter = listOf(true), kosthold = true, trente = listOf("Styrke")), "2027-01-20T10:00:00Z")
        val f = med(Dag(vannMl = 1000, okter = listOf(true, true), sider = 4), "2027-01-20T11:00:00Z")
        val ut = Dag(vannMl = 1000, okter = listOf(true, true), kosthold = true, sider = 4, trente = listOf("Styrke"))
        assertEquals(ut, Flett.flett(g, l, f).dag(idag))
        assertEquals(ut, Flett.flett(g, f, l).dag(idag))
        // Samme felt endret begge steder: den nyeste.
        assertEquals(1000, Flett.flett(g, l.copy(dager = mapOf(idag to Dag(vannMl = 750))), f).dag(idag).vannMl)
    }

    private fun vaner(glass: Int?, enhet: String = "glass") = org.json.JSONObject("""{"vaner":[{"id":"v","navn":"Vann","type":"TELL","enhet":"$enhet"}],"logg":{"v":{}},"tider":{}}""")
        .apply { if (glass != null) getJSONObject("logg").getJSONObject("v").put(idag.toString(), glass) }
    private fun glassIVaner(k: FalskKonto) = k.data!!.getJSONObject("logg").getJSONObject("v").optInt(idag.toString())
    private fun leggTilVann() { trykk("+1 glass") }

    @Test
    fun vann_uten_nett_kommer_fram_til_vaner_naar_nettet_er_tilbake() {
        startMed(Data(regler = Regler.HARD, start = idag))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        leggTilVann(); leggTilVann(); leggTilVann()
        assertEquals(750, data().dag(idag).vannMl)
        val k = FalskKonto("vaner_data", vaner(1)); koble(k)
        kjor { VanerVann.hent(ctx, idag) }
        // Ett glass logget i Vaner og tre i 75 Hard uten nett: fire til sammen, begge steder.
        assertEquals("Vannet fra 75 Hard kom aldri fram til Vaner", 4, glassIVaner(k))
        assertEquals(1000, data().dag(idag).vannMl)
        // Sendes ikke en gang til.
        kjor { VanerVann.hent(ctx, idag) }
        assertEquals(4, glassIVaner(k))
    }

    @Test
    fun angre_uten_nett_loftes_ikke_opp_igjen() {
        val k = FalskKonto("vaner_data", vaner(4)); koble(k)
        startMed(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 1000))))
        VanerVann.husk(ctx, idag, 1000, 750)
        Lager.settDag(ctx, idag) { it.copy(vannMl = 750) }
        VanerVann.bruk(ctx, idag, 1000)
        assertEquals("Vannet hun angret, kom tilbake", 750, data().dag(idag).vannMl)
        kjor { VanerVann.hent(ctx, idag) }
        assertEquals(3, glassIVaner(k))
        assertEquals(750, data().dag(idag).vannMl)
    }

    /** Vaner har seks glass 75 Hard ikke vet om: ett til gir sju, ikke tre. */
    @Test
    fun vann_logget_i_vaner_overskrives_ikke_av_75_hard() {
        val k = FalskKonto("vaner_data", vaner(6)); koble(k)
        startMed(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 750))))
        VanerVann.husk(ctx, idag, 500, 750)
        kjor { VanerVann.sendVentende(ctx) }
        assertEquals(7, glassIVaner(k))
        // Halve glass rundes opp til hele i Vaner, og «Angre» går tilbake til det som var.
        assertEquals(1000, VanerVann.nyMengde(500, 875, 375, 250))
        assertEquals(0, VanerVann.nyMengde(500, 0, -375, 250))
        assertEquals(500, VanerVann.nyMengde(500, 750, -250, 250))
    }

    /** Lagringen kom fram, men svaret ble borte på dårlig nett: vannet skal ikke telles to ganger. */
    @Test
    fun vann_telles_ikke_to_ganger_naar_svaret_ble_borte() {
        val k = FalskKonto("vaner_data", vaner(2)); koble(k)
        startMed(Data(regler = Regler.HARD, start = idag, dager = mapOf(idag to Dag(vannMl = 750))))
        VanerVann.husk(ctx, idag, 500, 750)
        no.sparhell.felles.nettForTest = { m, s, b -> val r = k.svar(m, s, b); if (m == "PATCH") -1 to "" else r }
        kjor { VanerVann.sendVentende(ctx) }
        assertEquals(3, glassIVaner(k))
        // Vaner får ett glass til imens (på en annen måte enn 75 Hard).
        no.sparhell.felles.nettForTest = { m, s, b -> k.svar(m, s, b) }
        kjor { assertTrue(VanerVann.sendVentende(ctx)) }
        assertEquals("Glasset ble telt to ganger", 3, glassIVaner(k))
    }

    /** Konto uten Vaner-data: en dag som glapp, skal likevel vurderes. */
    @Test
    fun uten_vaner_data_vurderes_dagen_som_glapp() {
        val start = idag.minusDays(2)
        val d = Data(regler = Regler.HARD, start = start)
        startMed(d)
        koble(FalskKonto("trening_data", Lager.tilJson(d)))
        kjor { hentOgVurderGlipp(ctx) }
        assertEquals("Runden ble aldri startet på nytt", idag, data().start)
    }

    /** Første gang uten nett etter oppdateringen: den gamle versjonen husket ikke når kontoen sist ble lest. */
    @Test
    fun rett_etter_oppdatering_uten_nett_startes_ikke_runden_paa_nytt() {
        val start = idag.minusDays(1)
        startMed(Data(regler = Regler.HARD, start = start))
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putString("sist-test", "2027-01-19T10:00:00Z").commit()
        kjor { hentOgVurderGlipp(ctx) }
        assertEquals(start, data().start)
    }

    /** Står appen åpen over midnatt, vurderes gårsdagen med en gang – også når kontoen må leses først. */
    @Test
    fun midnatt_mens_appen_er_aapen_vurderer_gaarsdagen() {
        val iGaar = LocalDate.now().minusDays(1)
        Klokke.idag = { iGaar }
        val d = Data(regler = Regler.HARD, start = iGaar)
        startMed(d)
        koble(FalskKonto("trening_data", Lager.tilJson(d)))
        rule.setContent { ElisabethTema { Hard75App() } }
        rule.waitForIdle()
        Klokke.idag = { LocalDate.now() }
        rule.mainClock.advanceTimeBy(1_500)
        rule.waitUntil(15_000) { data().start != iGaar }
        assertEquals(LocalDate.now(), data().start)
    }

    @Test
    fun utlogging_lar_ingenting_ligge_igjen() {
        startMed(Data(regler = Regler.HARD, start = idag))
        java.io.File(ctx.filesDir, "hard75-test.json.bad").writeText("gammel kopi")
        VanerVann.husk(ctx, idag, 0, 250)
        Konto.loggUt(ctx)
        assertTrue(ctx.filesDir.listFiles().orEmpty().none { it.name.startsWith("hard75-test") })
        assertFalse(ctx.getSharedPreferences("vaner-vann", Context.MODE_PRIVATE).contains("venter-test"))
    }

    // ── Kveldsrettingene 23.12.2026: utlogging bare her, utkastet, svaret, nødstart og uleselig innhold ──

    private fun medNokkel() = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet").putString("refresh", "oppdiktet").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()

    /** Uten «scope=local» ble hun logget ut av alle appene på begge telefonene. */
    @Test
    fun logg_ut_gjelder_bare_denne_appen() {
        medNokkel(); val stier = java.util.concurrent.CopyOnWriteArrayList<String>()
        no.sparhell.felles.nettForTest = { _, s, _ -> stier += s; 200 to "[]" }
        Konto.loggUt(ctx)
        rule.waitUntil(10_000) { stier.any { it.startsWith("/auth/v1/logout") } }
        assertEquals(listOf("/auth/v1/logout?scope=local"), stier.filter { it.startsWith("/auth/v1/logout") })
        assertFalse("Hun valgte det selv", Konto.tvungetUt.value)
    }

    @Test
    fun ble_hun_logget_ut_sier_innloggingen_det() {
        medNokkel(); no.sparhell.felles.nettForTest = { _, _, _ -> 200 to "[]" }
        Konto.loggUt(ctx, tvunget = true); Konto.init(ctx)
        rule.setContent { ElisabethTema { Hard75App() } }; rule.waitForIdle()
        assertTrue(finnes("Du ble logget ut. Logg inn igjen, så er alt der som før."))
    }

    /** Teksten ligger der når hun kommer tilbake, også etter at appen er sveipet bort (alt leses fra telefonen). */
    @Test
    fun det_hun_skriver_til_claude_forsvinner_ikke() {
        medNokkel(); no.sparhell.felles.nettForTest = { _, _, _ -> 200 to "[]" }
        val vis = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { ElisabethTema { if (vis.value) no.sparhell.felles.ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Halvskrevet ønske"); rule.waitForIdle()
        vis.value = false; rule.waitForIdle(); no.sparhell.felles.ChatUtkast.last(ctx, null); assertEquals("", no.sparhell.felles.ChatUtkast.tekst)
        vis.value = true; rule.waitForIdle()
        assertTrue("Utkastet er borte", finnes("Halvskrevet ønske"))
        Konto.loggUt(ctx); no.sparhell.felles.ChatUtkast.last(ctx, "test"); assertEquals("Logget hun ut selv, skal det ikke ligge igjen", "", no.sparhell.felles.ChatUtkast.tekst)
    }

    /** Går hun ut av chatten idet meldingen sendes, skal Claude likevel bli bedt om å svare, og feltet tømmes. */
    @Test
    fun claude_svarer_selv_om_hun_gaar_ut_av_chatten() {
        medNokkel(); val stier = java.util.concurrent.CopyOnWriteArrayList<String>(); val slipp = java.util.concurrent.CountDownLatch(1)
        no.sparhell.felles.nettForTest = { m, s, _ -> stier += "$m $s"; if (m == "POST" && s.contains("_meldinger")) slipp.await(10, java.util.concurrent.TimeUnit.SECONDS); 200 to "[]" }
        val vis = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { ElisabethTema { if (vis.value) no.sparhell.felles.ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Hei"); rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Send")).performClick()
        rule.waitUntil(10_000) { stier.any { it.startsWith("POST") && it.contains("_meldinger") } }
        vis.value = false; rule.waitForIdle(); slipp.countDown()
        rule.waitUntil(10_000) { rule.waitForIdle(); stier.any { it.contains("/functions/v1/trening-claude") } }
        assertEquals("", no.sparhell.felles.ChatUtkast.tekst)
    }

    @Test
    fun krasjer_appen_to_ganger_ved_oppstart_kommer_hun_likevel_til_chatten() {
        val N = no.sparhell.felles.Nodstart
        N.apner(); N.krasjet(ctx); assertFalse("Ett krasj er ikke nok", N.aktiv(ctx))
        N.krasjet(ctx); assertTrue(N.aktiv(ctx))
        rule.setContent { ElisabethTema { no.sparhell.felles.MedNodstart { error("appen skal ikke åpnes") } } }; rule.waitForIdle()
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
        no.sparhell.felles.nettForTest = { m, s, _ -> if (m != "GET" && s.contains("_data")) skrev += s; 200 to "[{\"data\":{\"dager\":{\"2027-01-01\":5}},\"oppdatert\":\"2027-01-01T00:00:00Z\"}]" }
        kjor { Sky.hent(ctx) }; kjor { Sky.push(ctx) }
        assertEquals(emptyList<String>(), skrev.toList())
    }

    /** En nyere versjon på den andre telefonen har lagret noe denne ikke kjenner. Det skal ligge der også etter at denne har lagret. */
    @Test
    fun felt_fra_en_nyere_versjon_blir_liggende_i_kontoen() {
        medNokkel(); val server = org.json.JSONObject("""{"nyFunksjon":{"a":7},"dager":{"2027-01-20":{"kosthold":true,"nyttFelt":"behold"}}}"""); var sendt: org.json.JSONObject? = null
        no.sparhell.felles.nettForTest = { m, s, b ->
            if (m == "PATCH" && s.contains("_data?")) { sendt = org.json.JSONObject(b!!).getJSONObject("data"); 200 to "[{\"oppdatert\":\"x\"}]" }
            else if (m == "GET" && s.contains("_data?")) 200 to org.json.JSONArray().put(org.json.JSONObject().put("data", server).put("oppdatert", "2027-01-01T00:00:00Z")).toString()
            else 200 to "[]"
        }
        kjor { Sky.hent(ctx) }
        Lager.settDag(ctx, idag) { it.copy(sider = 12) }
        kjor { Sky.push(ctx) }
        val ut = sendt ?: error("ingenting ble lagret")
        assertEquals("nytt felt øverst", 7, ut.getJSONObject("nyFunksjon").getInt("a"))
        val dag = ut.getJSONObject("dager").getJSONObject("2027-01-20")
        assertEquals("behold", dag.getString("nyttFelt")); assertEquals(12, dag.getInt("sider")); assertTrue(dag.getBoolean("kosthold"))
    }
}
