package no.sparhell.hjem

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.io.IOException
import java.time.LocalDate
import java.time.ZoneId

/** Oppdiktet hus og oppdiktede tall. Ingen test snakker med nettet eller styrer noe ekte. */
class FalskKilde : HjemmeKilde {
    val sendt = mutableListOf<String>()
    var tilstand = mutableMapOf("light.a" to "on", "light.b" to "off", "light.c" to "unavailable", "vacuum.v" to "docked", "media_player.m" to "idle")
    var mal = listOf<Sparemal>()
    var feil: Exception? = null
    var treg = 0L
    override suspend fun innstillinger(ider: List<String>): JSONArray {
        feil?.let { throw it }
        val a = JSONArray()
        if ("ha-standard" in ider) a.put(JSONObject().put("id", "ha-standard").put("data", JSONObject().put("lys", JSONArray(listOf("light.a", "light.b", "light.c"))).put("musikk", "media_player.m")))
        if ("sparemal" in ider) a.put(JSONObject().put("id", "sparemal").put("data", JSONObject().put("mal", JSONArray(mal.map { it.tilJson() }))))
        return a
    }
    override suspend fun lagreInnstilling(id: String, data: JSONObject) { feil?.let { throw it }; mal = tolkMal(data) }
    override suspend fun sparing(): JSONObject { feil?.let { throw it }; return JSONObject("""{"kontoer":[{"id":"1","navn":"Ferie","saldo":6200},{"id":"2","navn":"Buffer","saldo":10000}],"historikk":[]}""") }
    override suspend fun haStatus(): JSONObject {
        feil?.let { throw it }
        val naa = tilstand.toMap()
        delay(treg)
        return JSONObject().put("entiteter", JSONArray(naa.map { (id, s) -> JSONObject().put("id", id).put("state", s).put("navn", id).put("attr", JSONObject()) }))
    }
    override suspend fun haTjeneste(domene: String, tjeneste: String, data: JSONObject) {
        feil?.let { throw it }
        val e = data.get("entity_id")
        val ider = if (e is JSONArray) (0 until e.length()).map { e.getString(it) } else listOf(e.toString())
        sendt += "$domene.$tjeneste ${ider.joinToString(",")}"
        if (domene == "light") ider.forEach { tilstand[it] = if (tjeneste == "turn_on") "on" else "off" }
        if (tjeneste == "start") tilstand["vacuum.v"] = "cleaning"
    }
}

@OptIn(ExperimentalCoroutinesApi::class)
@RunWith(AndroidJUnit4::class)
@Config(sdk = [35])
class HjemmeTest {
    private val oslo = ZoneId.of("Europe/Oslo")
    private val meldt = mutableListOf<Pair<String, () -> Unit>>()
    private fun TestScope.data(k: HjemmeKilde, ko: Array<String?> = arrayOf(null)) = HjemmeData(this, k,
        meldFeil = { t, _, _, prov -> meldt += t to prov }, lesKo = { ko[0] }, skrivKo = { ko[0] = it }, naa = { testScheduler.currentTime })
    private fun h(t: String, start: String, slutt: String, heldag: Boolean = false) =
        Hendelse(t, java.time.LocalDateTime.parse(start).atZone(oslo).toInstant(), java.time.LocalDateTime.parse(slutt).atZone(oslo).toInstant(), heldag, 0)

    // ---------- hvem som ser hva ----------

    @Test fun `bare Tor paa vanlig visning ser Huset og Sparing`() {
        assertTrue(visesHjemme("Tor", "auto"))
        assertFalse(visesHjemme("Elisabeth", "auto"))
        for (v in listOf("vegg", "eink")) for (n in listOf("Tor", "Elisabeth")) assertFalse(visesHjemme(n, v))
    }

    @Test fun `brukerbytte og utlogging tar bort alt, ogsaa svar som er underveis`() = runTest {
        val k = FalskKilde(); val d = data(k)
        d.hent()
        assertNotNull(d.ha); assertNotNull(d.sparing)
        k.treg = 1000
        val j = launch { d.hent(trykk = true) }
        runCurrent(); d.tom(); j.join()
        assertNull(d.ha); assertNull(d.sparing); assertEquals("", d.husetStatus)
    }

    // ---------- kalenderen ----------

