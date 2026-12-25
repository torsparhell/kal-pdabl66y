package no.sparhell.vaner

import no.sparhell.felles.*
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.hasSetTextAction
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.isToggleable
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onLast
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.longClick
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextReplacement
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ApplicationProvider
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.work.testing.WorkManagerTestInitHelper
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import androidx.activity.compose.setContent
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.LocalTime
import android.app.Application
import android.app.NotificationManager
import androidx.work.ListenableWorker
import androidx.work.testing.TestListenableWorkerBuilder
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertFalse
import org.robolectric.Shadows.shadowOf

/**
 * Funksjonstester: trykker seg gjennom appen slik Elisabeth gjør, og sjekker at det faktisk virker.
 * Kjøres før HVERT bygg til Play (.github/workflows/vaner-android.yml). Feiler én, kommer ingen ny versjon ut.
 * Se vaner-android/KVALITET.md: hver ny funksjon skal ha minst én test her som bruker den fra start til slutt.
 * Bare OPPDIKTEDE data – testene henter aldri noe fra nett eller database (Elisabeths data er hellige).
 */
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35], qualifiers = "w412dp-h1200dp-xxhdpi")
// balanse-ok: «{ikke json» er en tekststreng i testen for uleselig fil.
class Funksjonstester {
    @get:Rule val rule = createAndroidComposeRule<ComponentActivity>()
    private val ctx: Context get() = ApplicationProvider.getApplicationContext()

    @Before
    fun oppsett() {
        WorkManagerTestInitHelper.initializeTestWorkManager(ctx)
        // Oppdiktet konto uten tilgangsnøkkel, så appen prøver ikke å hente noe fra skyen.
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit()
            .putString("id", "test").putString("epost", "test@eksempel.no").commit()
        Konto.init(ctx)
        Lager.nullstill()
        Oppdatering.nyVersjon.value = null
        Oppdatering.nytt.value = emptyList()
        Oppdatering.boblenLukket.value = false
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit()
            .putString("sist_sett", Oppdatering.versjon(ctx)).commit()
    }

    private fun data(): Data = Lager.data.value ?: error("Ingen data lastet")

    private fun trykk(tekst: String) {
        rule.onAllNodesWithText(tekst, useUnmergedTree = true).onFirst().performClick()
        rule.waitForIdle()
    }

    /** Fanen «I dag» i fanelinjen (siste treff; overskriften i Min dag heter også «I dag»). */
    private fun tilIDag() {
        rule.onAllNodesWithText("I dag", useUnmergedTree = true).onLast().performClick()
        rule.waitForIdle()
    }

    private fun skriv(tekst: String) {
        rule.onAllNodes(hasSetTextAction()).onFirst().performTextInput(tekst)
        rule.waitForIdle()
    }

    private fun hasClickLabel(label: String) = SemanticsMatcher("klikk: $label") { it.config.getOrNull(SemanticsActions.OnClick)?.label == label }

    private fun finnes(tekst: String, substring: Boolean = false) =
        rule.onAllNodesWithText(tekst, substring = substring, useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty()

    // ---------- Rutiner (03.12.2026: det fantes ingen måte å legge vaner i en rutine når hun ikke hadde vaner) ----------

    @Test
    fun nyRutine_utenVaner_kanFaaEnNyVane() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        assertTrue("Knappen «Ny rutine» mangler i Vaner-fanen", finnes("Ny rutine"))
        trykk("Ny rutine")
        skriv("Morgenrutine")

        assertTrue("Knappen «Ny vane i rutinen» mangler", finnes("Ny vane i rutinen"))
        rule.onNodeWithText("Ny vane i rutinen", useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
        skriv("Drikk vann")
        trykk("Lagre") // lagrer vanen og går tilbake til rutinen

        assertTrue("Rutinen ble borte etter at vanen ble laget", finnes("Morgenrutine"))
        assertTrue("Den nye vanen vises ikke i rutinen", finnes("Drikk vann"))
        trykk("Lagre") // lagrer rutinen

        val d = data()
        val vane = d.vaner.single { it.navn == "Drikk vann" }
        val rutine = d.rutiner.single { it.navn == "Morgenrutine" }
        assertEquals("Vanen ble ikke lagt i rutinen", listOf(vane.id), rutine.vaner)
        assertTrue("Vaner-fanen viser ikke at rutinen har 1 vane", finnes("1 vane", substring = true))
    }

    @Test
    fun eksisterendeVane_kanLeggesIRutine() {
        val les = Vane(id = "v1", navn = "Les 15 minutter")
        Lager.erstatt(ctx, Data(vaner = listOf(les), rutiner = listOf(Rutine(id = "r1", navn = "Kveldsrutine", tid = LocalTime.of(21, 0)))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Kveldsrutine")
        trykk("Les 15 minutter")
        trykk("Lagre")

        assertEquals(listOf("v1"), data().rutiner.single().vaner)
        assertTrue(finnes("1 vane", substring = true))
    }

    @Test
    fun rutine_overleverLagringOgSynk() {
        val v = Vane(id = "v1", navn = "Strekk ut")
        val r = Rutine(id = "r1", navn = "Morgen", vaner = listOf("v1"))
        val d = Data(vaner = listOf(v), rutiner = listOf(r))

        // Lagres til fil og leses inn igjen.
        val lest = Lager.fraJson(Lager.tilJson(d))
        assertEquals(listOf("v1"), lest.rutiner.single().vaner)

        // Synk: denne telefonen la vanen i rutinen, kontoen har ikke endret noe.
        val grunn = Data(vaner = listOf(v), rutiner = listOf(r.copy(vaner = emptyList())))
        val lokal = Lager.stemple(grunn, d)
        val flettet = Flett.flett(grunn, lokal, grunn)
        assertEquals(listOf("v1"), flettet.rutiner.single().vaner)

        // Synk: vanen og rutinen er laget på denne telefonen samtidig (som «Ny vane i rutinen»).
        val tom = Data()
        val flettet2 = Flett.flett(tom, Lager.stemple(tom, d), tom)
        assertEquals(listOf("v1"), flettet2.rutiner.single().vaner)
    }

    // ---------- Varighet (06.12.2026) ----------

    @Test
    fun varighet_summeresIRutine_fraAppstart() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Ny vane")
        skriv("Strekk ut")
        rule.onNode(hasSetTextAction() and hasText("Hvor lang tid", substring = true)).performScrollTo().performTextInput("45") // feltet for minutter
        rule.waitForIdle()
        trykk("Lagre")
        assertEquals(45, data().vaner.single { it.navn == "Strekk ut" }.minutter)

        trykk("Ny vane")
        skriv("Les")
        trykk("Lagre")
        assertEquals("Vane uten tid skal ha 0", 0, data().vaner.single { it.navn == "Les" }.minutter)

        trykk("Ny rutine")
        skriv("Morgen")
        trykk("Strekk ut")
        assertTrue("Summen vises ikke i rutineskjermen", finnes("45 min", substring = true))
        trykk("Les")
        assertTrue("Vane uten tid skal ikke endre summen", finnes("Vaner i rutinen · 45 min"))
        trykk("Lagre")
        assertEquals(2, data().rutiner.single().vaner.size)
    }

    @Test
    fun varighet_formatOgLagring() {
        assertEquals("45 min", varighetTekst(45))
        assertEquals("1 t", varighetTekst(60))
        assertEquals("1 t 15 min", varighetTekst(75))
        val v = Vane(id = "v1", navn = "A", minutter = 30)
        val lest = Lager.fraJson(Lager.tilJson(Data(vaner = listOf(v))))
        assertEquals(30, lest.vaner.single().minutter)
        // Gamle data uten feltet
        val gammel = Lager.tilJson(Data(vaner = listOf(v)))
        gammel.getJSONArray("vaner").getJSONObject(0).remove("minutter")
        assertEquals(0, Lager.fraJson(gammel).vaner.single().minutter)
        assertEquals(30, listOf(v, Vane(navn = "B")).sumMinutter())
    }

    @Test
    fun varighet_visesPaaIDag() {
        val v = Vane(id = "v1", navn = "Strekk ut", minutter = 75)
        Lager.erstatt(ctx, Data(vaner = listOf(v), rutiner = listOf(Rutine(id = "r1", navn = "Morgen", vaner = listOf("v1")))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Rutinekortet viser ikke varighet", finnes("1 t 15 min", substring = true))
    }

    @Test
    fun iDag_rutinekortViserGjenstaaendeTid_ogFerdig_ogFoldet() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        val vaner = listOf(
            Vane(id = "a", navn = "Dusje", minutter = 10), Vane(id = "b", navn = "Frokost", minutter = 20),
            Vane(id = "c", navn = "Tøye", minutter = 30), Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0, minutter = 5),
        )
        Lager.erstatt(ctx, Data(vaner = vaner, rutiner = listOf(Rutine(id = "r1", navn = "Morgen", tid = LocalTime.of(7, 0), vaner = listOf("a", "b", "c", "k")))))
        rule.setContent { VanerTema { VanerApp() } }
        tilIDag()
        rule.waitForIdle()
        assertTrue("Skal vise 1 time igjen", finnes("Morgen · 07:00 · 1 t igjen"))
        Lager.settVerdi(ctx, "a", LocalDate.now(), 1) // Dusje gjort
        rule.waitForIdle()
        assertTrue("Skal vise 50 min igjen", finnes("Morgen · 07:00 · 50 min igjen"))
        trykk("Morgen · 07:00 · 50 min igjen") // fold sammen
        assertTrue("Gjenstående tid også når foldet", finnes("Morgen · 07:00 · 50 min igjen"))
        assertEquals(setOf("r1"), Innstillinger.foldedeRutiner(ctx))
        Lager.settVerdi(ctx, "b", LocalDate.now(), 1)
        Lager.settVerdi(ctx, "c", LocalDate.now(), HOPPET) // hoppet over teller ikke
        rule.waitForIdle()
        assertTrue("Skal vise Ferdig når alt er gjort/hoppet over", finnes("Morgen · 07:00 · Ferdig"))
    }

    @Test
    fun igjenTekst_regler() {
        val a = Vane(id = "a", navn = "A", minutter = 10)
        assertEquals("", igjenTekst(0, listOf(Vane(navn = "x"))))
        assertEquals(" · Ferdig", igjenTekst(10, emptyList()))
        assertEquals(" · 10 min igjen", igjenTekst(10, listOf(a)))
        assertEquals("", igjenTekst(10, listOf(Vane(navn = "u"))))
    }

    // ---------- Rutiner: rekkefølge, ta ut, fold sammen (07.12.2026) ----------

    private fun tre() = Data(
        vaner = listOf(Vane(id = "v1", navn = "Dusje"), Vane(id = "v2", navn = "Frokost"), Vane(id = "v3", navn = "Meditere")),
        rutiner = listOf(Rutine(id = "r1", navn = "Morgenrutine", tid = LocalTime.of(7, 0), vaner = listOf("v1", "v2"))),
    )

    @Test
    fun rutine_rekkefolgeKanEndres_ogLagres() {
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Morgenrutine")
        rule.onNode(hasContentDescription("Flytt Dusje ned"), useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
        trykk("Lagre")
        assertEquals(listOf("v2", "v1"), data().rutiner.single().vaner)
        assertEquals(listOf("v2", "v1"), Lager.fraJson(Lager.tilJson(data())).rutiner.single().vaner)

        tilIDag()
        val ys = listOf("Frokost", "Dusje").map {
            rule.onAllNodesWithText(it, useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        }
        assertTrue("Rekkefølgen gjelder ikke på I dag", ys[0] < ys[1])
    }

    @Test
    fun rutine_flyttHjelper() {
        assertEquals(listOf("b", "a", "c"), flytt(listOf("a", "b", "c"), "a", 1))
        assertEquals(listOf("a", "b", "c"), flytt(listOf("a", "b", "c"), "a", -1))
        assertEquals(listOf("a", "b", "c"), flytt(listOf("a", "b", "c"), "c", 1))
    }

    @Test
    fun vane_kanTasUtAvRutine_fraRedigerVane() {
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Frokost")   // Detalj
        rule.onNode(hasContentDescription("Rediger"), useUnmergedTree = true).performClick()
        rule.waitForIdle()
        assertTrue("Fant ikke «Ta ut av rutinen»", finnes("Ta ut av rutinen"))
        rule.onNodeWithText("Ta ut av rutinen", useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
        assertEquals(listOf("v1"), data().rutiner.single().vaner)
        assertEquals("Vanen ble slettet", 3, data().vaner.size)
    }

    @Test
    fun vane_kanTasUtAvRutine_fraRedigerRutine() {
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Vaner")
        trykk("Morgenrutine")
        rule.onNode(hasContentDescription("Ta Dusje ut av rutinen"), useUnmergedTree = true).performScrollTo().performClick()
        rule.waitForIdle()
        trykk("Lagre")
        assertEquals(listOf("v2"), data().rutiner.single().vaner)
        assertEquals(3, data().vaner.size)
    }

    @Test
    fun iDag_rutinekortKanFoldesSammen_ogHuskes() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        tilIDag()
        rule.waitForIdle()

        assertTrue(finnes("Dusje")); assertTrue(finnes("Frokost")); assertTrue(finnes("Meditere"))
        trykk("Morgenrutine · 07:00")
        assertFalse("Vanene i rutinen vises fortsatt", finnes("Dusje"))
        assertFalse(finnes("Frokost"))
        assertTrue("Vane utenfor rutinen skal alltid vises", finnes("Meditere"))
        assertTrue("Rutinekortet mangler «0 av 2» når det er foldet", finnes("0 av 2"))
        assertEquals(setOf("r1"), Innstillinger.foldedeRutiner(ctx))

        trykk("Morgenrutine · 07:00")
        assertTrue("Rutinen åpnes ikke igjen", finnes("Dusje"))
        assertTrue(Innstillinger.foldedeRutiner(ctx).isEmpty())
    }

    @Test
    fun iDag_foldetRutineHuskesVedOppstart() {
        // Lagret fra forrige gang appen var åpen: appen starter med rutinen foldet.
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().putStringSet("folded_rutiner", setOf("r1")).commit()
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        tilIDag()
        rule.waitForIdle()
        assertTrue(finnes("Morgenrutine · 07:00"))
        assertFalse("Rutinen startet åpen selv om den var foldet sist", finnes("Dusje"))
        assertTrue(finnes("Meditere"))
    }

    // ---------- Vaner ----------

    @Test
    fun nyVane_kanLages() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Ny vane")
        skriv("Gå en tur")
        trykk("Lagre")

        assertTrue(data().vaner.any { it.navn == "Gå en tur" })
        assertTrue("Den nye vanen vises ikke i listen", finnes("Gå en tur"))
    }

    // ---------- Teller-vaner uten mål (07.12.2026): bare spore hvor ofte, med statistikk ----------

    @Test
    fun tellerUtenMaal_lagesFraAppstart_telles_ogGirStatistikk() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Vaner")
        trykk("Ny vane")
        skriv("Kaffe")
        trykk("Tell opp")
        rule.onAllNodes(isToggleable()).onFirst().performScrollTo().performClick() // «Har et mål» av
        rule.waitForIdle()
        trykk("Lagre")

        val v = data().vaner.single { it.navn == "Kaffe" }
        assertTrue("Vanen skal være uten mål", v.utenMaal)
        assertEquals(0, v.maal)
        assertEquals(Type.TELL, v.type)

        tilIDag()
        assertTrue("Raden skal vise antall med enhet, ikke «av»", finnes("0 glass"))
        assertFalse(finnes("0 av", substring = true))
        assertFalse("Uten vaner med mål skal «x av y» ikke vises", finnes("vaner i dag", substring = true))
        // Tre trykk på haken = 3 kopper
        repeat(3) { rule.onNode(hasContentDescription("Kaffe")).performClick(); rule.waitForIdle() }
        assertEquals(3, data().verdi(v.id, LocalDate.now()))
        assertTrue(finnes("3 glass"))
        assertFalse("Aldri «gjort»", data().gjort(v, LocalDate.now()))

        trykk("Statistikk")
        assertTrue("Statistikk for teller-vanen mangler", finnes("Kaffe"))
        assertTrue(finnes("snitt per dag"))
        assertTrue(finnes("glass totalt"))
    }

    @Test
    fun tellerUtenMaal_regnesIkkeMedISammendragetOgRekke() {
        val idag = LocalDate.now()
        val kaffe = Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0, enhet = "kopper")
        val vann = Vane(id = "v", navn = "Vann", type = Type.TELL, maal = 4, enhet = "glass")
        val d = Data(
            vaner = listOf(kaffe, vann),
            logg = mapOf("k" to mapOf(idag to 5, idag.minusDays(1) to 3), "v" to mapOf(idag to 4)),
        )
        assertTrue(kaffe.utenMaal); assertFalse(vann.utenMaal)
        assertFalse(d.gjort(kaffe, idag))
        assertEquals("Bare vanen med mål teller i «x av y»", 1f, d.andel(idag)!!, 0f)
        assertEquals(1, d.totaltGjort())
        assertEquals(0, d.rekke(kaffe, idag))
        assertEquals(8, d.sumAntall(kaffe, idag.minusDays(1), idag))
        assertEquals(5f, d.snittPerDag(kaffe, idag.minusDays(1), idag, idag)!!, 0f) // opprettet i dag => bare i dag (1 dag) teller
        assertEquals("2,5", desimalTekst(2.5f)); assertEquals("3", desimalTekst(3.04f))
        // Lagring og gamle data
        val lest = Lager.fraJson(Lager.tilJson(d))
        assertTrue(lest.vaner.first { it.id == "k" }.utenMaal)
        assertEquals(4, lest.vaner.first { it.id == "v" }.maal)
        // Rutine med vane uten mål teller ikke som «igjen»
        val r = Rutine(id = "r", navn = "Morgen", vaner = listOf("k"))
        assertTrue(d.copy(rutiner = listOf(r)).vanerI(r).none { d.telles(it, idag) })
    }

    @Test
    fun tellerUtenMaal_iDagMedAndreVaner_viserBareVanerMedMaalISammendraget() {
        val idag = LocalDate.now()
        val kaffe = Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0, enhet = "kopper")
        val les = Vane(id = "l", navn = "Les")
        Lager.erstatt(ctx, Data(vaner = listOf(kaffe, les), logg = mapOf("k" to mapOf(idag to 3), "l" to mapOf(idag to 1))))
        rule.setContent { VanerTema { VanerApp() } }
        tilIDag()
        rule.waitForIdle()
        assertTrue("Skal være 1 av 1 (kaffe teller ikke)", finnes("1 av 1 vaner i dag"))
        assertTrue(finnes("3 kopper"))
    }

