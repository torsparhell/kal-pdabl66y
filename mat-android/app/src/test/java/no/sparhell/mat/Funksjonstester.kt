package no.sparhell.mat

import android.content.Context
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithContentDescription
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import no.sparhell.felles.ElisabethTema
import no.sparhell.felles.Fargetema
import no.sparhell.felles.FellesTema
import no.sparhell.felles.Konto
import no.sparhell.felles.Oppdatering
import no.sparhell.felles.Skjul
import no.sparhell.felles.SkjulForSkjermbilde
import no.sparhell.felles.Tema
import no.sparhell.felles.angreBoble
import no.sparhell.felles.nettForTest
import org.json.JSONObject
import org.junit.After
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
 * Funksjonstester: trykker seg gjennom Mat slik Elisabeth gjør, og sjekker både skjermen og det som er lagret.
 * Kjøres før hvert bygg (.github/workflows/mat-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Bare OPPDIKTEDE data og falske svar – ingen nett, ingen database (Elisabeths data er hellige).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h915dp-xxhdpi")
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()
    private val naa: Instant = Instant.parse("2027-01-20T11:30:00Z")
    private val idag: LocalDate get() = Klokke.idag()
    /** Alt som er sendt: metode, sti og innhold. */
    private val sendt = java.util.Collections.synchronizedList(mutableListOf<Triple<String, String, String?>>())
    /** Svaret fra Edge-funksjonen «mat» for hver handling. */
    private val mat = java.util.concurrent.ConcurrentHashMap<String, Pair<Int, String>>()

    private val brod = """{"navn":"Grovbrød","gram":80,"mengde":"2 skiver","per100":{"kcal":239,"protein":9.3,"karbo":40.6,"fett":3.1,"fiber":6,"sukker":2.3},"kilde":"matvaretabellen","kilde_id":"05.342","kilde_navn":"Brød, grovt (50-75 %), kjøpt","porsjoner":[{"navn":"skive","gram":40}]}"""
    private val smor = """{"navn":"Smør","gram":10,"mengde":"litt","per100":{"kcal":744,"protein":0.5,"fett":82,"sukker":0.5},"kilde":"matvaretabellen","kilde_id":"x","kilde_navn":"Smør","porsjoner":[]}"""
    private val suppe = """{"navn":"Testsuppe","gram":300,"mengde":"1 tallerken","per100":{"kcal":50,"protein":2,"fiber":1,"sukker":3},"kilde":"anslag","kilde_id":null,"kilde_navn":null,"porsjoner":[]}"""
    private val tolket = """{"tittel":"Testskiver","varer":[$brod],"sporsmal":{"tekst":"Smør på skivene?","valg":[{"tekst":"Ja","varer":[$smor]},{"tekst":"Nei","varer":[]}]}}"""
    private val yoghurt = """{"navn":"Testyoghurt","gram":150,"mengde":"150 g","per100":{"kcal":90,"protein":4,"sukker":10},"kilde":"openfoodfacts","kilde_id":"96385074","kilde_navn":"Testyoghurt","porsjoner":[{"navn":"porsjon","gram":150}]}"""

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        settOppAppInfo()
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("id", "test").putString("epost", "test@eksempel.no")
            .putString("access", "falsk").putLong("utloper", Long.MAX_VALUE).commit()
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        FellesTema.glem(ctx)
        Konto.init(ctx)
        Lager.nullstill(); Kilder.glem(); Tolker.nullstill(); Kladd.lagre(ctx, "")
        Klokke.naa = { naa }
        angreBoble.value = null
        Oppdatering.nyVersjon.value = null; Oppdatering.nytt.value = emptyList()
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().putString("sist_sett", Oppdatering.versjon(ctx)).commit()
        mat.clear(); sendt.clear()
        mat["tolk"] = 200 to tolket
        mat["sok"] = 200 to """{"varer":[$smor]}"""
        nettForTest = { metode, sti, body ->
            sendt += Triple(metode, sti, body)
            when {
                sti.startsWith("/functions/v1/mat") -> mat[JSONObject(body!!).getString("handling")] ?: (500 to "{}")
                metode == "GET" -> 200 to "[]"
                else -> 201 to "[{}]"
            }
        }
    }

    @After fun ferdig() { nettForTest = null }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")
    private fun startMed(d: Data) { Lager.erstatt(ctx, d) }
    private fun start() { rule.setContent { ElisabethTema { SkjulForSkjermbilde { MatApp() } } }; rule.waitForIdle() }
    private fun vent(hva: String, f: () -> Boolean) = rule.waitUntil(hva, 10_000) { rule.runOnIdle { }; f() }
    private fun trykk(tekst: String) { val n = rule.onAllNodesWithText(tekst).onFirst(); runCatching { n.performScrollTo() }; n.performClick(); rule.waitForIdle() }
    private fun trykkB(tekst: String) { val n = rule.onAllNodesWithContentDescription(tekst).onFirst(); runCatching { n.performScrollTo() }; n.performClick(); rule.waitForIdle() }
    private fun finnes(tekst: String, del: Boolean = false) = rule.onAllNodesWithText(tekst, substring = del, ignoreCase = del, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun finnesB(tekst: String, del: Boolean = false) = rule.onAllNodesWithContentDescription(tekst, substring = del, ignoreCase = del, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()
    private fun matKall(handling: String) = sendt.filter { it.second.startsWith("/functions/v1/mat") && it.third!!.contains("\"handling\":\"$handling\"") }

    private fun v(navn: String, protein: Double = 10.0, gram: Double = 100.0) = Vare(navn, gram, "$gram g", mapOf("kcal" to 200.0, "protein" to protein, "fiber" to 4.0, "sukker" to 2.0), "matvaretabellen", "1", navn)
    private fun m(id: String, tittel: String, dagerSiden: Long = 0, varer: List<Vare> = listOf(v(tittel))) = Maltid(id, naa.minusSeconds(dagerSiden * 86400 + 3600), tittel, varer, endret = 1)

    @Test
    fun skriv_logger_med_en_gang_og_svaret_paa_spoersmaalet_telles_med() {
        startMed(Data()); start()
        assertTrue(finnes("Ingenting logget ennå", del = true))
        trykk("Skriv")
        rule.onNodeWithText("Skriv det slik du ville sagt det").performTextInput("to testskiver")
        assertEquals("Kladden huskes mens hun skriver", "to testskiver", Kladd.les(ctx))
        trykk("Logg maten")
        vent("måltidet") { data().logget.isNotEmpty() && finnes("Smør på skivene?") }
        val m1 = data().logget.single()
        assertEquals("Testskiver", m1.tittel); assertEquals("", Kladd.les(ctx))
        assertEquals(7.44, m1.sum(Naering.PROTEIN), 0.01)
        trykk("Ja")
        assertEquals("Ja", data().logget.single().svar)
        assertEquals(7.49, data().logget.single().sum(Naering.PROTEIN), 0.01)
        trykk("Mye")
        assertEquals(1.4, data().logget.single().faktor, 0.0)
        rule.onAllNodesWithText("Mye").onFirst().assertIsSelected()
        trykkB("Tilbake")
        assertTrue("Måltidet står på I dag", finnes("Testskiver"))
        assertTrue(finnesB("Protein 10 g", del = true))
    }

    @Test
    fun bilde_lagres_bare_paa_telefonen() {
        startMed(Data()); start()
        val jpeg = Bilder.tilJpeg(android.graphics.Bitmap.createBitmap(2000, 1000, android.graphics.Bitmap.Config.ARGB_8888))
        rule.runOnUiThread { Tolker.start(ctx, null, jpeg, null) }
        vent("måltidet") { data().logget.isNotEmpty() }
        val id = data().logget.single().id
        assertTrue(Bilder.finnes(ctx, id))
        assertTrue(matKall("tolk").single().third!!.contains("\"bilde\""))
        runBlockingPush()
        assertTrue("Bildet er aldri med i kontoen", sendt.filter { "trening_data" in it.second && it.first != "GET" }.let { l -> l.isNotEmpty() && l.none { "bilde" in (it.third ?: "") } })
        assertTrue("Hun var på I dag: der står måltidet", finnes("Testskiver"))
    }
    private fun runBlockingPush() = kotlinx.coroutines.runBlocking { Sky.push(ctx) }

    @Test
    fun feil_fra_tjenesten_mister_ingenting_og_kan_proeves_igjen() {
        mat["tolk"] = 422 to """{"feil":"Fant ingen mat i teksten"}"""
        startMed(Data()); start()
        trykk("Skriv")
        rule.onNodeWithText("Skriv det slik du ville sagt det").performTextInput("noe rart")
        trykk("Logg maten")
        vent("feilen") { finnes("Fant ingen mat i teksten") }
        assertTrue(data().logget.isEmpty()); assertEquals("noe rart", Kladd.les(ctx))
        mat["tolk"] = 200 to tolket
        trykk("Prøv igjen")
        vent("måltidet") { data().logget.size == 1 }
    }

    @Test
    fun maaltidet_kan_rettes_slettes_og_angres() {
        startMed(Data(listOf(m("a", "Testgryte", varer = listOf(v("Testkjøtt"), v("Testris")))))); start()
        trykk("Testgryte")
        trykk("Testris")
        assertTrue("Kilden står på varen", finnes("Matvaretabellen: Testris"))
        trykkB("Mer Testris")
        assertEquals(110.0, data().maltid("a")!!.varer[1].gram, 0.01)
        trykk("Fjern")
        assertEquals(listOf("Testkjøtt"), data().maltid("a")!!.varer.map { it.navn })
        rule.runOnUiThread { angreBoble.value!!.angre!!.invoke() }; rule.waitForIdle()
        assertEquals(2, data().maltid("a")!!.varer.size)
        trykk("Legg til")
        rule.onNodeWithText("Matvare").performTextInput("smør")
        vent("treff") { finnes("Smør") }
        trykk("Smør")
        assertEquals(3, data().maltid("a")!!.varer.size)
        trykkB("Slett måltidet")
        assertTrue(data().logget.isEmpty()); assertTrue("Merket har ikke innhold", data().maltider.single().let { it.varer.isEmpty() && it.tittel.isEmpty() })
        rule.runOnUiThread { angreBoble.value!!.angre!!.invoke() }; rule.waitForIdle()
        assertEquals("Testgryte", data().logget.single().tittel)
    }

    @Test
    fun anslag_er_merket_og_tiden_kan_ikke_vaere_fram_i_tid() {
        mat["tolk"] = 200 to """{"tittel":"Testsuppe","varer":[$suppe],"sporsmal":null}"""
        startMed(Data()); start()
        rule.runOnUiThread { Tolker.start(ctx, "suppe", null, null) }
        vent("måltidet") { finnes("Testsuppe") }
        trykk("Testsuppe")
        assertTrue(finnes("anslag"))
        val id = data().logget.single().id
        assertNotNull(Handling.settTid(ctx, id, naa.plusSeconds(60)))
        assertNull(Handling.settTid(ctx, id, naa.minusSeconds(3600)))
        assertEquals(naa.minusSeconds(3600), data().maltid(id)!!.tid)
    }

    @Test
    fun spiser_du_ofte_logger_med_ett_trykk() {
        startMed(Data(listOf(m("a", "Testgrøt", 1), m("b", "Testgrøt", 2), m("c", "Noe annet", 3)))); start()
        assertTrue(finnes("Spiser du ofte"))
        assertFalse("Bare én gang er ikke ofte", finnes("Noe annet"))
        trykk("Testgrøt")
        assertEquals(1, data().paDag(idag).size)
        rule.runOnUiThread { angreBoble.value!!.angre!!.invoke() }; rule.waitForIdle()
        assertEquals(0, data().paDag(idag).size)
    }

    @Test
    fun kalorier_finnes_ingen_steder_foer_hun_slaar_dem_paa() {
        startMed(Data(listOf(m("a", "Testgryte")))); start()
        fun ingen(hvor: String) { assertFalse("kcal i $hvor", finnes("kcal", del = true) || finnesB("kcal", del = true)); assertFalse("kalorier i $hvor", finnes("kalori", del = true) || finnesB("kalori", del = true)) }
        ingen("I dag"); trykk("Testgryte"); ingen("måltidet"); trykk("Legg til"); ingen("legg til")
        rule.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }; rule.waitForIdle()
        if (!finnes("Mønstre")) trykkB("Tilbake")
        trykk("Kalender"); ingen("Kalender"); trykk("Mønstre"); ingen("Mønstre"); trykk("I dag")
        trykkB("Innstillinger"); ingen("Innstillinger")
        trykk("Næring og mål"); assertTrue(finnes("Vis kalorier"))
        trykk("Vis kalorier")
        assertTrue(data().inn.visKalorier)
        trykkB("Tilbake"); trykkB("Tilbake")
        assertTrue(finnesB("Kalorier 200 kcal", del = true))
    }

    @Test
    fun maal_har_ingen_tall_foer_hun_velger_dem() {
        startMed(Data()); start()
        assertEquals(listOf(Naering.PROTEIN, Naering.FIBER, Naering.SUKKER), data().inn.mal.map { it.naering })
        assertTrue(data().inn.mal.all { it.tall == null })
        trykkB("Innstillinger"); trykk("Næring og mål")
        trykkB("Mer fiber")
        assertEquals(1.0, data().inn.mal[1].tall!!, 0.0)
        trykkB("Mindre fiber")
        assertNull("Under ett steg er målet borte igjen", data().inn.mal[1].tall)
        rule.onAllNodesWithText("Velg").onFirst().performClick(); rule.waitForIdle()
        rule.onNodeWithText("Protein per dag, g").performTextReplacement("72,5"); trykk("Lagre målet")
        assertEquals(72.5, data().inn.mal[0].tall!!, 0.0)
        assertTrue(finnes("Minst"))
        trykk("Jern"); assertEquals(Naering.JERN, data().inn.mal.last().naering)
        trykkB("Fjern sukker"); assertTrue(data().inn.mal.none { it.naering == Naering.SUKKER })
        trykkB("Tilbake"); trykkB("Tilbake")
        assertTrue("Målet leses opp, uten dom", finnesB("Protein 0 g, mål minst 73 g"))
    }

    @Test
    fun strekkode_kjent_vare_lagres_med_porsjon() {
        mat["ean"] = 200 to """{"funnet":true,"vare":$yoghurt}"""
        startMed(Data()); var lagret: String? = null
        rule.setContent { ElisabethTema { SkannSkjerm(null, {}, { lagret = it }) } }; rule.waitForIdle()
        rule.onNodeWithText("Tallene under strekkoden").performTextInput("96385074"); trykk("Finn varen")
        vent("varen") { lagret != null }
        val m = data().maltid(lagret!!)!!
        assertEquals("Testyoghurt", m.tittel); assertEquals(6.0, m.sum(Naering.PROTEIN), 0.01)
    }

    @Test
    fun strekkode_ukjent_vare_ber_om_naeringstabellen() {
        mat["ean"] = 200 to """{"funnet":false,"navn":"Testkjeks"}"""
        startMed(Data())
        rule.setContent { ElisabethTema { SkannSkjerm(null, {}, {}) } }; rule.waitForIdle()
        rule.onNodeWithText("Tallene under strekkoden").performTextInput("96385074"); trykk("Finn varen")
        vent("ukjent") { finnes("Ta bilde av tabellen") }
        assertTrue(finnes("Testkjeks")); assertTrue(data().logget.isEmpty())
    }

    @Test
    fun strekkode_leses_i_begge_retninger_og_kontrollsifferet_sjekkes() {
        val kode = "4006381333931"
        val b = com.google.zxing.oned.EAN13Writer().encode(kode, com.google.zxing.BarcodeFormat.EAN_13, 400, 160)
        fun lys(x: Int, y: Int): Byte = if (x in 40 until 440 && y in 40 until 200 && b.get(x - 40, y - 40)) 0 else -1
        val ligg = ByteArray(480 * 240) { lys(it % 480, it / 480) }
        assertEquals(kode, Strekkode.les(ligg, 480, 240))
        val staa = ByteArray(480 * 240) { lys(it / 240, it % 240) }   // kameraet på siden
        assertEquals(kode, Strekkode.les(staa, 240, 480))
        assertTrue(Strekkode.gyldig("96385074")); assertFalse(Strekkode.gyldig("4006381333932")); assertFalse(Strekkode.gyldig("12"))
    }

    @Test
    fun kalender_viser_dagen_og_logger_paa_en_tidligere_dag() {
        startMed(Data(listOf(m("a", "Testtaco", 2)))); start()
        trykk("Kalender")
        trykkB(dagTekst(idag.minusDays(2)) + ", logget")
        assertTrue(finnes("Testtaco"))
        trykkB(dagTekst(idag.minusDays(3)))
        assertTrue(finnes("Ingenting logget denne dagen."))
        trykk("Skriv")
        rule.onNodeWithText("Skriv det slik du ville sagt det").performTextInput("testskiver"); trykk("Logg maten")
        vent("måltidet") { data().paDag(idag.minusDays(3)).size == 1 }
        assertEquals(12, data().paDag(idag.minusDays(3)).single().tid.atZone(Klokke.sone).hour)
    }

    private val mye = (0 until 24L).map { m("d$it", if (it % 2 == 0L) "Testmelk" else "Testbrød", it) }

    @Test
    fun monstre_viser_snitt_og_plager_bare_naar_koblingen_er_paa() {
        startMed(Data(mye)); start()
        trykk("Mønstre")
        assertTrue(finnes("Bygger på 7 dager med logg", del = true))
        assertFalse(finnes("Mat og plager fra Symptomer", del = true))
        val plage = Plage("Testplage", (0 until 24L step 4).map { idag.minusDays(it) }.toSet())
        rule.runOnUiThread { Handling.innstillinger(ctx) { it.copy(symptomerPa = true) }; Kilder.plager.value = listOf(plage) }
        rule.waitForIdle()
        assertTrue(finnes("6 av 12 dager med · 0 av 12 dager uten"))
        assertTrue(finnes("De sier ikke hva som er grunnen", del = true))
        assertNull("For tidlig med lite data", Analyse.sammen(Data(mye.take(8)), plage, idag))
    }

    @Test
    fun symptomer_leses_bare_naar_koblingen_er_paa() {
        startMed(Data())
        kotlinx.coroutines.runBlocking { Kilder.hent(ctx, tving = true) }
        assertTrue(sendt.none { "eq.symptomer" in it.second })
        Handling.innstillinger(ctx) { it.copy(symptomerPa = true) }
        kotlinx.coroutines.runBlocking { Kilder.hent(ctx, tving = true) }
        assertTrue(sendt.any { "eq.symptomer" in it.second && it.first == "GET" })
        assertTrue("Mat skriver aldri i de andre appene", sendt.none { it.first != "GET" && ("vaner_data" in it.second || "eq.symptomer" in it.second || "eq.hard75" in it.second) })
        val p = Kilder.tolkSymptomer(JSONObject("""{"symptomer":[{"id":"h","navn":"Testplage"},{"id":"x","navn":"Slettet","slettet":true}],"hendelser":[{"symptomId":"h","start":"2027-01-19T10:00:00Z"},{"symptomId":"h","start":"2027-01-18T10:00:00Z","slettet":true}]}"""))
        assertEquals(listOf(Plage("Testplage", setOf(LocalDate.of(2027, 1, 19)))), p)
    }

    @Test
    fun vann_og_kaffe_kommer_fra_vaner() {
        val v = Kilder.tolkVaner(JSONObject("""{"vaner":[{"id":"1","navn":"Vann","type":"TELL","enhet":"glass"},{"id":"2","navn":"Kaffe","type":"TELL"}],"logg":{"1":{"2027-01-20":4,"2027-01-19":-1},"2":{"2027-01-20":1}}}"""))
        assertEquals(Drikke(1000, 1), v[idag]); assertNull(v[idag.minusDays(1)]?.vannMl)
        startMed(Data()); start()
        assertFalse(finnes("Hentes fra Vaner"))
        rule.runOnUiThread { Kilder.drikke.value = v }; rule.waitForIdle()
        assertTrue(finnes("1 l vann · 1 kopp kaffe"))
    }

    @Test
    fun tema_ikon_og_samme_tema_i_alle_appene() {
        startMed(Data()); start()
        assertEquals(Tema.CREEPY_CUTE, Fargetema.valgt.value)
        assertFalse("Av til hun slår det på", FellesTema.paa.value)
        trykkB("Innstillinger"); trykk("Tema og ikon")
        trykk("Kawaii"); assertEquals(Tema.KAWAII, Fargetema.valgt.value)
        assertTrue("Ingenting sendes når det er av", sendt.none { it.first == "POST" && it.third?.contains("\"felles\"") == true })
        trykk("Samme tema i alle appene")
        vent("sendingen") { sendt.any { it.first == "POST" && it.third?.contains("\"app\":\"felles\"") == true && it.third!!.contains("KAWAII") } }
        trykk("Vampyreple"); assertEquals(Ikon.EPLE, AppIkon.valgt(ctx))
        fun pa(i: Ikon) = ctx.packageManager.getComponentEnabledSetting(AppIkon.komponent(ctx, i))
        assertEquals(android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED, pa(Ikon.EPLE))
        assertEquals(android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED, pa(Ikon.BOLLE))
    }

    @Test
    fun felles_tema_foelger_den_nyeste_og_bare_naar_det_er_paa() {
        val gammel = nettForTest!!
        fun konto(json: String) { nettForTest = { m, s, b -> if (m == "GET" && "eq.felles" in s) 200 to """[{"data":$json}]""" else gammel(m, s, b) } }
        Fargetema.last(ctx)
        konto("""{"paa":false,"tema":"HALLOWEEN","pynt":true,"tid":5}""")
        kotlinx.coroutines.runBlocking { FellesTema.synk(ctx) }
        assertEquals(Tema.CREEPY_CUTE, Fargetema.valgt.value)
        konto("""{"paa":true,"tema":"HALLOWEEN","pynt":false,"tid":6}""")
        kotlinx.coroutines.runBlocking { FellesTema.synk(ctx) }
        assertEquals(Tema.HALLOWEEN, Fargetema.valgt.value); assertFalse(Fargetema.pynt.value); assertTrue(FellesTema.paa.value)
        konto("""{"paa":true,"tema":"FINNES_IKKE","pynt":true,"tid":7}""")
        kotlinx.coroutines.runBlocking { FellesTema.synk(ctx) }
        assertEquals("Et ukjent tema endrer ingenting", Tema.HALLOWEEN, Fargetema.valgt.value)
        assertEquals("Valget huskes ved neste oppstart", Tema.HALLOWEEN, Fargetema.last(ctx))
    }

    @Test
    fun to_telefoner_flettes_og_sletting_kommer_ikke_tilbake() {
        val a = Data(listOf(m("1", "Gammel").copy(endret = 10), m("2", "Bare her").copy(endret = 10)))
        val b = Data(listOf(m("1", "Ny").copy(endret = 20), Maltid("3", naa, "", emptyList(), slettet = true, endret = 30)))
        val f = Flett.flett(a, b)
        assertEquals("Ny", f.maltid("1")!!.tittel); assertNotNull(f.maltid("2")); assertNull(f.maltid("3"))
        assertEquals("Slettet alt fjerner det som er eldre", 0, Flett.flett(f, Data(slettetAlt = 100)).maltider.size)
        val full = Data(listOf(Maltid("x", naa, "T", listOf(v("A")), 0.7, Sporsmal("S?", listOf(Valg("Ja", listOf(v("B"))), Valg("Nei", emptyList()))), "Ja", 5)),
            Innstillinger(listOf(Mal(Naering.SALT, 5.5, Retning.UNDER), Mal(Naering.PROTEIN)), true, 1140, true, 6))
        assertEquals("Alt overlever lagring", full, Json.fraJson(JSONObject(Json.tilJson(full).toString())))
    }

    @Test
    fun dagen_paa_et_maaltid_endres_fra_tittelen() {
        startMed(Data(listOf(m("a", "Testgryte")))); start()
        trykk("Testgryte"); trykk("${maltidNavn(data().maltid("a")!!.tid)} kl. ${data().maltid("a")!!.tid.atZone(Klokke.sone).format(Kl)}")
        trykkB("Dagen før"); trykk("Lagre tiden")
        assertEquals(naa.minusSeconds(3600 + 86400), data().maltid("a")!!.tid)
    }

    @Test
    fun paaminnelse_slaas_paa_med_klokkeslett_og_av_igjen() {
        startMed(Data()); start()
        trykkB("Innstillinger"); trykk("Minn meg på å logge")
        assertNull("Av til hun har valgt tid", data().inn.paminnelse)
        trykk("Slå på påminnelsen"); assertEquals(19 * 60, data().inn.paminnelse)
        assertTrue(finnes("19:00"))
        trykk("Minn meg på å logge"); assertNull(data().inn.paminnelse)
    }

    @Test
    fun paaminnelse_er_av_og_gaar_til_valgt_tid() {
        assertNull(Data().inn.paminnelse)
        val sone = java.time.ZoneId.of("Europe/Oslo")
        assertEquals(30 * 60_000L + 1000, Paminnelse.ventMs(java.time.ZonedDateTime.of(2027, 1, 20, 18, 30, 0, 0, sone), 19 * 60))
        assertEquals(24 * 3600_000L + 1000, Paminnelse.ventMs(java.time.ZonedDateTime.of(2027, 1, 20, 19, 0, 0, 0, sone), 19 * 60))
    }

    @Test
    fun skjermbildet_til_claude_skjuler_tallene_og_chatten_aapnes() {
        startMed(Data()); start()
        assertTrue(Skjul.iDenneAppen)
        rule.runOnUiThread { Skjul.aktiv.value = true }; rule.waitForIdle()
        assertTrue(finnes("Tallene dine er skjult"))
        rule.runOnUiThread { Skjul.aktiv.value = false }; rule.waitForIdle()
        assertTrue(finnes("Claude"))
    }

    /** Skjermbilder med oppdiktede data, lagt ved kjøringen på prøvegrenene, så skjermene kan ses mot skissen. */
    @OptIn(com.github.takahirom.roborazzi.ExperimentalRoborazziApi::class)
    @org.robolectric.annotation.GraphicsMode(org.robolectric.annotation.GraphicsMode.Mode.NATIVE)
    @Test
    fun skjermbilder() {
        fun bilde(navn: String) { com.github.takahirom.roborazzi.captureScreenRoboImage("build/skjermbilder/$navn.png") }
        mat["ean"] = 200 to """{"funnet":false,"navn":"Testkjeks"}"""
        startMed(Data(mye + listOf(m("s", "Testsuppe med egg", 0, listOf(v("Testsuppe", 5.0, 300.0), v("Egg", 12.0))), m("s2", "Testsuppe med egg", 1)),
            Innstillinger(listOf(Mal(Naering.PROTEIN, 80.0), Mal(Naering.FIBER, 25.0), Mal(Naering.SUKKER, 50.0), Mal(Naering.KARBO)), endret = 1)))
        Kilder.drikke.value = mapOf(idag to Drikke(1500, 2))
        start(); bilde("1-idag")
        trykk("Kalender"); bilde("2-kalender"); trykk("Mønstre"); bilde("3-monstre"); trykk("I dag")
        rule.runOnUiThread { Tolker.start(ctx, "to testskiver", null, null) }
        vent("måltidet") { finnes("Testskiver") }
        trykk("Testskiver"); bilde("4-maltid"); trykkB("Tilbake")
        trykkB("Innstillinger"); bilde("5-innstillinger"); trykk("Næring og mål"); bilde("6-maal"); trykkB("Tilbake"); trykk("Tema og ikon"); bilde("7-tema")
    }

    @Test
    fun slett_alt_toemmer_telefonen_og_kontoen() {
        startMed(Data(listOf(m("a", "Testgryte"))))
        Bilder.lagre(ctx, "a", byteArrayOf(1))
        assertTrue(kotlinx.coroutines.runBlocking { Sky.slettAlt(ctx) })
        assertTrue(data().maltider.isEmpty()); assertFalse(Bilder.finnes(ctx, "a"))
        assertTrue(sendt.any { it.first == "POST" && it.third?.contains("slettetAlt") == true })
    }
}