    @Test fun `kalenderen viser resten av i dag og i morgen, uten det som er over`() {
        val naa = java.time.LocalDateTime.parse("2027-03-02T12:00").atZone(oslo).toInstant()
        val alle = listOf(h("Senere", "2027-03-05T10:00", "2027-03-05T11:00"), h("Tur", "2027-03-03T09:00", "2027-03-03T10:00"),
            h("Middag", "2027-03-02T17:00", "2027-03-02T18:00"), h("Over", "2027-03-02T08:00", "2027-03-02T09:00"),
            h("Ferie", "2027-03-01T00:00", "2027-03-03T00:00", true))
        val r = kommende(alle, naa, oslo)
        assertEquals(listOf("Ferie", "Middag", "Tur"), r.map { it.tittel })
        assertEquals(listOf("i dag", "17:00", "i morgen"), r.map { naarTekst(it, naa, oslo) })
        assertEquals(listOf("Senere"), kommende(alle.take(1), naa, oslo).map { it.tittel })
        assertTrue(kommende(emptyList(), naa, oslo).isEmpty())
    }

    // ---------- Huset ----------

    @Test fun `status og valg av lys, stovsuger og hoyttaler`() {
        val alle = listOf(HAEntitet("light.x", "on", "X", mapOf("brightness" to 128)), HAEntitet("light.y", "unavailable", "Y"),
            HAEntitet("media_player.død", "unavailable", "D"), HAEntitet("media_player.stue", "idle", "Stue"), HAEntitet("vacuum.v", "docked", "V", mapOf("battery_level" to 100)))
        assertEquals(listOf("light.x"), lysene(alle, HAStandard()).map { it.id })
        assertEquals(listOf("light.y"), lysene(alle, HAStandard(lys = listOf("light.y", "light.finnes_ikke"))).map { it.id })
        assertEquals("media_player.stue", hoyttaleren(alle, HAStandard())?.id)
        assertEquals("50 %", lysTekst(alle[0])); assertEquals("Utilgjengelig", lysTekst(alle[1]))
        assertEquals("I laderen · 100 %", stovTekst(stovsugeren(alle)!!))
        assertEquals("1 lys på", lysPaaTekst(alle)); assertEquals("Ingen lys på", lysPaaTekst(emptyList()))
    }

    @Test fun `et trykk paa et lys sier av eller paa, og vises med en gang`() = runTest {
        val k = FalskKilde(); val d = data(k); d.hent()
        d.veksleLys(d.lys[0])
        assertEquals("off", d.lys[0].state)
        advanceUntilIdle()
        assertEquals(listOf("light.turn_off light.a"), k.sendt)
        d.veksleLys(d.lys[1]); d.alleLysAv(); advanceUntilIdle()
        assertEquals("light.turn_off light.b", k.sendt.last())
        d.veksleLys(d.lys[2]); advanceUntilIdle()   // svarer ikke: ingenting sendes
        assertEquals(3, k.sendt.size)
    }

    @Test fun `en gammel status legges ikke over et nytt trykk`() = runTest {
        val k = FalskKilde(); val d = data(k); d.hent()
        k.treg = 500
        d.dra(HjemmeData.HUSET)
        runCurrent()
        d.veksleLys(d.lys[0]); advanceTimeBy(600)
        assertEquals("off", d.lys[0].state)
        advanceUntilIdle()
        assertEquals("off", d.lys[0].state); assertFalse(d.drar)
    }

    @Test fun `feiler et trykk, gaar lyset tilbake, og Prov igjen sender det samme`() = runTest {
        val k = FalskKilde(); val d = data(k); d.hent()
        k.feil = IOException("borte")
        d.veksleLys(d.lys[0]); advanceUntilIdle()
        assertEquals("on", d.lys[0].state); assertEquals("Home Assistant", meldt.single().first)
        assertEquals("Får ikke kontakt", d.husetStatus); assertTrue(k.sendt.isEmpty())
        k.feil = null
        meldt.single().second(); advanceUntilIdle()
        assertEquals(listOf("light.turn_off light.a"), k.sendt); assertEquals("off", d.lys[0].state); assertNull(d.haFeil)
    }

    @Test fun `stovsugerknappene er av til huset har svart`() = runTest {
        val k = FalskKilde(); val d = data(k); d.hent()
        d.stovsuger("start")
        assertTrue("vacuum" in d.iGang)
        advanceUntilIdle()
        assertFalse("vacuum" in d.iGang); assertTrue(stovAktiv(d.stovsuger!!.state))
    }