    @Test
    fun tellerUtenMaal_detaljskjermViserAntallIKalenderen() {
        val idag = LocalDate.now()
        val kaffe = Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0, enhet = "kopper")
        Lager.erstatt(ctx, Data(vaner = listOf(kaffe), logg = mapOf("k" to mapOf(idag to 2))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        // Telte vaner ligger ikke i Min dag (startskjermen) fra 0.8.4 – de åpnes fra I dag.
        tilIDag()
        trykk("Kaffe")
        assertTrue(finnes("snitt per dag")); assertTrue(finnes("Legg til én i dag"))
        trykk("Legg til én i dag")
        assertEquals(3, data().verdi("k", idag))
        trykk("Trekk fra én")
        assertEquals(2, data().verdi("k", idag))
    }

    // ---------- Varsel når en ny versjon er klar (Tor 06.12.2026) ----------

    private fun varsler() = shadowOf(ctx.getSystemService(NotificationManager::class.java)).allNotifications

    @Test
    fun nyVersjon_girEttVarselPerVersjon() {
        shadowOf(ctx as Application).grantPermissions(android.Manifest.permission.POST_NOTIFICATIONS)
        ctx.getSharedPreferences("oppdatering", Context.MODE_PRIVATE).edit().remove("varslet_versjon").commit()

        assertFalse("Varslet uten at noen versjon er klar", Oppdatering.skalVarsleNyVersjon(ctx, null))
        assertTrue("Varslet ikke om ny versjon", Oppdatering.skalVarsleNyVersjon(ctx, 30))
        SvarSjekk.visVersjonsvarsel(ctx)
        val v = varsler().single()
        assertEquals("Ny versjon av Vaner er klar", v.extras.getString(android.app.Notification.EXTRA_TITLE))
        // Sier aldri hva som er nytt (Tor 03.12.2026) – bare at den er klar.
        assertEquals("Trykk for å hente oppdateringen.", v.extras.getCharSequence(android.app.Notification.EXTRA_TEXT).toString())
        assertTrue("Trykk på varselet gjør ingenting", v.contentIntent != null)

        assertFalse("Samme versjon ble varslet to ganger", Oppdatering.skalVarsleNyVersjon(ctx, 30))
        assertTrue("Neste versjon ble ikke varslet", Oppdatering.skalVarsleNyVersjon(ctx, 31))
    }

    @Test
    fun bakgrunnssjekken_krasjerIkke() {
        // Kjører den ekte bakgrunnsjobben. Uten Play (som i testen) skal den bare gå videre uten varsel og uten å henge.
        val jobb = TestListenableWorkerBuilder<SvarSjekk>(ctx).build()
        val resultat = runBlocking { jobb.doWork() }
        assertEquals(ListenableWorker.Result.success(), resultat)
    }

    @Test
    fun appen_spoerOmVarslerVedOppstart() {
        ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE).edit().clear().commit()
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue(
            "Appen ba ikke om lov til å sende varsler",
            ctx.getSharedPreferences("varsler", Context.MODE_PRIVATE).getBoolean("spurt", false),
        )
    }

    // ---------- Fargetema (09.12.2026) ----------

    @Test
    fun creepyCute_skogOgFlaggermusLiggerBakInnholdet() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        Lager.erstatt(ctx, Data())
        Fargetema.sett(ctx, Tema.CREEPY_CUTE)
        var bakgrunn: androidx.compose.ui.graphics.Color? = null
        rule.setContent { VanerTema { bakgrunn = androidx.compose.material3.MaterialTheme.colorScheme.background; VanerApp() } }
        rule.waitForIdle()
        // Gjennomsiktig temabakgrunn: skogen, månen og flaggermusene tegnes bak innholdet, ikke oppå teksten.
        assertEquals(androidx.compose.ui.graphics.Color.Transparent, bakgrunn)
        assertTrue("Appen skal virke med temaet", finnes("Innstillinger"))
        Fargetema.sett(ctx, Tema.GROENN)
    }

    @Test
    fun fargetema_kanVelgesIInnstillingerOgHuskes() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().commit()
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertEquals("Grønn skal være standard", Tema.GROENN, Fargetema.valgt.value)

        trykk("Innstillinger")
        rule.onNodeWithText("Fargetema").performScrollTo()
        for (t in Tema.entries) assertTrue("Mangler tema ${t.tekst}", finnes(t.tekst))

        rule.onNodeWithText("Mørk lilla").performScrollTo()
        trykk("Mørk lilla")
        assertEquals(Tema.LILLA, Fargetema.valgt.value)
        assertEquals("LILLA", ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("tema", null))

        rule.onNodeWithText("Halloween").performScrollTo()
        trykk("Halloween")
        assertEquals(Tema.HALLOWEEN, Fargetema.valgt.value)
        // Appen virker som før med temaet på (faner og Innstillinger er der fortsatt).
        tilIDag()
        assertTrue(finnes("I dag"))

        // Creepy-cute: kan velges, huskes og appen virker med skog-bakgrunnen på.
        trykk("Innstillinger")
        rule.onNodeWithText("Creepy-cute").performScrollTo()
        trykk("Creepy-cute")
        assertEquals(Tema.CREEPY_CUTE, Fargetema.valgt.value)
        assertEquals("CREEPY_CUTE", ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).getString("tema", null))
        tilIDag()
        assertTrue(finnes("I dag"))
        assertEquals(Tema.CREEPY_CUTE, run { Fargetema.sett(ctx, Tema.GROENN); ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().putString("tema", "CREEPY_CUTE").commit(); Fargetema.last(ctx) })

        // Etter omstart (ny komposisjon) leses valget inn igjen.
        Fargetema.sett(ctx, Tema.GROENN)
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().putString("tema", "KAWAII").commit()
        assertEquals(Tema.KAWAII, Fargetema.last(ctx))
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().putString("tema", "ukjent").commit()
        assertEquals("Ukjent verdi skal gi Grønn", Tema.GROENN, Fargetema.last(ctx))
    }

    // ---------- Rapporter og flamme/stjerne (12.12.2026) ----------

    private fun rekkeData(): Data {
        val i = LocalDate.now()
        val stretch = Vane(navn = "Stretch", opprettet = i.minusDays(20))
        val les = Vane(navn = "Les", opprettet = i.minusDays(20))
        val medi = Vane(navn = "Meditér", opprettet = i.minusDays(20))
        return Data(
            vaner = listOf(stretch, les, medi),
            logg = mapOf(
                stretch.id to (0..15).associate { i.minusDays(it.toLong()) to 1 },
                les.id to (0..6).associate { i.minusDays(it.toLong()) to 1 },
                medi.id to mapOf(i.minusDays(10) to 1, i.minusDays(11) to 1),
            ),
        )
    }

    @Test
    fun rekkeMerke_regler() {
        assertEquals("", rekkeMerke(0)); assertEquals("", rekkeMerke(5))
        assertEquals("🔥", rekkeMerke(6)); assertEquals("🔥", rekkeMerke(14))
        assertEquals("⭐", rekkeMerke(15))
    }

    @Test
    fun appenAapnerPaaMinDag_ogMinDagErFoerstIFanelinjen() {
        Lager.erstatt(ctx, tre())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Min dag skal være startskjermen", finnes("Formiddag", substring = true))
        assertTrue("Min dag skal stå først", Fane.entries.first() == Fane.MINDAG)
        assertTrue(Fane.entries.map { it.tekst } == listOf("Min dag", "I dag", "Oppgaver", "Vaner", "Statistikk", "Innstillinger"))
        tilIDag()
        assertTrue("I dag skal kunne åpnes", finnes("vaner i dag", substring = true))
    }

    @Test
    fun appenAapnerPaaMinDag_ogMinDagErFoerstIFanelinjen_tomtilstand() {
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Min dag skal være startskjermen uten data", finnes("Min dag"))
    }

    @Test
    fun flammeOgStjerne_visesPaaIDagOgIVaner() {
        Lager.erstatt(ctx, rekkeData())
        rule.setContent { VanerTema { VanerApp() } }
        tilIDag()
        rule.waitForIdle()
        assertTrue("Stjerne mangler på I dag", finnes("Stretch ⭐"))
        assertTrue("Flamme mangler på I dag", finnes("Les 🔥"))
        assertTrue("Meditér skal ikke ha merke", finnes("Meditér") && !finnes("Meditér 🔥") && !finnes("Meditér ⭐"))
        trykk("Vaner")
        assertTrue("Stjerne mangler i Vaner", finnes("Stretch ⭐"))
        assertTrue("Flamme mangler i Vaner", finnes("Les 🔥"))
    }

    @Test
    fun rapport_visesIStatistikk_medFullPottLengsteRekkeOgForsomte() {
        Lager.erstatt(ctx, rekkeData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Statistikk")
        assertTrue(finnes("Rapport for uka"))
        assertTrue(finnes("Full pott:", substring = true))
        assertTrue("Lengste rekke på Stretch mangler", finnes("lengste rekke 16 dager", substring = true))
        assertTrue("Forsømte vaner mangler", finnes("Forsømt uka"))
        trykk("Måned")
        assertTrue(finnes("Rapport for måneden"))
        trykk("År")
        assertTrue(finnes("Rapport for året"))
    }

    @Test
    fun rapport_regnerRiktig() {
        val i = LocalDate.now()
        val d = rekkeData()
        val r = d.rapport(i.minusDays(6), i, i)
        val stretch = r.vaner.single { it.vane.navn == "Stretch" }
        assertEquals(7, stretch.gjortDager)
        assertEquals(16, stretch.besteRekke)
        assertEquals(7, r.vaner.single { it.vane.navn == "Les" }.gjortDager)
        assertEquals(0, r.vaner.single { it.vane.navn == "Meditér" }.gjortDager)
        assertEquals(listOf("Meditér"), r.forsomte.map { it.vane.navn })
        assertEquals(0, r.fullPott) // Meditér er ikke gjort noen av dagene
        assertEquals(7, r.dager)
        // Tom konto: ingen krasj
        val tom = Data().rapport(i.minusDays(6), i, i)
        assertEquals(0, tom.dager); assertTrue(tom.forsomte.isEmpty())
    }

    // ---------- Oppgaver og Min dag (12.12.2026) ----------

    private fun trykkBeskrivelse(tekst: String) {
        rule.onNode(hasContentDescription(tekst)).performClick()
        rule.waitForIdle()
    }

    @Test
    fun oppgave_lagesFraAppstart_kryssesAvMedFaktiskTid_ogLagres() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        trykk("Oppgaver")
        assertTrue("Tomtilstand mangler", finnes("Ingen oppgaver ennå"))
        trykk("Ny oppgave")
        skriv("Vaske bilen")
        rule.onAllNodes(hasSetTextAction())[1].performTextInput("30")
        rule.waitForIdle()
        rule.onAllNodesWithText("Høy", useUnmergedTree = true).onFirst().performClick()
        rule.onAllNodesWithText("I morgen", useUnmergedTree = true).onLast().performClick() // planlagt dag
        rule.waitForIdle()
        trykk("Lagre")

        val o = data().oppgaver.single()
        assertEquals("Vaske bilen", o.tittel)
        assertEquals(30, o.estimat)
        assertEquals(2, o.viktighet)
        assertEquals(LocalDate.now().plusDays(1), o.planlagt)
        assertEquals(null, o.frist)
        assertTrue("Oppgaven vises ikke i listen", finnes("Vaske bilen"))

        // Krysser av: appen spør om faktisk tid, med estimatet ferdig utfylt.
        trykkBeskrivelse("Kryss av Vaske bilen")
        assertTrue("Spørsmålet om faktisk tid mangler", finnes("Hvor lang tid tok den?"))
        assertTrue("Estimatet skal stå ferdig utfylt", finnes("30 min"))
        repeat(3) { trykkBeskrivelse("Mer tid") }
        assertTrue(finnes("45 min"))
        trykk("Lagre tiden")
        val gjort = data().oppgaver.single()
        assertTrue(gjort.gjort); assertEquals(45, gjort.faktisk)
        assertTrue("Ferdige-seksjonen mangler", finnes("Ferdige"))

        // Det som er lagret overlever omstart.
        val lest = Lager.fraJson(Lager.tilJson(data())).oppgaver.single()
        assertEquals(gjort, lest)

        // Ferdige er sammenfoldet som standard: oppgaven er skjult til hun åpner seksjonen.
        assertFalse("Ferdig oppgave skal være skjult", finnes("Vaske bilen"))
        trykk("Ferdige")
        assertTrue(finnes("Vaske bilen"))

        // Fjerner avkryssingen: faktisk tid nullstilles.
        trykkBeskrivelse("Vaske bilen, gjort")
        assertFalse(data().oppgaver.single().gjort); assertEquals(null, data().oppgaver.single().faktisk)
    }

    @Test
    fun ferdigeOppgaver_foldesSammenSomStandard_ogValgetHuskes_iOppgaverOgMinDag() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(oppgaver = listOf(
            Oppgave(id = "a", tittel = "Åpen sak", estimat = 10, planlagt = i),
            Oppgave(id = "b", tittel = "Ferdig sak", estimat = 10, planlagt = i, gjort = true, faktisk = 10),
        )))
        Innstillinger.settFerdigeApne(ctx, false)
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()

        // Min dag (startskjerm): ferdig oppgave skjult, overskriften «Ferdige» finnes.
        assertTrue(finnes("Åpen sak")); assertTrue(finnes("Ferdige"))
        assertFalse("Ferdig oppgave skal være skjult i Min dag", finnes("Ferdig sak"))
        trykk("Ferdige")
        // Med blokken Natt ligger raden under skjermkanten i den lille testskjermen: bla ned til den.
        rule.onAllNodes(hasScrollAction()).onFirst().performScrollToNode(hasText("Ferdig sak"))
        rule.waitForIdle()
        assertTrue(finnes("Ferdig sak"))
        assertTrue("Valget skal lagres", Innstillinger.ferdigeApne(ctx))
        trykk("Ferdige")
        assertFalse(finnes("Ferdig sak"))
        assertFalse(Innstillinger.ferdigeApne(ctx))

        // Oppgaver-fanen: samme oppførsel.
        trykk("Oppgaver")
        assertTrue(finnes("Åpen sak")); assertFalse(finnes("Ferdig sak"))
        trykk("Ferdige")
        assertTrue(finnes("Ferdig sak"))
        assertTrue(Innstillinger.ferdigeApne(ctx))
        Innstillinger.settFerdigeApne(ctx, false)
    }

    @Test
    fun oppgave_hoppeOverTidsspoersmaal_redigeresOgSlettes() {
        Lager.erstatt(ctx, Data(oppgaver = listOf(Oppgave(id = "o1", tittel = "Ring banken", estimat = 15))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        trykkBeskrivelse("Kryss av Ring banken")
        trykk("Hopp over")
        assertTrue(data().oppgaver.single().gjort); assertEquals(null, data().oppgaver.single().faktisk)

        trykk("Ferdige") // ferdige er sammenfoldet som standard
        trykk("Ring banken") // åpner redigering
        assertTrue(finnes("Rediger oppgave"))
        rule.onAllNodes(hasSetTextAction()).onFirst().performTextReplacement("Ring banken om lånet")
        rule.waitForIdle()
        trykk("Lagre")
        assertEquals("Ring banken om lånet", data().oppgaver.single().tittel)
        assertTrue("Redigering skal ikke miste avkryssingen", data().oppgaver.single().gjort)

        trykk("Ring banken om lånet")
        trykk("Slett oppgaven")
        assertTrue(data().oppgaver.isEmpty())
        assertTrue(finnes("Ingen oppgaver ennå"))
    }

    @Test
    fun oppgave_foreslaarEstimatFraLignendeAvkryssedeOppgaver() {
        val gamle = listOf(
            Oppgave(id = "a", tittel = "Vaske bilen", estimat = 20, gjort = true, faktisk = 40),
            Oppgave(id = "b", tittel = "Vaske bilen igjen", estimat = 20, gjort = true, faktisk = 20),
            Oppgave(id = "c", tittel = "Handle mat", estimat = 10, gjort = true, faktisk = 90),
            Oppgave(id = "d", tittel = "Vaske bilen nå", estimat = 5, gjort = false, faktisk = null),
        )
        assertEquals(Pair(30, 2), foreslaaEstimat(gamle, "Vaske bilen"))
        assertEquals(null, foreslaaEstimat(gamle, "Male stua"))
        assertEquals(null, foreslaaEstimat(gamle, ""))
        assertEquals(Pair(90, 1), foreslaaEstimat(gamle, "handle MAT"))

        Lager.erstatt(ctx, Data(oppgaver = gamle))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        trykk("Ny oppgave")
        skriv("Vaske bilen")
        assertTrue("Forslaget mangler", finnes("Forslag: 30 min", substring = true))
        rule.onAllNodesWithText("Forslag: 30 min", substring = true, useUnmergedTree = true).onFirst().performClick()
        rule.waitForIdle()
        trykk("Lagre")
        assertEquals(30, data().oppgaver.first { it.tittel == "Vaske bilen" && it.id !in listOf("a") }.estimat)
    }

    private fun minDagData(): Data {
        val i = LocalDate.now()
        return Data(
            vaner = listOf(
                Vane(id = "v1", navn = "Stretch", tid = Tid.MORGEN, minutter = 10, opprettet = i.minusDays(5)),
                Vane(id = "v2", navn = "Les", tid = Tid.KVELD, minutter = 20, opprettet = i.minusDays(5)),
            ),
            oppgaver = listOf(
                Oppgave(id = "o1", tittel = "Ring banken", estimat = 15, planlagt = i),
                Oppgave(id = "o2", tittel = "Skriv brev", estimat = 25, planlagt = i.plusDays(1)),
            ),
        )
    }

    @Test
    fun minDag_viserFireBlokkerMedSummer_ogFlyttingHuskes() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        assertTrue(finnes("Morgen · frem til 09:00")); assertTrue(finnes("Formiddag · 09–12"))
        assertTrue(finnes("Ettermiddag · 12–16")); assertTrue(finnes("Kveld · 16–20")); assertTrue(finnes("Natt · 20 og utover"))
        assertTrue("Vane og oppgave mangler", finnes("Stretch") && finnes("Ring banken") && finnes("Les"))
        assertFalse("Oppgave planlagt i morgen skal ikke vises i dag", finnes("Skriv brev"))
        // Oppgaven uten blokk står øverst under «Å gjøre i dag» og telles ikke i noen blokk ennå (Elisabeth 12.12.2026).
        assertTrue("«Å gjøre i dag» mangler", finnes("Å gjøre i dag"))
        // Morgen 10, formiddag 0, ettermiddag 0, kveld 20
        assertTrue(finnes("Sum: 10 min")); assertFalse(finnes("Sum: 15 min")); assertTrue(finnes("Sum: 0 min")); assertTrue(finnes("Sum: 20 min"))

        // Flytter oppgaven til ettermiddagen og vanen «Les» til morgenen.
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Flytt til ettermiddag")
        assertEquals(Blokk.ETTERMIDDAG, data().plassering["${LocalDate.now()}:o:o1"])
        assertFalse("Oppgaven skal ikke lenger stå øverst når den ligger i en blokk", finnes("Å gjøre i dag"))
        trykkBeskrivelse("Flytt Les til en annen del av dagen")
        trykk("Flytt til morgen")
        assertEquals(Blokk.MORGEN, data().plassering["${LocalDate.now()}:v:v2"])
        assertTrue("Morgen skal nå være 30 min", finnes("Sum: 30 min"))
        assertTrue("Ettermiddag skal nå være 15 min", finnes("Sum: 15 min"))
        assertTrue("Kveld og formiddag skal være tomme", finnes("Sum: 0 min"))

        // Plasseringen gjelder bare den dagen og huskes etter lagring.
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(data().plassering, lest.plassering)
        assertEquals(Blokk.ETTERMIDDAG, lest.blokkOppgave(lest.oppgaver.first { it.id == "o1" }, LocalDate.now()))
        assertEquals(Blokk.FORMIDDAG, lest.blokkOppgave(lest.oppgaver.first { it.id == "o1" }, LocalDate.now().plusDays(1)))
        assertEquals(1, Lager.tilJson(data()).getJSONObject("plassering").length() - 1)

        // Neste dag: oppgaven som er planlagt i morgen.
        trykkBeskrivelse("Neste dag")
        assertTrue(finnes("Skriv brev")); assertFalse(finnes("Ring banken"))
        trykkBeskrivelse("Forrige dag")
        assertTrue(finnes("Ring banken"))
    }

    @Test
    fun minDag_kryssAvOppgaveHerSpoerOgsaaOmTid() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        trykkBeskrivelse("Kryss av Ring banken")
        assertTrue(finnes("Hvor lang tid tok den?"))
        trykk("Lagre tiden")
        assertEquals(15, data().oppgaver.first { it.id == "o1" }.faktisk)
    }

    @Test
    fun minDag_tomtOgFlettMellomTelefoner() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        assertTrue("Tomtilstand mangler", finnes("Ingen vaner eller oppgaver denne dagen", substring = true))

        // To telefoner: en legger til en oppgave, den andre flytter en annen. Ingenting går tapt.
        val i = LocalDate.now()
        val grunn = Data(oppgaver = listOf(Oppgave(id = "a", tittel = "A")))
        val lokal = grunn.copy(oppgaver = grunn.oppgaver + Oppgave(id = "b", tittel = "B"))
        val fjern = grunn.copy(plassering = mapOf("$i:o:a" to Blokk.KVELD))
        val flettet = Flett.flett(grunn, lokal, fjern)
        assertEquals(listOf("a", "b"), flettet.oppgaver.map { it.id })
        assertEquals(Blokk.KVELD, flettet.plassering["$i:o:a"])
    }

    @Test
    fun minDag_ferdigMinimeres_rutineFlyttesSamlet_tidspunktOgFolding() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(
            vaner = listOf(
                Vane(id = "a", navn = "Dusje", minutter = 5, opprettet = i.minusDays(5)),
                Vane(id = "b", navn = "Smøre", minutter = 5, opprettet = i.minusDays(5)),
                Vane(id = "c", navn = "Lese avis", tid = Tid.KVELD, paminnelse = LocalTime.of(13, 0), opprettet = i.minusDays(5)),
                Vane(id = "d", navn = "Bade", tid = Tid.KVELD, opprettet = i.minusDays(5)),
            ),
            rutiner = listOf(Rutine(id = "r1", navn = "Morgenrutine", tid = LocalTime.of(7, 0), vaner = listOf("a", "b"))),
            logg = mapOf("a" to mapOf(i to 1)),
        ))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        assertTrue(finnes("Morgenrutine", substring = true))
        // Ferdig vane er minimert (dempet linje med «Ferdig»), den andre ligger som vanlig rad.
        assertTrue(finnes("Ferdig")); assertTrue(finnes("Smøre"))
        // Vane med påminnelse kl. 13 havner i ettermiddagen, ikke i kvelden: kveld har bare «Bade» (0 min), ettermiddag 0 min.
        assertEquals(Blokk.ETTERMIDDAG, data().blokkVane(data().vaner.first { it.id == "c" }, i))
        assertEquals(Blokk.KVELD, data().blokkVane(data().vaner.first { it.id == "d" }, i))
        // Flytter hele rutinen til kvelden: begge vanene følger med.
        trykkBeskrivelse("Flytt Morgenrutine til en annen del av dagen")
        trykk("Flytt til kveld")
        assertEquals(Blokk.KVELD, data().plassering["$i:r:r1"])
        assertEquals(Blokk.KVELD, data().blokkVane(data().vaner.first { it.id == "a" }, i))
        assertEquals(Blokk.KVELD, data().blokkVane(data().vaner.first { it.id == "b" }, i))
        // Folder sammen Morgen-blokken: valget huskes.
        trykk("Morgen · frem til 09:00")
        assertTrue(Innstillinger.foldedeBlokker(ctx).contains("MORGEN"))
        trykk("Morgen · frem til 09:00")
        assertFalse(Innstillinger.foldedeBlokker(ctx).contains("MORGEN"))
    }

    // ---- Glemte ønsker fra 12.12.2026, bygget 15.12.2026 ----

    /** «Vaner som telles opp, som kaffe og vann, bør ikke ligge i Min dag.» */
    @Test
    fun minDag_telteVanerVisesIkke() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(vaner = listOf(
            Vane(id = "k", navn = "Kopper kaffe", type = Type.TELL, maal = 0, opprettet = i.minusDays(5)),
            Vane(id = "w", navn = "Glass vann", type = Type.TELL, maal = 8, opprettet = i.minusDays(5)),
            Vane(id = "s", navn = "Stretch", tid = Tid.MORGEN, minutter = 10, opprettet = i.minusDays(5)),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        assertTrue("Vanlig vane mangler i Min dag", finnes("Stretch"))
        assertFalse("Teller-vane uten mål skal ikke være i Min dag", finnes("Kopper kaffe"))
        assertFalse("Teller-vane med mål skal ikke være i Min dag", finnes("Glass vann"))
        // Fortsatt på I dag, der hun teller dem.
        tilIDag()
        assertTrue(finnes("Kopper kaffe")); assertTrue(finnes("Glass vann"))
    }

    /** «Oppgaver som skal gjøres i dag bør ligge helt på toppen frem til jeg flytter dem til en tidsblokk.» */
    @Test
    fun minDag_dagensOppgaverOverst_tilDeFlyttes() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        val overst = rule.onAllNodesWithText("Å gjøre i dag", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val morgen = rule.onAllNodesWithText("Morgen · frem til 09:00", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val oppgave = rule.onAllNodesWithText("Ring banken", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        assertTrue("«Å gjøre i dag» skal stå over første tidsblokk", overst < morgen)
        assertTrue("Oppgaven skal stå over første tidsblokk", oppgave < morgen)
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Flytt til kveld")
        assertEquals(Blokk.KVELD, data().plassering["${LocalDate.now()}:o:o1"])
        assertFalse(finnes("Å gjøre i dag"))
        assertTrue("Kveld skal nå ha 20 + 15 min", finnes("Sum: 35 min"))
        // Etter omstart ligger den fortsatt i kvelden.
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(Blokk.KVELD, lest.plassertOppgave(lest.oppgaver.first { it.id == "o1" }, LocalDate.now()))
    }

    /** «Jeg bør også ha muligheten til å utsette dem, enten til dagen etter eller et senere tidspunkt.» */
    @Test
    fun minDag_oppgaveKanUtsettesTilIMorgen_ogTilEnAnnenDag() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Utsett til i morgen")
        val i = LocalDate.now()
        assertEquals(i.plusDays(1), data().oppgaver.first { it.id == "o1" }.planlagt)
        assertFalse("Utsatt oppgave skal ikke vises i dag", finnes("Ring banken"))
        trykkBeskrivelse("Neste dag")
        assertTrue(finnes("Ring banken")); assertTrue(finnes("Å gjøre denne dagen"))
        // Senere dag: valget åpner en kalender.
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Utsett til en annen dag")
        assertTrue("Kalenderen for å velge dag mangler", finnes("Utsett til denne dagen"))
        trykk("Avbryt")
        // Utsettelse til en vilkårlig dag lagres og huskes (det kalenderen kaller).
        Lager.utsettOppgave(ctx, "o1", i.plusDays(1), i.plusDays(10))
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(i.plusDays(10), lest.oppgaver.first { it.id == "o1" }.planlagt)
    }

    /** «Jeg bør kunne dra vaner og oppgaver rundt i denne.» Hold inne og dra til en annen del av dagen. */
    @Test
    fun minDag_draOppgaveTilEnAnnenBlokk() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        val fra = rule.onAllNodesWithText("Ring banken", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val til = rule.onAllNodesWithText("Kveld · 16–20", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val node = rule.onAllNodesWithText("Ring banken", useUnmergedTree = true).onFirst()
        node.performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1500)
        node.performTouchInput { moveBy(Offset(0f, (til - fra) / 2f)); moveBy(Offset(0f, (til - fra) / 2f + 60f)); up() }
        rule.waitForIdle()
        assertEquals("Oppgaven skal ha blitt dratt til kvelden", Blokk.KVELD, data().plassering["${LocalDate.now()}:o:o1"])
    }

    /** «En tidsblokk til på Min dag: Natt, etter 20» (0.9.5). */
    @Test
    fun minDag_nattBlokkenEtter20_klokkeslettFlyttingOgFolding() {
        val i = LocalDate.now()
        assertEquals(Blokk.KVELD, blokkFra(LocalTime.of(19, 59)))
        assertEquals(Blokk.NATT, blokkFra(LocalTime.of(20, 0)))
        assertEquals(Blokk.NATT, blokkFra(LocalTime.of(23, 30)))
        Lager.erstatt(ctx, minDagData().copy(vaner = minDagData().vaner + Vane(id = "v3", navn = "Sovemusikk", tid = Tid.NAAR, minutter = 30, paminnelse = LocalTime.of(21, 0), opprettet = i.minusDays(5))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        assertTrue(finnes("Kveld · 16–20")); assertTrue(finnes("Natt · 20 og utover"))
        assertEquals("Vane med klokkeslett 21:00 skal ligge i natten", Blokk.NATT, data().blokkVane(data().vaner.first { it.id == "v3" }, i))
        assertTrue(finnes("Sovemusikk"))
        // Flytter en oppgave til natten via de tre prikkene, og den huskes.
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Flytt til natt")
        assertEquals(Blokk.NATT, data().plassering["$i:o:o1"])
        // Natten kan foldes sammen og vises igjen.
        trykk("Natt · 20 og utover")
        assertFalse(finnes("Sovemusikk"))
        trykk("Natt · 20 og utover")
        assertTrue(finnes("Sovemusikk"))
    }

    /** Hold inne og dra en vane til en annen del av dagen (0.8.6: testen dekket før bare oppgaver). */
    @Test
    fun minDag_draVaneTilEnAnnenBlokk() {
        Lager.erstatt(ctx, minDagData())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        val fra = rule.onAllNodesWithText("Stretch", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val til = rule.onAllNodesWithText("Kveld · 16–20", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val node = rule.onAllNodesWithText("Stretch", useUnmergedTree = true).onFirst()
        node.performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1500)
        node.performTouchInput { moveBy(Offset(0f, (til - fra) / 2f)); moveBy(Offset(0f, (til - fra) / 2f + 60f)); up() }
        rule.waitForIdle()
        assertEquals("Vanen skal ha blitt dratt til kvelden", Blokk.KVELD, data().plassering["${LocalDate.now()}:v:v1"])
    }

    /** Hold inne og dra en hel rutine til en annen del av dagen. */
    @Test
    fun minDag_draRutineTilEnAnnenBlokk() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, minDagData().copy(rutiner = listOf(Rutine(id = "r1", navn = "Morgenrutine", tid = LocalTime.of(7, 0), vaner = listOf("v1")))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        val fra = rule.onAllNodesWithText("Morgenrutine", substring = true, useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val til = rule.onAllNodesWithText("Kveld · 16–20", useUnmergedTree = true).onFirst().fetchSemanticsNode().positionInRoot.y
        val node = rule.onAllNodesWithText("Morgenrutine", substring = true, useUnmergedTree = true).onFirst()
        node.performTouchInput { down(center) }
        rule.mainClock.advanceTimeBy(1500)
        node.performTouchInput { moveBy(Offset(0f, (til - fra) / 2f)); moveBy(Offset(0f, (til - fra) / 2f + 60f)); up() }
        rule.waitForIdle()
        assertEquals("Rutinen skal ha blitt dratt til kvelden", Blokk.KVELD, data().plassering["$i:r:r1"])
    }

    /** «Telte vaner bør få en graf i rapporten, med en linje i en egen farge hver vane» (0.8.6). */
    @Test
    fun telteVaner_faarSamletGrafIStatistikk_medEnLinjePerVane() {
        val i = LocalDate.now()
        val kaffe = Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0, enhet = "kopper", opprettet = i.minusDays(10))
        val vann = Vane(id = "w", navn = "Vann", type = Type.TELL, maal = 8, enhet = "glass", opprettet = i.minusDays(10))
        val stretch = Vane(id = "s", navn = "Stretch", opprettet = i.minusDays(10))
        Lager.erstatt(ctx, Data(
            vaner = listOf(kaffe, vann, stretch),
            logg = mapOf("k" to mapOf(i to 3, i.minusDays(1) to 2), "w" to mapOf(i to 6, i.minusDays(1) to 8), "s" to mapOf(i to 1)),
        ))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Statistikk")
        val graf = rule.onAllNodes(hasContentDescription("Graf over telte vaner", substring = true), useUnmergedTree = true)
        assertTrue("Den samlede grafen mangler", graf.fetchSemanticsNodes().isNotEmpty())
        val beskrivelse = graf.onFirst().fetchSemanticsNode().config[androidx.compose.ui.semantics.SemanticsProperties.ContentDescription].joinToString()
        assertTrue("Kaffe skal ha en linje", beskrivelse.contains("Kaffe"))
        assertTrue("Vann skal ha en linje", beskrivelse.contains("Vann"))
        assertFalse("Avkrysningsvaner skal ikke være i grafen", beskrivelse.contains("Stretch"))
        assertTrue(finnes("Telte vaner over tid"))
        trykk("Måned")
        assertTrue("Grafen skal også vises for måneden", rule.onAllNodes(hasContentDescription("Graf over telte vaner", substring = true), useUnmergedTree = true).fetchSemanticsNodes().isNotEmpty())
        trykk("År")
        assertTrue("Grafen skal også vises for året", finnes("Snitt per dag, hver måned"))
    }

    @Test
    fun blokkVedY_regler() {
        val o = mapOf(Blokk.MORGEN to 100f, Blokk.FORMIDDAG to 300f, Blokk.ETTERMIDDAG to 500f, Blokk.KVELD to 700f, Blokk.NATT to 900f)
        assertEquals(null, blokkVedY(o, 50f))
        assertEquals(Blokk.MORGEN, blokkVedY(o, 150f))
        assertEquals(Blokk.ETTERMIDDAG, blokkVedY(o, 650f))
        assertEquals(Blokk.KVELD, blokkVedY(o, 800f))
        assertEquals(Blokk.NATT, blokkVedY(o, 2000f))
    }

    // ---- Feiljakt 2026-12-07-gj-b38-08: innloggingsnøklene kryptert ----

    private object TestMotor : Hemmelig.Motor {
        override fun krypter(data: ByteArray) = byteArrayOf(7) + data.map { (it.toInt() xor 0x5A).toByte() }.toByteArray()
        override fun dekrypter(data: ByteArray): ByteArray {
            require(data.isNotEmpty() && data[0] == 7.toByte())
            return data.drop(1).map { (it.toInt() xor 0x5A).toByte() }.toByteArray()
        }
    }

    @Test
    fun innlogging_gammelKlartekstOktMigreresUtenUtlogging_ogNyLagresKryptert() {
        val gammel = Hemmelig.motor
        try {
            Hemmelig.motor = TestMotor
            val p = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE)
            p.edit().putString("access", "gammel-access").putString("refresh", "gammel-refresh").commit()
            Konto.init(ctx)
            assertTrue("Hun skal fortsatt være innlogget etter migreringen", Konto.innlogget.value != null)
            assertFalse("Klartekst-access skal være borte", p.contains("access"))
            assertFalse("Klartekst-refresh skal være borte", p.contains("refresh"))
            assertTrue(p.getString("access.k", "")!!.isNotEmpty())
            assertFalse("Lagret verdi skal ikke være klartekst", p.getString("access.k", "")!!.contains("gammel-access"))
            assertEquals("gammel-access", Hemmelig.les(p, "access"))
            assertEquals("gammel-refresh", Hemmelig.les(p, "refresh"))
            // Ny nøkkel lagres kryptert.
            p.edit().apply { Hemmelig.skriv(this, "access", "ny-access") }.commit()
            assertEquals("ny-access", Hemmelig.les(p, "access"))
            assertFalse(p.contains("access"))
        } finally { Hemmelig.motor = gammel }
    }

    @Test
    fun innlogging_feilIKeystoreLoggerIkkeUt() {
        val gammel = Hemmelig.motor
        try {
            Hemmelig.motor = object : Hemmelig.Motor {
                override fun krypter(data: ByteArray): ByteArray = error("ingen keystore")
                override fun dekrypter(data: ByteArray): ByteArray = error("ingen keystore")
            }
            val p = ctx.getSharedPreferences("konto", Context.MODE_PRIVATE)
            p.edit().putString("access", "a1").putString("refresh", "r1").commit()
            Konto.init(ctx)
            assertEquals("a1", Hemmelig.les(p, "access"))
            assertEquals("r1", Hemmelig.les(p, "refresh"))
        } finally { Hemmelig.motor = gammel }
    }

    /** Varselet sier ikke alltid «Claude har svart» (Tor 15.12.2026). */
    @Test
    fun varseltype_egenTekst_nyVersjon_ellerSvar() {
        assertEquals(Varsel.Tekst("Vaner", "Hei!"), velgVarsel(listOf(Ulest("1", "oppdater", "Hei!")), false))
        assertEquals(Varsel.NyVersjon, velgVarsel(listOf(Ulest("2", "oppdater", null)), false))
        val svar = Varsel.Tekst("Claude har svart", "Trykk for å lese svaret i Vaner.")
        assertEquals(svar, velgVarsel(listOf(Ulest("3", null, null)), false))
        assertEquals(svar, velgVarsel(listOf(Ulest("4", null, " ")), false))
    }

    // ---- Feilrettinger 12.12.2026 ----

    /** Tidspunktet fra databasen («+00:00») leses riktig, så telefonen ikke erstattes ved hver åpning
     *  og en annen telefons endringer ikke skrives over uten sammenslåing. */
    @Test
    fun tidFraDatabasenLeses() {
        val a = lesTid("2026-12-12T10:00:00.123456+00:00")
        val b = lesTid("2026-12-12T10:00:00.123Z")
        assertTrue("Databasetid med +00:00 ble ikke lest", a != null)
        assertTrue(b != null && a!!.isAfter(b))
        assertEquals(null, lesTid(null)); assertEquals(null, lesTid("null")); assertEquals(null, lesTid("tull"))
    }

    /** Én ødelagt vane i fila gjør ikke at alle vanene og avkryssingene forsvinner. */
    @Test
    fun oedelagtVaneHoppesOver() {
        val j = Lager.tilJson(Data(vaner = listOf(Vane(id = "a", navn = "Drikk vann"), Vane(id = "b", navn = "Gå tur")),
            logg = mapOf("a" to mapOf(LocalDate.now() to 1))))
        j.getJSONArray("vaner").getJSONObject(1).remove("id")
        val d = Lager.fraJson(j)
        assertEquals(listOf("Drikk vann"), d.vaner.map { it.navn })
        assertEquals(1, d.verdi("a", LocalDate.now()))
    }

    /** Fila som ikke kan leses, tas vare på før noe skrives over den. */
    @Test
    fun uleseligFilTasVarePaa() {
        val f = java.io.File(ctx.filesDir, "vaner-test.json")
        f.writeText("{ikke json")
        Lager.nullstill()
        Lager.last(ctx)
        assertTrue("Kopien av den uleselige fila mangler", java.io.File(ctx.filesDir, "vaner-test.json.bad").readText() == "{ikke json")
        f.delete(); java.io.File(ctx.filesDir, "vaner-test.json.bad").delete()
    }

    /** I Min dag kan en dag som ikke har kommet ennå ikke krysses av. */
    @Test
    fun minDagKrysserIkkeAvFramITid() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(vaner = listOf(Vane(id = "a", navn = "Drikk vann", opprettet = i.minusDays(3)))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Min dag")
        rule.onNode(hasContentDescription("Neste dag")).performClick(); rule.waitForIdle()
        rule.onAllNodes(hasContentDescription("Drikk vann")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(0, data().verdi("a", i.plusDays(1)))
        rule.onNode(hasContentDescription("Forrige dag")).performClick(); rule.waitForIdle()
        rule.onAllNodes(hasContentDescription("Drikk vann")).onFirst().performClick(); rule.waitForIdle()
        assertEquals("I dag skal fortsatt kunne krysses av", 1, data().verdi("a", i))
    }

    /** Lukker hun «Hvor lang tid tok den?» uten å velge, er oppgaven likevel krysset av. */
    @Test
    fun oppgaveKryssesAvNaarTidsboksenLukkes() {
        Lager.erstatt(ctx, Data(oppgaver = listOf(Oppgave(id = "o1", tittel = "Rydde boden", opprettet = LocalDate.now()))))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        rule.onAllNodes(hasContentDescription("Kryss av Rydde boden")).onFirst().performClick(); rule.waitForIdle()
        assertTrue(finnes("Hvor lang tid tok den?"))
        androidx.test.espresso.Espresso.pressBack(); rule.waitForIdle()
        assertTrue("Oppgaven ble ikke krysset av", data().oppgaver.first().gjort)
    }

    /** Når to telefoner er slått sammen, vinner den nyeste endringen også når tiden kommer fra databasen. */
    @Test
    fun flettMedDatabasetid() {
        val i = LocalDate.now()
        val grunn = Data(vaner = listOf(Vane(id = "a", navn = "Vann")))
        val lokal = grunn.copy(logg = mapOf("a" to mapOf(i to 1)), tider = mapOf("l:a:$i" to "2026-12-12T09:00:00Z"))
        val fjern = grunn.copy(logg = mapOf("a" to mapOf(i to 2)), tider = mapOf("l:a:$i" to "2026-12-12T10:00:00.5+00:00"))
        assertEquals(2, Flett.flett(grunn, lokal, fjern).verdi("a", i))
    }

    /**
     * Live-henting mens appen er åpen (14.12.2026): kontoen hentes bare når den er lagret senere enn det
     * telefonen sist hentet eller lagret – f.eks. vann som 75 Hard har lagt inn. Lik tid gir ingen henting.
     */
    @Test
    fun liveHentingBareNaarKontoenErNyere() {
        val sist = "2026-12-14T22:00:00.123Z"
        assertTrue("Nyere i kontoen skal hentes", Sky.erNyere("2026-12-14T22:00:15.500000+00:00", sist))
        assertFalse("Lik tid skal ikke hentes", Sky.erNyere("2026-12-14T22:00:00.123+00:00", sist))
        assertTrue("Ulik tid er lagret av en annen telefon, også når klokka der går sakte", Sky.erNyere("2026-12-14T21:59:00+00:00", sist))
        assertTrue("Aldri hentet før: hent", Sky.erNyere("2026-12-14T22:00:00Z", null))
        assertFalse("Uleselig tid fra kontoen: ikke hent", Sky.erNyere("null", sist))
        // Uten innlogging gjør sjekken ingenting (ingen nett, ingen krasj).
        runBlocking { Sky.sjekkEndringer(ApplicationProvider.getApplicationContext()) }
    }

    // ---------- Belønning: daglige poeng og langtidspoeng (Elisabeth 15.12.2026) ----------

    private fun kryssVane(navn: String) {
        rule.onAllNodes(hasContentDescription(navn)).onFirst().performClick(); rule.waitForIdle()
    }

    /** Krav 1: vane gjort på dagen gir 1 poeng i begge typer, og tidlig (før påminnelsen) gir ikke ekstra. Haken fjernes: poengene trekkes tilbake. */
    @Test
    fun poeng_vaneGjortOgTidlig_ogAngre() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(vaner = listOf(
            Vane(id = "a", navn = "Vann", opprettet = i),
            Vane(id = "b", navn = "Tøying", opprettet = i, paminnelse = LocalTime.of(23, 59, 59)),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        tilIDag()
        assertTrue(finnes("⭐ 0 daglige poeng i dag")); assertTrue(finnes("0 langtidspoeng"))
        kryssVane("Vann")
        assertEquals(1, data().poeng["v:a:$i"]?.p)
        assertEquals(1, data().dagPoeng(i)); assertEquals(1, data().langPoeng())
        assertTrue(finnes("⭐ 1 daglige poeng i dag"))
        kryssVane("Tøying")
        assertEquals("tidlig gir ikke ekstra", 1, data().poeng["v:b:$i"]?.p)
        assertEquals(2, data().dagPoeng(i)); assertEquals(2, data().langPoeng())
        assertTrue(finnes("⭐ 2 daglige poeng i dag")); assertTrue(finnes("2 langtidspoeng"))
        kryssVane("Vann, gjort")
        assertEquals(null, data().poeng["v:a:$i"])
        assertEquals(1, data().dagPoeng(i)); assertEquals(1, data().langPoeng())
        // Samme avkryssing igjen gir ikke ekstra poeng.
        kryssVane("Vann"); kryssVane("Vann, gjort"); kryssVane("Vann")
        assertEquals(2, data().langPoeng())
    }

    /** Krav 2: bonus ved milepæl i rekka (7 dager) og når hun endelig gjør noe hun ikke har gjort på over en uke. */
    @Test
    fun poeng_rekkeMilepaelOgEndeligIgjen() {
        val i = LocalDate.now()
        val gaar = (1..6).associate { i.minusDays(it.toLong()) to 1 }
        Lager.erstatt(ctx, Data(
            vaner = listOf(
                Vane(id = "r", navn = "Lese", opprettet = i.minusDays(6)),
                Vane(id = "g", navn = "Gå tur", opprettet = i.minusDays(30)),
            ),
            logg = mapOf("r" to gaar, "g" to mapOf(i.minusDays(20) to 1)),
        ))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        kryssVane("Lese")
        assertEquals("1 + 2 for 7 dager på rad", 3, data().poeng["v:r:$i"]?.p)
        kryssVane("Gå tur")
        assertEquals("1 + 3 for endelig igjen", 4, data().poeng["v:g:$i"]?.p)
        assertEquals(7, data().langPoeng())
        // Rutinebonus: hele rutinen gjort gir ekstra.
    }

    /** Krav 3: alle typer gir poeng: oppgave i tide + tidlig, og rutine gir bonus når hele er gjort. */
    @Test
    fun poeng_oppgaveOgRutine() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(
            oppgaver = listOf(
                Oppgave(id = "o1", tittel = "Ringe tannlegen", planlagt = i, frist = i.plusDays(3), opprettet = i),
                Oppgave(id = "o2", tittel = "Gammel sak", frist = i.minusDays(10), opprettet = i.minusDays(20)),
                Oppgave(id = "o3", tittel = "Litt sen sak", frist = i.minusDays(2), opprettet = i.minusDays(5)),
            ),
            vaner = listOf(Vane(id = "a", navn = "Frokost", opprettet = i), Vane(id = "b", navn = "Dusje", opprettet = i)),
            rutiner = listOf(Rutine(id = "r1", navn = "Morgenrutine", tid = LocalTime.of(0, 0), vaner = listOf("a", "b"))),
        ))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        for (t in listOf("Ringe tannlegen", "Gammel sak", "Litt sen sak")) {
            rule.onAllNodes(hasContentDescription("Kryss av $t")).onFirst().performClick(); rule.waitForIdle()
            androidx.test.espresso.Espresso.pressBack(); rule.waitForIdle()
        }
        assertEquals("i tide + tidlig", 2, data().poeng["o:o1"]?.p)
        assertEquals("over en uke forsinket: 1 + «endelig»-bonusen", 1 + PoengRegler.IGJEN_BONUS, data().poeng["o:o2"]?.p)
        assertEquals("litt forsinket gir likevel 1 poeng (oppgaver gir alltid poeng)", 1, data().poeng["o:o3"]?.p)
        // Fjerner hun haken, trekkes poengene tilbake (Ferdige er sammenfoldet som standard).
        trykk("Ferdige")
        rule.onAllNodes(hasContentDescription("Ringe tannlegen, gjort")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(null, data().poeng["o:o1"])
        trykk("Min dag")
        kryssVane("Frokost"); kryssVane("Dusje")
        assertEquals(1, data().poeng["v:a:$i"]?.p); assertEquals(1, data().poeng["v:b:$i"]?.p)
        assertEquals(PoengRegler.RUTINE_BONUS, data().poeng["r:r1:$i"]?.p)
        assertEquals(1 + PoengRegler.IGJEN_BONUS + 1 + 2 + PoengRegler.RUTINE_BONUS, data().langPoeng())
    }

    /** Etterbetaling: en oppgave som ble krysset av uten poeng får poeng neste gang noe endres. */
    @Test
    fun poeng_oppgaveUtenPoengEtterbetales() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(oppgaver = listOf(
            Oppgave(id = "g1", tittel = "Ferdig testsak", frist = i.minusDays(3), opprettet = i.minusDays(8), gjort = true),
            Oppgave(id = "g2", tittel = "Ny sak", planlagt = i, opprettet = i),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        rule.onAllNodes(hasContentDescription("Kryss av Ny sak")).onFirst().performClick(); rule.waitForIdle()
        androidx.test.espresso.Espresso.pressBack(); rule.waitForIdle()
        assertEquals("ferdig oppgave uten poeng får poeng", 1, data().poeng["o:g1"]?.p)
        assertEquals(1, data().poeng["o:g2"]?.p)
    }

    /** Krav 4: hun lager belønninger selv med pris og type, bruker dem, og daglige poeng nullstilles hver dag mens langtidspoeng blir. */
    @Test
    fun belonninger_lagesPrisesOgBrukes() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(poeng = mapOf(
            "v:x:$i" to Poeng(i, 6, "gjort i dag", "Vann"),
            "v:x:${i.minusDays(1)}" to Poeng(i.minusDays(1), 10, "gjort i dag", "Vann"),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Daglige poeng nullstilles: bare dagens 6 teller", finnes("⭐ 6 daglige poeng i dag"))
        assertTrue("Langtidspoeng beholdes", finnes("16 langtidspoeng"))
        trykk("Belønninger ›")
        assertTrue(finnes("Ingen belønninger ennå", substring = true))
        // Ny belønning: Testpremie, 5 daglige poeng.
        trykk("Ny belønning")
        rule.onAllNodes(hasSetTextAction())[0].performTextInput("Testpremie"); rule.onAllNodes(hasSetTextAction())[1].performTextInput("5"); rule.waitForIdle()
        trykk("Lagre")
        assertEquals(listOf(Belonning(data().belonninger[0].id, "Testpremie", 5, PoengType.DAG)), data().belonninger)
        assertTrue("Testpremie med egen pris vises i lista", finnes("Testpremie", substring = true))
        // Ny belønning: Storpremie, 12 langtidspoeng.
        trykk("Ny belønning")
        rule.onAllNodes(hasSetTextAction())[0].performTextInput("Storpremie"); rule.onAllNodes(hasSetTextAction())[1].performTextInput("12"); rule.waitForIdle()
        // Treff 0 er saldokortet, 1 er valget i skjemaet (overskriftene for seksjonene kommer etter skjemaet).
        rule.onAllNodesWithText("Langtidspoeng", useUnmergedTree = true)[1].performClick(); rule.waitForIdle()
        trykk("Lagre")
        assertEquals(PoengType.LANG, data().belonninger[1].type); assertEquals(12, data().belonninger[1].pris)
        // Bruk Testpremie: 6 - 5 = 1 daglig poeng igjen. En ny gang er det ikke nok.
        rule.onAllNodes(hasContentDescription("Bruk Testpremie")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(1, data().dagPoeng(i)); assertEquals(16, data().langPoeng()); assertEquals(1, data().brukt.size)
        rule.onAllNodes(hasContentDescription("Bruk Testpremie")).onFirst().assertIsNotEnabled()
        // Bruk Storpremie: 16 - 12 = 4 langtidspoeng, daglige uendret.
        rule.onAllNodes(hasContentDescription("Bruk Storpremie")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(4, data().langPoeng()); assertEquals(1, data().dagPoeng(i))
        // Angre gir poengene tilbake. «Brukt» ligger nederst i lista; hun folder seksjonene sammen for å nå den.
        rule.onAllNodes(hasClickLabel("Skjul Daglige poeng")).onFirst().performClick(); rule.waitForIdle()
        rule.onAllNodes(hasClickLabel("Skjul Langtidspoeng")).onFirst().performClick(); rule.waitForIdle()
        rule.onAllNodes(hasContentDescription("Angre Storpremie")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(16, data().langPoeng())
        // Lagret og lest inn igjen, og flettet mellom telefoner.
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(data().belonninger, lest.belonninger); assertEquals(data().brukt, lest.brukt); assertEquals(data().poeng, lest.poeng)
        val fjern = lest.copy(poeng = lest.poeng + ("o:z" to Poeng(i, 2, "gjort i tide", "Z")))
        assertEquals(18, Flett.flett(lest, lest, fjern).langPoeng() + data().brukt.sumOf { it.pris }.let { if (lest.brukt.any { b -> b.type == PoengType.LANG }) 0 else 0 })
        // Neste dag er de daglige poengene borte.
        assertEquals(0, data().dagPoeng(i.plusDays(1)))
    }

    /** Poenggjeld: langtidspoeng kan brukes på forhånd, saldoen kan bli negativ men aldri under −100, og nye poeng nedbetaler gjelden. */
    @Test
    fun belonninger_poenggjeldOpptilHundre_ogNedbetaling() {
        Innstillinger.settFoldedeBelonninger(ctx, emptySet())
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(
            poeng = mapOf("v:x:$i" to Poeng(i, 10, "gjort i dag", "Testvane")),
            belonninger = listOf(
                Belonning("a", "Testpremie A", 50, PoengType.LANG),
                Belonning("b", "Testpremie B", 70, PoengType.LANG),
                Belonning("c", "Testpremie C", 20, PoengType.DAG),
            ),
        ))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Belønninger ›")
        // A: 10 − 50 = −40 (på forhånd), vises tydelig både på kortet og i saldokortet.
        rule.onAllNodes(hasContentDescription("Bruk Testpremie A")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(-40, data().langPoeng()); assertEquals(1, data().brukt.size)
        assertTrue("Negativ saldo vises", finnes("−40", substring = true))
        // B: −40 − 70 = −110 er under grensen: avvises med melding, ingenting trekkes.
        rule.onAllNodes(hasContentDescription("Bruk Testpremie B")).onFirst().performClick(); rule.waitForIdle()
        assertEquals(-40, data().langPoeng()); assertEquals(1, data().brukt.size)
        assertTrue("Melding om grensen", finnes("Grensen for poenggjeld er nådd", substring = true))
        // Daglige poeng er uendret: 20 koster mer enn de 10 hun har i dag, og knappen er av.
        rule.onAllNodes(hasContentDescription("Bruk Testpremie C")).onFirst().assertIsNotEnabled()
        assertEquals(10, data().dagPoeng(i))
        // Nye poeng nedbetaler gjelden først.
        Lager.erstatt(ctx, data().copy(poeng = data().poeng + ("o:n" to Poeng(i, 15, "gjort i tide", "Testsak"))))
        assertEquals(-25, data().langPoeng())
        // Nøyaktig −100 er lov; ett poeng til er det ikke.
        val d = Data(belonninger = listOf(Belonning("x", "X", 100, PoengType.LANG), Belonning("y", "Y", 1, PoengType.LANG)))
        assertTrue(d.kanBruke(d.belonninger[0], i)); assertTrue(!d.copy(brukt = listOf(Bruk(dato = i, navn = "X", pris = 100, type = PoengType.LANG))).kanBruke(d.belonninger[1], i))
        // Lagres og leses inn igjen med negativ saldo.
        assertEquals(data().langPoeng(), Lager.fraJson(Lager.tilJson(data())).langPoeng())
    }

    /** Poenggjeld: negativ langtidssaldo vises som minustall øverst i Min dag (startskjermen). */
    @Test
    fun minDag_viserNegativLangtidssaldoSomMinustall() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(
            poeng = mapOf("v:x:$i" to Poeng(i, 10, "gjort i dag", "Testvane")),
            belonninger = listOf(Belonning("a", "Testpremie A", 50, PoengType.LANG)),
            brukt = listOf(Bruk(dato = i, navn = "Testpremie A", pris = 50, type = PoengType.LANG)),
        ))
        assertEquals(-40, data().langPoeng())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Min dag er startskjermen", finnes("Min dag", substring = true))
        assertTrue("Minussaldo øverst i Min dag", finnes("−40 langtidspoeng (poenggjeld)", substring = true))
    }

    /** Krav 1: belønningene i to sammenfoldbare seksjoner (huskes). Krav 2: sortering alfabetisk eller etter pris (huskes). */
    @Test
    fun belonninger_toSeksjonerSomFoldes_ogSorteringAlfabetiskEllerPris() {
        Innstillinger.settBelonningerSorterPris(ctx, false); Innstillinger.settFoldedeBelonninger(ctx, emptySet())
        Lager.erstatt(ctx, Data(belonninger = listOf(
            Belonning("1", "Å-premie", 2, PoengType.DAG),
            Belonning("2", "Bok", 30, PoengType.LANG),
            Belonning("3", "B-premie", 9, PoengType.DAG),
            Belonning("4", "A-premie", 40, PoengType.LANG),
            Belonning("5", "D-premie", 20, PoengType.LANG),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Belønninger ›")
        fun y(navn: String) = rule.onAllNodesWithText(navn, substring = true, useUnmergedTree = true).onFirst().fetchSemanticsNode().boundsInRoot.top
        // Alfabetisk er standard, i begge seksjoner.
        assertTrue(y("B-premie") < y("Å-premie"))
        assertTrue(y("A-premie") < y("Bok") && y("Bok") < y("D-premie"))
        // Seksjonene står i rekkefølgen daglige, så langtidspoeng.
        assertTrue(y("Å-premie") < y("A-premie"))
        // Etter pris: billigst først.
        trykk("Etter pris")
        assertTrue(Innstillinger.belonningerSorterPris(ctx))
        assertTrue(y("Å-premie") < y("B-premie"))
        assertTrue(y("D-premie") < y("Bok") && y("Bok") < y("A-premie"))
        trykk("Alfabetisk")
        assertFalse(Innstillinger.belonningerSorterPris(ctx))
        // Fold sammen Daglige poeng: de forsvinner, langtidspoeng blir.
        rule.onAllNodes(hasClickLabel("Skjul Daglige poeng")).onFirst().performClick(); rule.waitForIdle()
        assertFalse(finnes("B-premie", substring = true)); assertTrue(finnes("Bok", substring = true))
        assertEquals(setOf("DAG"), Innstillinger.foldedeBelonninger(ctx))
        // Fold ut igjen, og fold langtidspoeng.
        rule.onAllNodes(hasClickLabel("Vis Daglige poeng")).onFirst().performClick(); rule.waitForIdle()
        rule.onAllNodes(hasClickLabel("Skjul Langtidspoeng")).onFirst().performClick(); rule.waitForIdle()
        assertTrue(finnes("B-premie", substring = true)); assertFalse(finnes("Bok", substring = true))
        assertEquals(setOf("LANG"), Innstillinger.foldedeBelonninger(ctx))
        // Belønningene er urørt av folding og sortering.
        assertEquals(5, data().belonninger.size)
    }

    // ---------- Underoppgaver med poeng (19.12.2026) ----------

    private fun leggTilSteg(tekst: String) {
        rule.onAllNodes(hasSetTextAction())[2].performScrollTo().performTextInput(tekst)
        rule.waitForIdle()
        rule.onAllNodesWithText("Legg til", useUnmergedTree = true).onFirst().performScrollTo().performClick()
        rule.waitForIdle()
    }

    @Test
    fun underoppgaver_lagesFraAppstart_gisPoengForHverTredje_ogLagres() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        trykk("Ny oppgave")
        skriv("Flytte")
        assertFalse("Poengvalg skal ikke vises før det finnes underoppgaver", finnes("Hver 3."))
        listOf("Pakke bøker", "Pakke kjøkken", "Leie bil", "Male vegger").forEach { leggTilSteg(it) }
        assertTrue(finnes("Pakke kjøkken"))
        rule.onAllNodesWithText("Hver 3.", useUnmergedTree = true).onFirst().performScrollTo().performClick()
        rule.waitForIdle()
        trykk("Lagre")

        val o = data().oppgaver.single()
        assertEquals(listOf("Pakke bøker", "Pakke kjøkken", "Leie bil", "Male vegger"), o.delsteg.map { it.tittel })
        assertEquals(3, o.delPoeng)
        assertEquals("Ingen poeng før tre er gjort", 0, data().poeng.size)
        assertTrue("Fremdrift mangler", finnes("0 av 4 underoppgaver", substring = true))

        // To gjort: fortsatt ingen poeng. Den tredje gir tre poeng, ett per underoppgave.
        trykkBeskrivelse("Underoppgave Pakke bøker")
        trykkBeskrivelse("Underoppgave Pakke kjøkken")
        assertEquals(2, data().oppgaver.single().delGjort); assertEquals(0, data().poeng.size)
        assertTrue(finnes("2 av 4 underoppgaver", substring = true))
        trykkBeskrivelse("Underoppgave Leie bil")
        assertEquals(3, data().poeng.values.sumOf { it.p })
        assertEquals(1, data().poeng.keys.count { it.startsWith("s:${o.id}:") })

        // Fjernes en avkryssing, trekkes poenget tilbake.
        trykkBeskrivelse("Underoppgave Leie bil, gjort")
        assertEquals(0, data().poeng.size)
        trykkBeskrivelse("Underoppgave Leie bil")
        assertEquals(1, data().poeng.size)

        // Overlever omstart (lagring og innlesing).
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(data().oppgaver.single(), lest.oppgaver.single())
        assertEquals(data().poeng, lest.poeng)
    }

    @Test
    fun underoppgaver_nyOppgaveGirPoengUtenValg_ogRestenNaarOppgavenErFerdig() {
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        trykk("Ny oppgave")
        skriv("Flytte")
        listOf("Pakke bøker", "Pakke kjøkken", "Leie bil", "Male vegger").forEach { leggTilSteg(it) }
        trykk("Lagre")
        val id = data().oppgaver.single().id
        assertEquals("Nye oppgaver med underoppgaver skal gi poeng uten at hun velger det", 3, data().oppgaver.single().delPoeng)
        listOf("Pakke bøker", "Pakke kjøkken", "Leie bil", "Male vegger").forEach { trykkBeskrivelse("Underoppgave $it") }
        assertEquals("Den fjerde venter til oppgaven er ferdig", 3, data().poeng.values.sumOf { it.p })
        trykkBeskrivelse("Kryss av Flytte")
        trykk("Hopp over")
        val under = data().poeng.filterKeys { it.startsWith("s:$id:") }
        assertEquals("Fire underoppgaver gir fire poeng når oppgaven er ferdig", 4, under.values.sumOf { it.p })
        assertTrue("Selve oppgaven gir poeng i tillegg", (data().poeng["o:$id"]?.p ?: 0) >= 1)
        // Fjernes haken på oppgaven, går resten og oppgavepoenget tilbake.
        Lager.avkryssOppgave(ctx, id, false, null); rule.waitForIdle()
        assertEquals(3, data().poeng.values.sumOf { it.p })
    }

    @Test
    fun underoppgaver_forFaaPoengFraFoerRettes_medSammeDato_ogIkkeToGanger() {
        val igaar = java.time.LocalDate.now().minusDays(1)
        val steg = (1..4).map { Delsteg("d$it", "Steg $it", gjort = true) }
        val gammel = Data(
            oppgaver = listOf(Oppgave(id = "a", tittel = "Flytte", delsteg = steg, delPoeng = 3, gjort = true), Oppgave(id = "b", tittel = "Uten", delsteg = steg, delPoeng = 0)),
            poeng = mapOf("o:a" to Poeng(igaar, 1, "gjort i tide", "Flytte"), "s:a:1" to Poeng(igaar, 1, "3 underoppgaver gjort", "Flytte")),
        )
        val ny = PoengRegler.etterbetal(gammel, java.time.LocalDate.now())
        assertEquals(3, ny.poeng["s:a:1"]!!.p); assertEquals(1, ny.poeng["s:a:rest"]!!.p)
        assertTrue("Poengene beholder dagen de ble tjent", ny.poeng.values.all { it.dato == igaar })
        assertTrue("«Ingen poeng» respekteres", ny.poeng.keys.none { it.startsWith("s:b:") })
        assertEquals("Skal ikke gi poeng to ganger", ny.poeng, PoengRegler.etterbetal(ny, java.time.LocalDate.now()).poeng)
    }

    @Test
    fun underoppgaver_redigeres_fjernesOgOppgaveUtenSteg_virkerSomFoer() {
        Lager.erstatt(ctx, Data(oppgaver = listOf(
            Oppgave(id = "a", tittel = "Rydde garasjen", delsteg = listOf(Delsteg("x", "Sortere"), Delsteg("y", "Kjøre til returen", gjort = true)), delPoeng = 2),
            Oppgave(id = "b", tittel = "Ring banken"),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Oppgaver")
        assertTrue(finnes("1 av 2 underoppgaver", substring = true))
        assertFalse("Oppgave uten steg skal ikke vise fremdrift", finnes("0 av 0", substring = true))
        trykk("Rydde garasjen")
        trykkBeskrivelse("Fjern underoppgave Sortere")
        trykk("Lagre")
        assertEquals(listOf("Kjøre til returen"), data().oppgaver.first { it.id == "a" }.delsteg.map { it.tittel })
        assertEquals(0, data().poeng.size)
        trykk("Rydde garasjen")
        leggTilSteg("Vaske gulvet")
        trykk("Lagre")
        val a = data().oppgaver.first { it.id == "a" }
        assertEquals(2, a.delsteg.size); assertEquals(2, a.delPoeng)
        trykkBeskrivelse("Underoppgave Vaske gulvet")
        assertEquals("To gjort med hver 2. gir to poeng", 2, data().poeng.values.sumOf { it.p })
    }

    @Test
    fun underoppgaver_foldesSammen_ogFerdigeSkjulesIMinDag() {
        val idag = java.time.LocalDate.now()
        Lager.erstatt(ctx, Data(oppgaver = listOf(
            Oppgave(id = "a", tittel = "Rydde garasjen", planlagt = idag,
                delsteg = listOf(Delsteg("x", "Sortere"), Delsteg("y", "Kjøre til returen", gjort = true), Delsteg("z", "Feie"))),
        )))
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        // Min dag: bare gjenstående trinn vises, det avkryssede er skjult.
        assertTrue(finnes("Sortere")); assertTrue(finnes("Feie"))
        assertFalse("Fullførte underoppgaver skal skjules i Min dag", finnes("Kjøre til returen"))
        assertTrue(finnes("1 av 3 underoppgaver", substring = true))
        // Fold sammen i Min dag: trinnene borte, fremdriften står igjen, valget lagres.
        trykkBeskrivelse("Underoppgaver åpne, Rydde garasjen")
        assertFalse(finnes("Sortere")); assertTrue(finnes("1 av 3 underoppgaver", substring = true))
        assertTrue("a" in Innstillinger.foldedeDelsteg(ctx, true))
        assertFalse("a" in Innstillinger.foldedeDelsteg(ctx, false))
        // Oppgaver-fanen: egen fold, alle trinn vises (også avkryssede).
        trykk("Oppgaver")
        assertTrue(finnes("Sortere")); assertTrue(finnes("Kjøre til returen"))
        trykkBeskrivelse("Underoppgaver åpne, Rydde garasjen")
        assertFalse(finnes("Sortere")); assertFalse(finnes("Kjøre til returen"))
        assertTrue(finnes("1 av 3 underoppgaver", substring = true))
        assertTrue("a" in Innstillinger.foldedeDelsteg(ctx, false))
        // Trykk på pilen åpnet ikke redigering, og trinnene kommer tilbake.
        trykkBeskrivelse("Underoppgaver foldet sammen, Rydde garasjen")
        assertTrue(finnes("Kjøre til returen"))
        assertFalse("a" in Innstillinger.foldedeDelsteg(ctx, false))
    }

    private fun nyttMaal(navn: String) {
        rule.onAllNodes(hasSetTextAction()).onFirst().performTextInput(navn); rule.waitForIdle()
        trykkBeskrivelse("Legg til mål")
    }

    /** Krav (Elisabeth 19.12.2026): seksjonen «Mål» i Vaner-fanen – lage, velge dagens tre, endre og slette. */
    @Test
    fun maal_iVanerFanen_lageVelgeOgSlette() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        trykk("Vaner")
        assertTrue(finnes("Mål")); assertTrue(finnes("Du har ingen mål ennå", substring = true))
        listOf("Gå tur", "Les").forEach { nyttMaal(it) }
        assertEquals(listOf("Gå tur", "Les"), data().maal.map { it.navn })
        rule.onNode(hasContentDescription("Velg Gå tur")).performClick(); rule.waitForIdle()
        assertEquals(listOf("Gå tur"), data().valgteMaal(i).map { it.navn })
        trykk("Endre og slett ›")
        trykkBeskrivelse("Slett Les")
        assertEquals(listOf("Gå tur"), data().maal.map { it.navn })
    }

    /** Krav 1–7 (Elisabeth 19.12.2026): mål øverst i Min dag, lage mange, velge maks 3, resten nederst i I dag, statistikk, vann og kaffe. */
    @Test
    fun maal_lagesVelgesMaksTre_boksene_andreMaalINederst_statistikk_vannOgKaffe() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        // Tomtilstand: tre tomme bokser pluss Vann og Kaffe øverst i Min dag. Ingen spørsmål uten mål.
        assertEquals(3, rule.onAllNodes(hasContentDescription("Velg mål")).fetchSemanticsNodes().size)
        assertTrue(finnes("Dagens mål")); assertTrue(finnes("Vann")); assertTrue(finnes("Kaffe"))
        assertFalse(finnes("Hvilke mål har du i dag?"))
        // Lag fire mål (så mange hun vil).
        trykk("Mine mål ›")
        listOf("Gå tur", "Les", "Strekke", "Skrive").forEach { nyttMaal(it) }
        assertEquals(listOf("Gå tur", "Les", "Strekke", "Skrive"), data().maal.map { it.navn })
        // Velg tre; det fjerde nektes.
        listOf("Gå tur", "Les", "Strekke").forEach { rule.onNode(hasContentDescription("Velg $it")).performClick(); rule.waitForIdle() }
        assertEquals(listOf("Gå tur", "Les", "Strekke"), data().valgteMaal(i).map { it.navn })
        rule.onNode(hasContentDescription("Velg Skrive")).performClick(); rule.waitForIdle()
        assertTrue(finnes("Du kan bare ha tre", substring = true))
        assertEquals(3, data().valgteMaal(i).size); assertEquals(listOf("Skrive"), data().andreMaal(i).map { it.navn })
        trykkBeskrivelse("Tilbake")
        // Min dag: de tre valgte ligger som bokser øverst, ikke de andre.
        assertTrue(finnes("Gå tur")); assertTrue(finnes("Les")); assertTrue(finnes("Strekke"))
        assertEquals(0, rule.onAllNodes(hasContentDescription("Velg mål")).fetchSemanticsNodes().size)
        // Trykk på en boks krysser av målet, og lagres.
        trykkBeskrivelse("Mål Gå tur")
        assertTrue(data().maalGjort(data().maal[0], i))
        assertTrue(rule.onAllNodes(hasContentDescription("Mål Gå tur, gjort")).fetchSemanticsNodes().isNotEmpty())
        // Vann og Kaffe: første trykk lager vanen og teller, langt trykk tar én bort.
        trykkBeskrivelse("Vann, 0 i dag")
        assertEquals(1, data().antall(data().vannVane()!!, i))
        trykkBeskrivelse("Vann, 1 i dag")
        assertEquals(2, data().antall(data().vannVane()!!, i))
        rule.onNode(hasContentDescription("Vann, 2 i dag")).performTouchInput { longClick() }; rule.waitForIdle()
        assertEquals(1, data().antall(data().vannVane()!!, i))
        trykkBeskrivelse("Kaffe, 0 i dag")
        assertEquals(1, data().antall(data().kaffeVane()!!, i))
        // «Andre mål» i Min dag kan foldes sammen og ut igjen.
        assertTrue(finnes("Andre mål"))
        trykkBeskrivelse("Andre mål, utfoldet")
        assertFalse(finnes("Skrive"))
        trykkBeskrivelse("Andre mål, sammenfoldet")
        assertTrue(finnes("Skrive"))
        // Resten av målene ligger nederst i I dag, og kan krysses av der.
        tilIDag()
        assertTrue(finnes("Andre mål")); assertTrue(finnes("Skrive"))
        trykkBeskrivelse("Annet mål Skrive")
        assertTrue(data().maalGjort(data().maal[3], i))
        // «Andre mål» kan foldes sammen og ut igjen.
        trykkBeskrivelse("Andre mål, utfoldet")
        assertFalse(finnes("Skrive"))
        assertFalse("Valget skal lagres", Innstillinger.andreMaalApne(ctx))
        trykkBeskrivelse("Andre mål, sammenfoldet")
        assertTrue(Innstillinger.andreMaalApne(ctx))
        assertTrue(finnes("Skrive"))
        // Statistikk viser målene.
        trykk("Statistikk")
        assertTrue(finnes("Gjort 1 dag")); assertTrue(finnes("Valgt 1 dag", substring = true))
        // Lagres og leses inn igjen, og flettes mellom telefoner.
        val lest = Lager.fraJson(Lager.tilJson(data()))
        assertEquals(data().maal, lest.maal); assertEquals(data().maalDag, lest.maalDag)
        val fjern = lest.copy(maalDag = lest.maalDag + ("$i:${lest.maal[1].id}" to MAAL_GJORT))
        assertTrue(Flett.flett(lest, lest, fjern).maalGjort(lest.maal[1], i))
        // Slett et mål: borte, med dagene sine.
        trykk("Min dag")
        trykk("Mine mål ›")
        trykkBeskrivelse("Slett Skrive")
        assertEquals(3, data().maal.size); assertTrue(data().maalDag.keys.none { it.endsWith(":${lest.maal[3].id}") })
    }

    @Test
    fun maal_morgenspoersmaal_forsteGangHverDag_velgerMaalOgSpoerIkkeIgjen() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(maal = listOf(Maal("a", "Gå tur"), Maal("b", "Les"))))
        Innstillinger.settMaalSpurtDato(ctx, i.minusDays(1).toString())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertTrue("Spørsmålet kommer første gang hun åpner appen i dag", finnes("Hvilke mål har du i dag?"))
        rule.onNode(hasContentDescription("Velg Gå tur")).performClick(); rule.waitForIdle()
        trykk("Ferdig")
        assertFalse(finnes("Hvilke mål har du i dag?"))
        assertEquals(listOf("Gå tur"), data().valgteMaal(i).map { it.navn })
        assertEquals(i.toString(), Innstillinger.maalSpurtDato(ctx))
    }

    @Test
    fun maal_morgenspoersmaal_kommerIkkeNaarDetErSpurtIDag() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(maal = listOf(Maal("a", "Gå tur"))))
        Innstillinger.settMaalSpurtDato(ctx, i.toString())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        assertFalse(finnes("Hvilke mål har du i dag?"))
    }

    // --- Rettinger fra kodegjennomgangen 21.12.2026 ---

    @Test
    fun loggUt_selv_beholder_det_som_ikke_er_lagret_i_kontoen() {
        val fil = java.io.File(ctx.filesDir, "vaner-test.json")
        fil.writeText("{}")
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putBoolean("ulagret-test", true).commit()
        Konto.loggUt(ctx)
        org.junit.Assert.assertTrue("Ulagrede vaner ble slettet ved utlogging", fil.exists())
    }

    @Test
    fun loggUt_uten_ulagret_rydder_telefonen() {
        val fil = java.io.File(ctx.filesDir, "vaner-test.json")
        fil.writeText("{}")
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putBoolean("ulagret-test", false).commit()
        Konto.loggUt(ctx)
        org.junit.Assert.assertFalse(fil.exists())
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
        val k = FalskKonto("vaner_data", Lager.tilJson(med("a"))); koble(k)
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
        val k = FalskKonto("vaner_data", Lager.tilJson(med("a"))); koble(k)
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
        val k = FalskKonto("vaner_data", Lager.tilJson(med("a"))); koble(k)
        kjor { Sky.hent(ctx) }
        k.data = Lager.tilJson(leggTil(Lager.fraJson(k.data!!), "fra den andre")); k.oppdatert = "2027-01-01T09:58:00+00:00"
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        assertEquals(setOf("a", "herfra", "fra den andre"), navnene(Lager.fraJson(k.data!!)))
    }

    @Test
    fun synk_endring_mens_kontoen_hentes_forste_gang_sletter_ikke_resten() {
        val k = FalskKonto("vaner_data", Lager.tilJson(med("a", "b"))); koble(k)
        k.mensViLeser = { Lager.endre(ctx) { leggTil(it, "herfra") } }
        kjor { Sky.hent(ctx) }
        val alle = setOf("a", "b", "herfra")
        assertEquals("Det i kontoen ble regnet som slettet", alle, navnene(data()))
        assertEquals(alle, navnene(Lager.fraJson(k.data!!)))
    }

    @Test
    fun synk_uleselig_fil_paa_telefonen_toemmer_ikke_kontoen() {
        val k = FalskKonto("vaner_data", Lager.tilJson(med("a", "b"))); koble(k)
        kjor { Sky.hent(ctx) }
        java.io.File(ctx.filesDir, "vaner-test.json").writeText("x-ikke-json")
        Lager.nullstill()
        Lager.endre(ctx) { leggTil(it, "herfra") }
        kjor { Sky.push(ctx) }
        assertEquals("Kontoen ble tømt", setOf("a", "b", "herfra"), navnene(Lager.fraJson(k.data!!)))
    }

    private fun med(vararg n: String) = Data(vaner = n.map { Vane(id = it, navn = it) })
    private fun leggTil(d: Data, n: String) = d.copy(vaner = d.vaner + Vane(id = n, navn = n))
    private fun navnene(d: Data) = d.vaner.map { it.navn }.toSet()

    /** Ekte rotering: skjermen lages på nytt. */
    private val appen: @androidx.compose.runtime.Composable () -> Unit = { VanerTema { VanerApp() } }
    private fun vis() { rule.runOnUiThread { rule.activity.setContent(content = appen) }; rule.waitForIdle() }
    private fun roter() { rule.activityRule.scenario.recreate(); vis() }

    /** To raske trykk før skjermen har rukket å lukke seg. */
    private fun dobbelttrykk(tekst: String) {
        val n = rule.onNode(androidx.compose.ui.test.hasText(tekst) and androidx.compose.ui.test.hasClickAction()).fetchSemanticsNode()
        val klikk = n.config[SemanticsActions.OnClick].action!!
        rule.runOnUiThread { klikk(); klikk() }
        rule.waitForIdle()
    }

    @Test
    fun belonninger_taaler_to_like_linjer_paa_samme_dag() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(poeng = mapOf(
            "d:o1:1" to Poeng(i, 3, "3 underoppgaver gjort", "Rydde"),
            "d:o1:2" to Poeng(i, 3, "3 underoppgaver gjort", "Rydde"))))
        vis()
        trykk("Belønninger ›")
        rule.onNode(hasScrollAction()).performScrollToNode(hasText("Sist tjent"))
        assertTrue(finnes("Sist tjent"))
    }

    @Test
    fun tilfeldig_oppgave_uten_oppgaver_gir_beskjed() {
        Lager.erstatt(ctx, Data())
        vis()
        trykk("Oppgaver"); trykk("Tilfeldig")
        assertTrue(finnes("Du har ingen åpne oppgaver å velge mellom."))
        trykk("Greit")
        assertFalse(finnes("Tilfeldig oppgave"))
    }

    @Test
    fun tilfeldig_oppgave_velger_bare_aapne_og_kan_trekke_paa_nytt_og_aapnes() {
        Lager.erstatt(ctx, Data(oppgaver = listOf(
            Oppgave(id = "t1", tittel = "Testsak A", estimat = 30),
            Oppgave(id = "t2", tittel = "Testsak B", estimat = 90),
            Oppgave(id = "t3", tittel = "Testsak ferdig", gjort = true),
        )))
        vis()
        trykk("Oppgaver"); trykk("Tilfeldig")
        assertTrue(finnes("Tilfeldig oppgave"))
        assertFalse("Ferdig oppgave ble trukket", rule.onAllNodesWithText("Testsak ferdig").fetchSemanticsNodes().size > 1)
        val forste = if (rule.onAllNodesWithText("Estimert tid: 30 min").fetchSemanticsNodes().isNotEmpty()) "Testsak A" else "Testsak B"
        trykk("Velg en annen")
        val andre = if (rule.onAllNodesWithText("Estimert tid: 30 min").fetchSemanticsNodes().isNotEmpty()) "Testsak A" else "Testsak B"
        assertNotEquals("Velg en annen ga samme oppgave", forste, andre)
        trykk("Åpne")
        assertFalse(finnes("Tilfeldig oppgave"))
        assertTrue("Oppgaven ble ikke åpnet", finnes("Rediger oppgave"))
        assertEquals(2, data().oppgaver.count { !it.gjort })
    }

    @Test
    fun dobbelttrykk_paa_lagre_gir_bare_en_oppgave() {
        Lager.erstatt(ctx, Data())
        vis()
        trykk("Oppgaver"); trykk("Ny oppgave"); skriv("Ringe legen")
        dobbelttrykk("Lagre")
        assertEquals(1, data().oppgaver.size)
    }

    @Test
    fun dobbelttrykk_paa_lagre_gir_bare_en_vane() {
        Lager.erstatt(ctx, Data())
        vis()
        trykk("Vaner"); trykk("Ny vane"); skriv("Lese")
        dobbelttrykk("Lagre")
        assertEquals(1, data().vaner.size)
    }

    @Test
    fun underoppgaver_i_skjemaet_taaler_rotering() {
        Lager.erstatt(ctx, Data())
        vis()
        trykk("Oppgaver"); trykk("Ny oppgave"); skriv("Flytte")
        val felt = rule.onNode(hasSetTextAction() and hasText("Ny underoppgave"))
        felt.performScrollTo(); felt.performTextInput("Pakke kjøkkenet"); rule.waitForIdle()
        rule.onAllNodesWithText("Legg til", useUnmergedTree = true).onFirst().performScrollTo().performClick(); rule.waitForIdle()
        assertTrue(finnes("Pakke kjøkkenet"))
        roter()
        assertTrue("Oppgaven ble borte", finnes("Flytte"))
        assertTrue("Underoppgaven ble borte ved rotering", finnes("Pakke kjøkkenet"))
    }

    @Test
    fun gjort_paa_varselet_fra_i_gaar_krysser_av_i_gaar() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(vaner = listOf(Vane(id = "v1", navn = "Lese", opprettet = i.minusDays(5)))))
        ctx.sendBroadcast(android.content.Intent(ctx, GjortMottaker::class.java).putExtra("vane_id", "v1").putExtra("dato", i.minusDays(1).toString()))
        org.robolectric.Shadows.shadowOf(android.os.Looper.getMainLooper()).idle()
        assertEquals(1, data().verdi("v1", i.minusDays(1)))
        assertEquals("Den nye dagen ble krysset av", 0, data().verdi("v1", i).coerceAtLeast(0))
    }

    @Test
    fun to_raske_glass_vann_telles_begge() {
        Lager.erstatt(ctx, Data())
        val vist = data()
        tellVannKaffe(ctx, vist, false, LocalDate.now(), 1)
        tellVannKaffe(ctx, vist, false, LocalDate.now(), 1)
        assertEquals("Det ble laget to vannvaner", 1, data().vaner.size)
        assertEquals(2, data().verdi(data().vaner.single().id, LocalDate.now()))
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
            if (m == "POST" && s.startsWith("/rest/v1/vaner_meldinger")) { ider += org.json.JSONObject(b!!).optString("id"); 500 to "{}" } else 200 to "[]"
        }
        rule.setContent { VanerTema { ClaudeChatSkjerm(null, "Test") {} } }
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

    @Test
    fun to_raske_trykk_paa_en_teller_telles_begge() {
        val v = Vane(id = "k", navn = "Kaffe", type = Type.TELL, maal = 0)
        Lager.erstatt(ctx, Data(vaner = listOf(v)))
        val vist = data()
        trykkHake(ctx, vist, v, LocalDate.now()); trykkHake(ctx, vist, v, LocalDate.now())
        assertEquals(2, data().verdi("k", LocalDate.now()))
    }

    /** Hun blar til i går i Min dag og roterer telefonen: hun skal fortsatt stå på i går. */
    @Test
    fun valgt_dag_taaler_rotering() {
        Lager.erstatt(ctx, Data())
        vis()
        trykkBeskrivelse("Forrige dag")
        assertTrue(finnes("Til i dag"))
        roter()
        assertTrue("Dagen hoppet tilbake til i dag", finnes("Til i dag"))
    }

    @Test
    fun utsett_til_i_morgen_fra_en_dag_som_er_passert_er_i_morgen() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data(oppgaver = listOf(Oppgave(id = "o1", tittel = "Ring banken", planlagt = i.minusDays(1)))))
        vis()
        trykkBeskrivelse("Forrige dag")
        trykkBeskrivelse("Flytt Ring banken til en annen del av dagen")
        trykk("Utsett til i morgen")
        assertEquals(i.plusDays(1), data().oppgaver.single().planlagt)
    }

    @Test
    fun utlogging_lar_ingenting_ligge_igjen() {
        Lager.erstatt(ctx, Data())
        java.io.File(ctx.filesDir, "vaner-test.json.bad").writeText("gammel kopi")
        ctx.getSharedPreferences("synk", Context.MODE_PRIVATE).edit().putBoolean("ulagret-test", false).commit()
        Konto.loggUt(ctx)
        assertTrue(ctx.filesDir.listFiles().orEmpty().none { it.name.startsWith("vaner-test") })
    }

    /** Uke 53 (2026) og årsskiftet: rekker brytes ikke, og uka går over nyttår. */
    @Test
    fun rekker_over_nyttaar() {
        val n = LocalDate.of(2027, 1, 3)
        val daglig = Vane(id = "d", navn = "Lese", opprettet = LocalDate.of(2026, 12, 20))
        val uke = Vane(id = "u", navn = "Løpe", frekvens = Frekvens.PER_UKE, perUke = 2, opprettet = LocalDate.of(2026, 12, 14))
        val d = Data(vaner = listOf(daglig, uke), logg = mapOf(
            "d" to (0L..14L).associate { n.minusDays(it) to 1 },
            "u" to listOf("2026-12-22", "2026-12-23", "2026-12-31", "2027-01-02").associate { LocalDate.parse(it) to 1 }))
        assertEquals(15, d.rekke(daglig, n))
        assertEquals("Uke 53 ble delt ved nyttår", 2, d.gjortIUka(uke, n))
        assertEquals(2, d.rekke(uke, n))
        assertEquals(n, LocalDate.of(2026, 12, 28).plusDays(6))
    }

    /** Fast oppgave «husarb 20m» øverst i Min dag: 1 poeng per trykk, teller per dag, ikke i statistikk, ikke et mål. */
    @Test
    fun husarb20m_boksOverst_ettPoengPerTrykk_telleren_nullstillesHverDag_ikkeIStatistikkEllerMaal() {
        val i = LocalDate.now()
        Lager.erstatt(ctx, Data())
        rule.setContent { VanerTema { VanerApp() } }
        rule.waitForIdle()
        // Tomtilstand: boksen står ved siden av Vann og Kaffe og viser 0.
        assertTrue(finnes("Vann")); assertTrue(finnes("Kaffe"))
        assertTrue(rule.onAllNodes(hasContentDescription("husarb 20m, 0 i dag")).fetchSemanticsNodes().isNotEmpty())
        // Trykk to ganger: telleren går opp, og hvert trykk gir 1 poeng (daglige og langtids).
        trykkBeskrivelse("husarb 20m, 0 i dag")
        assertEquals(1, data().husarbAntall(i)); assertEquals(1, data().dagPoeng(i)); assertEquals(1, data().langPoeng())
        trykkBeskrivelse("husarb 20m, 1 i dag")
        assertEquals(2, data().husarbAntall(i)); assertEquals(2, data().dagPoeng(i)); assertEquals(2, data().langPoeng())
        assertTrue(rule.onAllNodes(hasContentDescription("husarb 20m, 2 i dag")).fetchSemanticsNodes().isNotEmpty())
        // Langt trykk tar bort ett trykk og poenget.
        rule.onNode(hasContentDescription("husarb 20m, 2 i dag")).performTouchInput { longClick() }; rule.waitForIdle()
        assertEquals(1, data().husarbAntall(i)); assertEquals(1, data().langPoeng())
        // Ikke en vane, ikke et mål: ingenting nytt i vaner eller mål (dermed heller ikke i statistikken).
        assertTrue(data().vaner.isEmpty()); assertTrue(data().maal.isEmpty()); assertTrue(data().maalDag.isEmpty())
        // Lagres og leses inn igjen (omstart), og i går er uberørt: en ny dag starter på 0, poengene fra i går består.
        roter()
        assertTrue(rule.onAllNodes(hasContentDescription("husarb 20m, 1 i dag")).fetchSemanticsNodes().isNotEmpty())
        husarbTell(ctx, i.minusDays(1), 1)
        assertEquals(1, data().husarbAntall(i)); assertEquals("Neste dag starter på 0", 0, data().husarbAntall(i.plusDays(1)))
        assertEquals(2, data().langPoeng())
        assertEquals(1, data().dagPoeng(i))
    }

    // ── App-ikonet hun velger i chatten (23.12.2026) ──
    private val ikonene get() = javaClass.getResource("/ikoner-lest.json")!!.readText()
    private fun ikonchat(ikonsvar: () -> Pair<Int, String>, spurt: MutableList<String>, sendt: MutableList<String>, knapp: String? = "ikoner") {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "oppdiktet").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        val svar = org.json.JSONArray().put(org.json.JSONObject().put("id", "00000000-0000-4000-8000-000000000001").put("rolle", "claude").put("lest", true).put("status", "behandlet").put("opprettet", "2026-12-23T12:00:00Z").put("knapp", knapp ?: org.json.JSONObject.NULL)
            .put("tekst", "Så gøy! Hva skal appen hete?\n\nTrykk på ikonet du liker best, eller skriv tallet: 1 Glad papirfly, 2 Papirsvane, 3 Målskive med fly. Du kan også be om tre nye, få ett av dem justert, eller la meg velge.")).toString()
        nettForTest = { m, s, b ->
            if (s.startsWith("/rest/v1/elisabeth_ikoner")) { spurt += s; ikonsvar() }
            else if (m == "GET" && s.startsWith("/rest/v1/vaner_meldinger")) 200 to svar
            else if (m == "POST" && s.startsWith("/rest/v1/vaner_meldinger")) { sendt += org.json.JSONObject(b!!).getString("tekst"); 201 to "" }
            else if (m == "GET") 200 to "[]" else 200 to "{}"
        }
        rule.setContent { VanerTema { ClaudeChatSkjerm(null, "Test") {} } }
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
        rule.setContent { VanerTema { VanerApp() } }; rule.waitForIdle()
        assertTrue(finnes("Du ble logget ut. Logg inn igjen, så er alt der som før."))
    }

    /** Teksten ligger der når hun kommer tilbake, også etter at appen er sveipet bort (alt leses fra telefonen). */
    @Test
    fun det_hun_skriver_til_claude_forsvinner_ikke() {
        medNokkel(); nettForTest = { _, _, _ -> 200 to "[]" }
        val vis = androidx.compose.runtime.mutableStateOf(true)
        rule.setContent { VanerTema { if (vis.value) ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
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
        rule.setContent { VanerTema { if (vis.value) ClaudeChatSkjerm(null, "Test") {} } }; rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasSetTextAction()).performTextInput("Hei"); rule.waitForIdle()
        rule.onNode(androidx.compose.ui.test.hasContentDescription("Send")).performClick()
        rule.waitUntil(10_000) { stier.any { it.startsWith("POST") && it.contains("_meldinger") } }
        vis.value = false; rule.waitForIdle(); slipp.countDown()
        rule.waitUntil(10_000) { rule.waitForIdle(); stier.any { it.contains("/functions/v1/vaner-claude") } }
        assertEquals("", ChatUtkast.tekst)
    }

    @Test
    fun krasjer_appen_to_ganger_ved_oppstart_kommer_hun_likevel_til_chatten() {
        val N = Nodstart
        N.apner(); N.krasjet(ctx); assertFalse("Ett krasj er ikke nok", N.aktiv(ctx))
        N.krasjet(ctx); assertTrue(N.aktiv(ctx))
        rule.setContent { VanerTema { MedNodstart { error("appen skal ikke åpnes") } } }; rule.waitForIdle()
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
        nettForTest = { m, s, _ -> if (m != "GET" && s.contains("_data")) skrev += s; 200 to "[{\"data\":5,\"oppdatert\":\"2027-01-01T00:00:00Z\"}]" }
        kjor { Sky.hent(ctx) }; kjor { Sky.push(ctx) }
        assertEquals(emptyList<String>(), skrev.toList())
    }

    /** Er kontoen nede, skal hun ikke få høre at passordet er feil. */
    @Test
    fun innlogging_skiller_feil_passord_fra_nede() {
        var kode = 400; nettForTest = { _, _, _ -> kode to "{}" }
        kjor { assertEquals("Feil e-post eller passord.", Konto.loggInn(ctx, "a@b.no", "x")) }
        kode = 503; kjor { assertTrue(Konto.loggInn(ctx, "a@b.no", "x")!!.startsWith("Kontoen svarte ikke")) }
    }

    /** En nyere versjon på den andre telefonen har lagret noe denne ikke kjenner. Det skal ligge der også etter at denne har lagret. */
    @Test
    fun felt_fra_en_nyere_versjon_blir_liggende_i_kontoen() {
        medNokkel(); val server = org.json.JSONObject("""{"nyFunksjon":{"a":7},"vaner":[{"id":"v1","navn":"Testvane","nyttFelt":"behold"},{"id":"v2","navn":"Slettes","nyttFelt":"borte"},{"navn":"uten id: kan ikke leses"}],"plassering":{"2027-01-01:v:v1":"NY_BLOKK"}}"""); var sendt: org.json.JSONObject? = null
        nettForTest = { m, s, b ->
            if (m == "PATCH" && s.contains("_data?")) { sendt = org.json.JSONObject(b!!).getJSONObject("data"); 200 to "[{\"oppdatert\":\"x\"}]" }
            else if (m == "GET" && s.contains("_data?")) 200 to org.json.JSONArray().put(org.json.JSONObject().put("data", server).put("oppdatert", "2027-01-01T00:00:00Z")).toString()
            else 200 to "[]"
        }
        kjor { Sky.hent(ctx) }
        Lager.lagreVane(ctx, Lager.last(ctx).vaner.first { it.id == "v1" }.copy(navn = "Endret")); Lager.slettVane(ctx, "v2")
        kjor { Sky.push(ctx) }
        val ut = sendt ?: error("ingenting ble lagret")
        assertEquals("nytt felt øverst", 7, ut.getJSONObject("nyFunksjon").getInt("a"))
        val v = ut.getJSONArray("vaner").let { a -> (0 until a.length()).map { a.getJSONObject(it) }.filter { it.has("id") }.associateBy { it.getString("id") } }
        assertEquals(setOf("v1"), v.keys); assertEquals("behold", v["v1"]!!.getString("nyttFelt")); assertEquals("Endret", v["v1"]!!.getString("navn"))
        assertEquals("NY_BLOKK", ut.getJSONObject("plassering").getString("2027-01-01:v:v1"))
    }

    /** Skjemaet ligger der når hun åpner det igjen (tilbakebevegelsen, eller appen sveipet bort). «Avbryt» og «Lagre» tar det bort. */
    @Test
    fun halvferdige_skjemaer_blir_liggende_men_avbryt_forkaster() {
        val v = Vane(id = "v1", navn = "Testvane"); val r = Rutine(id = "r1", navn = "Testrutine"); val d = Data(vaner = listOf(v), rutiner = listOf(r))
        Lager.erstatt(ctx, d)
        val vis = androidx.compose.runtime.mutableStateOf(0); var lagret: Vane? = null
        val forrige = androidx.compose.runtime.mutableStateOf(v)
        rule.setContent { VanerTema { when (vis.value) {
            1 -> RedigerSkjerm(null, onAvbryt = { vis.value = 0 }, onLagre = { lagret = it; vis.value = 0 })
            2 -> RutineSkjerm(d, null, onAvbryt = { vis.value = 0 }, onLagre = { vis.value = 0 }, onSlett = {}, onNyVane = {})
            3 -> OppgaveSide(d, null, onFerdig = { vis.value = 0 })
            4 -> RedigerSkjerm(forrige.value, onAvbryt = { vis.value = 0 }, onLagre = { vis.value = 0 })
            else -> androidx.compose.material3.Text("ute")
        } } }
        fun apne(n: Int) { vis.value = 0; rule.waitForIdle(); vis.value = n; rule.waitForIdle() }
        fun skriv(t: String) { rule.onAllNodes(androidx.compose.ui.test.hasSetTextAction()).onFirst().performTextInput(t); rule.waitForIdle() }
        fun avbryt() { rule.onNode(androidx.compose.ui.test.hasContentDescription("Avbryt")).performClick(); rule.waitForIdle() }
        for (n in 1..3) {
            apne(n); skriv("Halvferdig$n"); apne(n)
            assertTrue("skjema $n: teksten er borte", finnes("Halvferdig$n"))
            avbryt(); apne(n); assertFalse("skjema $n: Avbryt skal forkaste", finnes("Halvferdig$n"))
        }
        apne(1); skriv("Ferdig"); trykk("Lagre"); assertEquals("Ferdig", lagret?.navn); apne(1); assertFalse("Lagret: ingen kladd igjen", finnes("Ferdig"))
        // Er vanen endret på den andre telefonen imens, gjelder den, ikke kladden.
        apne(4); skriv("Kladd"); apne(4); assertTrue(finnes("Kladd", substring = true)); vis.value = 0; rule.waitForIdle()
        forrige.value = v.copy(navn = "Nytt navn"); apne(4); assertTrue(finnes("Nytt navn")); assertFalse(finnes("Kladd", substring = true))
    }

    // ── Over på fellesmodulen (25.12.2026) ──

    /** Oppdateringen skal ikke logge henne ut, og temaet hun hadde, skal stå. */
    @Test
    fun oppdatering_til_fellesmodulen_beholder_innlogging_og_tema() {
        ctx.getSharedPreferences("innstillinger", Context.MODE_PRIVATE).edit().clear().putString("tema", "KAWAII").commit()
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putString("refresh", "r1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        Konto.init(ctx)
        assertEquals("test", Konto.innlogget.value?.id)
        kjor { assertEquals("a1", Konto.token(ctx)) }
        assertEquals(Tema.KAWAII, Fargetema.last(ctx))
    }

    /** «Samme tema i alle appene»: valget fra en annen app følges her, også et tema denne appen ikke hadde fra før. */
    @Test
    fun samme_tema_fra_en_annen_app_folges() {
        ctx.getSharedPreferences("konto", Context.MODE_PRIVATE).edit().putString("access", "a1").putLong("utloper", System.currentTimeMillis() + 3_600_000).commit()
        Fargetema.last(ctx); FellesTema.glem(ctx)
        nettForTest = { m, s, _ -> if (m == "GET" && s.contains("app=eq.felles")) 200 to """[{"data":{"paa":true,"tema":"SOT_GOTH","pynt":true,"tid":5}}]""" else 200 to "[]" }
        kjor { FellesTema.synk(ctx) }
        assertEquals(Tema.SOT_GOTH, Fargetema.valgt.value); assertTrue(FellesTema.paa.value)
        rule.setContent { VanerTema { VanerApp() } }; rule.waitForIdle()
        assertTrue("Appen skal virke med temaet", finnes("Innstillinger"))
        FellesTema.glem(ctx); Fargetema.sett(ctx, Tema.GROENN)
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
        rule.setContent { VanerTema { ClaudeChatSkjerm(null, "Test") {} } }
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