    @Test fun `huset hentes hoyst hvert minutt og sparingen hvert femte i de faste rundene`() = runTest {
        var ha = 0; var sp = 0
        val k = object : HjemmeKilde by FalskKilde() {
            override suspend fun haStatus(): JSONObject { ha++; return JSONObject().put("ikkeOppsatt", true) }
            override suspend fun sparing(): JSONObject { sp++; return JSONObject() }
        }
        val d = data(k)
        d.hent(); advanceTimeBy(30_000); d.hent(); advanceTimeBy(30_000); d.hent()
        assertEquals(2, ha); assertEquals(1, sp); assertEquals("Ikke koblet til", d.husetStatus)
        d.hent(trykk = true); assertEquals(3, ha); assertEquals(2, sp)
    }

    // ---------- Sparing ----------

    private fun mal(id: String, belop: Double = 10000.0, konto: String = "1", dato: String? = null) = Sparemal(id, "Mål $id", konto, belop, dato)

    @Test fun `sparestatus er prosent, aldri belop`() {
        val s = SparingData(listOf(Sparekonto("1", "Ferie", 6299.0)), emptyList())
        assertEquals("Mål a 62 %", sparingTekst(s, listOf(mal("a"))))
        assertEquals("Mål b 31 %", sparingTekst(s, listOf(mal("a", 100.0), mal("b", 20000.0))))
        assertEquals("Mål a er nådd", sparingTekst(s, listOf(mal("a", 100.0))))
        assertEquals("Ingen mål ennå", sparingTekst(s, emptyList())); assertEquals("", sparingTekst(null, listOf(mal("a"))))
    }

    @Test fun `vurderingen av et sparemaal er som paa iPhone`() {
        val idag = LocalDate.parse("2027-01-01")
        assertTrue(vurder(mal("a"), 10000.0, 0.0, idag).iRute)
        assertTrue(vurder(mal("a", dato = "2026-12-01"), 9000.0, 500.0, idag).tekst.startsWith("Fristen er passert"))
        assertTrue(vurder(mal("a", dato = "2027-12-31"), 0.0, 1000.0, idag).tekst.startsWith("I rute"))
        assertTrue(vurder(mal("a", dato = "2027-12-31"), 0.0, 100.0, idag).tekst.startsWith("Bak skjema"))
        assertEquals("Nås ca. juni 2027", vurder(mal("a"), 5000.0, 1000.0, idag).tekst)
        assertFalse(vurder(mal("a"), 5000.0, 0.0, idag).iRute)
    }

    @Test fun `trend og siste maaned regnes av historikken`() {
        val start = LocalDate.parse("2027-01-01")
        val hist = (0..20).map { Sparepunkt(start.plusWeeks(it.toLong()), 1000.0 * it, mapOf("1" to 500.0 * it)) }
        val s = SparingData(listOf(Sparekonto("1", "Ferie", 20000.0)), hist)
        assertEquals(4000.0, s.sisteManed, 0.01)
        assertEquals(1000.0 / 7 * 30.44, s.trend("alle"), 0.01); assertEquals(500.0 / 7 * 30.44, s.trend("1"), 0.01)
        assertEquals(25000.5, lesBelop("25 000,50")!!, 0.0); assertNull(lesBelop("mye"))
    }

    @Test fun `lagring skriver ikke over maal en annen har lagt til`() = runTest {
        val k = FalskKilde(); k.mal = listOf(mal("a")); val d = data(k); d.hent()
        k.mal = listOf(mal("a"), mal("fra-iphone"))
        d.lagreMal(mal("ny")); advanceUntilIdle()
        assertEquals(listOf("a", "fra-iphone", "ny"), k.mal.map { it.id })
        val angre = d.slettMal(mal("a")); assertEquals(listOf("fra-iphone", "ny"), d.mal.map { it.id })
        advanceUntilIdle(); assertEquals(listOf("fra-iphone", "ny"), k.mal.map { it.id })
        angre(); advanceUntilIdle(); assertEquals(listOf("a", "fra-iphone", "ny"), k.mal.map { it.id }); assertEquals(0, d.antallVenter)
    }

    @Test fun `et maal lagret uten nett overlever at appen lukkes`() = runTest {
        val k = FalskKilde(); val ko = arrayOf<String?>(null); val d = data(k, ko); d.hent()
        k.feil = IOException("borte")
        d.lagreMal(mal("ny")); advanceUntilIdle()
        assertEquals(listOf("ny"), d.mal.map { it.id }); assertEquals(1, d.antallVenter); assertEquals(1, meldt.size)
        k.feil = null
        val d2 = data(k, ko); d2.hent()
        assertEquals(listOf("ny"), k.mal.map { it.id }); assertEquals(0, d2.antallVenter)
        d2.tomAlt(); assertEquals("[]", ko[0])
    }
}
