package no.sparhell.hjem.rn

import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.runBlocking
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.io.IOException

// Broen til React Native på Android. Bare oppdiktede rader; ingenting her snakker med nettet.

/** En database i minnet, med samme svar som Supabase */
private class FalskNett : RadNett {
    override var innlogget = true
    var nede = false
    /** Raden serveren sier nei til */
    var nei: String? = null
    val rader = LinkedHashMap<String, Pair<Any, String>>()
    var tid = 0
    /** Kjøres rett før neste betingede skriving: en annen skjerm kommer imellom */
    var imellom: (() -> Unit)? = null
    val slettet = mutableListOf<String>()
    fun legg(id: String, v: String) { rader[id] = j(v) to "2026-01-01T00:00:%02dZ".format(++tid) }
    private fun sjekk() { if (nede) throw IOException("uten nett") }
    private fun rad(id: String) = rader[id]?.let { mapOf("id" to id, "data" to mapOf("v" to it.first), "updated_at" to it.second) }
    override suspend fun hent(id: String): List<Kart> { sjekk(); return if (id.startsWith("eq.")) listOfNotNull(rad(id.drop(3))) else rader.keys.filter { "\"$it\"" in id }.mapNotNull(::rad) }
    override suspend fun hentAlle(): List<Kart> { sjekk(); return rader.keys.mapNotNull(::rad) }
    override suspend fun skriv(id: String, v: Any, tid: String) { sjekk(); if (id == nei) throw no.sparhell.hjem.ApiFeil(403, "nei"); rader[id] = v to tid }
    override suspend fun skrivHvis(id: String, v: Any, tid: String, lest: String?): Boolean {
        sjekk(); imellom?.let { imellom = null; it() }
        if (rader[id]?.second != lest) return false
        rader[id] = v to tid; return true
    }
    override suspend fun slett(id: String) { sjekk(); slettet += id; rader.remove(id) }
}
private class Minne(var v: Kart? = null) : RadLager { override fun les() = v; override fun skriv(v: Kart) { this.v = Json.kart(Json.les(Json.tekst(v))) } }

@RunWith(AndroidJUnit4::class) @Config(sdk = [35])
class BroTest {
    private val nett = FalskNett()
    private val minne = Minne()
    private val sagt = mutableListOf<Kart>()
    private var profil = "Tor"
    private var lukket = 0
    private val hentet = mutableListOf<String>()
    private val lest = mutableListOf<String>()
    private var klokke = 0
    private lateinit var bro: RNBro

    private val telefon = object : RNTelefon {
        override val profil get() = this@BroTest.profil
        override val innlogget get() = nett.innlogget
        override val frakoblet: String? = null
        override val versjon = "1"
        override val kant: Kart = mapOf("topp" to 24.0)
        override val mork = false
        override val kodeinfo: Kart = emptyMap()
        val h = LinkedHashMap<String, Any?>()
        override fun husk(): Kart = h
        override fun husk(navn: String, verdi: String?) { h[navn] = verdi }
        override fun lukkSide() { lukket++ }
        override suspend fun velgDato(ms: Double) = if (ms > 0) ms + 1 else null
        override suspend fun rest(metode: String, tabell: String, valg: Map<String, String>): Any? { lest += tabell; return listOf(mapOf("id" to "1")) }
        override fun logg(sted: String, melding: String) {}
    }
    private val kilder = object : RNKilder {
        override suspend fun hent(navn: String): Any { hentet += navn; return listOf(mapOf("id" to navn)) }
        override suspend fun tabell(k: Tillatt.Kilde): Any { hentet += k.tabell; return emptyList<Any>() }
    }
    private fun lag() = RNBro(CoroutineScope(Dispatchers.Unconfined + Job()), telefon, nett, minne, kilder, { sagt += Json.kart(Json.les(it.toString()))!! },
        { "2027-01-01T00:00:%02dZ".format(++klokke) }, { e -> (if (e is IOException) "Ingen nett" else "Feil") to "x" }, {}, {})
    private fun hentAlt() = runBlocking { bro.rader.hentAlle { bro.taAndre(it) } }
    private fun si(s: String) = bro.ta(s)
    private fun svar(nr: Int) = sagt.last { it["type"] == "svar" && it["nr"] == nr.toDouble() }
    private val A = """{"id":"a","type":"klokke","x":0,"y":0,"b":1,"h":1}"""
    private val B = """{"id":"b","type":"vaer","x":1,"y":0,"b":1,"h":1}"""
    private val C = """{"id":"c","type":"liste","x":2,"y":0,"b":1,"h":1}"""
    private val VEGG = "hjem.prove.rn.vegg.gang.Tor.borte"

    @Before fun oppsett() {
        nett.legg("hjem.vegger.gang", """{"navn":"Gang","laget":"2026-12-28T00:00:00Z","enhet":"x"}""")
        nett.legg("hjem.vegger.gang.skjerm", """{"b":1100,"h":780}""")
        nett.legg("hjem.vegger.gang.valg", "\"rn\"")
        nett.legg(VEGG, "[$A]")
        bro = lag(); hentAlt(); si("""{"type":"start"}""")
    }

    @Test fun startGirVeggeneRadeneOgKantene() {
        val t = sagt.first { it["type"] == "tilstand" }
        assertEquals("android", t["enhet"]); assertEquals("Tor", t["profil"]); assertEquals(false, t["aapen"]); assertEquals("gang", t["vegg"])
        assertEquals(kl("""[{"id":"gang","navn":"Gang","vist":true,"b":1100,"h":780,"viser":"rn"}]"""), t["vegger"])
        assertEquals(kl("[$A]"), Json.kart(t["rader"])!![VEGG]); assertEquals(24.0, Json.kart(t["kant"])!!["topp"])
        assertTrue("ferske" in t["kan"] as List<*>)
    }

    @Test fun innloggingenGisAldriFraSeg() = assertFalse(sagt.any { m -> listOf("token", "access", "refresh", "apikey", "bearer").any { it in Json.tekst(m).lowercase() } })

    /** Ellers ville den første sendingen tatt bort resten av veggen på iPaden */
    @Test fun veggenUtenReactNativeRadBygggerPaaDetIpadenViser() {
        nett.legg("hjem.vegger.stue", """{"navn":"Stue","laget":"2026-12-28T01:00:00Z","enhet":"y"}""")
        nett.legg("hjem.vegger.stue.fliser", """[{"type":"brev","x":0,"y":0,"b":1,"h":2},{"type":"profil","x":2,"y":3,"b":1,"h":1}]""")
        nett.legg("hjem.vegger.bad", """{"navn":"Bad","laget":"2026-12-28T02:00:00Z","enhet":"z"}""")
        hentAlt(); si("""{"type":"start"}""")
        val r = Json.kart(sagt.last { it["type"] == "tilstand" }["rader"])!!
        assertEquals(kl("""[{"type":"brev","x":0,"y":0,"b":1,"h":2,"id":"brev"}]"""), r["hjem.prove.rn.vegg.stue.Tor.borte"])
        assertEquals(6, Json.kartliste(r["hjem.prove.rn.vegg.bad.Tor.borte"])!!.size)
        // Bare vist, aldri skrevet
        assertNull(nett.rader["hjem.prove.rn.vegg.stue.Tor.borte"])
    }

    @Test fun lagreUtenNettBlirLiggendeOgSendesSenereOgsaaEtterOmstart() {
        nett.nede = true
        si("""{"type":"lagre","id":"$VEGG","v":[$A,$B],"grunn":[$A]}""")
        assertEquals("ikkeLagret", sagt.last { it["type"] == "ikkeLagret" || it["type"] == "lagret" }["type"]); assertEquals(1, bro.rader.antallVenter)
        // Appen lukkes. En annen skjerm legger til c imens.
        nett.legg(VEGG, "[$A,$C]"); nett.nede = false
        bro = lag(); hentAlt()
        assertEquals(setOf("a", "b", "c"), Json.kartliste(nett.rader[VEGG]!!.first)!!.map { it["id"] }.toSet()); assertEquals(0, bro.rader.antallVenter)
    }

    @Test fun enAnnenSkjermKommerImellomLesingOgSkriving() {
        nett.imellom = { nett.legg(VEGG, "[$A,$C]") }
        si("""{"type":"lagre","id":"$VEGG","v":[$A,$B],"grunn":[$A]}""")
        assertEquals(setOf("a", "b", "c"), Json.kartliste(nett.rader[VEGG]!!.first)!!.map { it["id"] }.toSet())
        // Siden får vite om den som kom til
        assertEquals(3, Json.kartliste(sagt.last { it["type"] == "rad" && it["id"] == VEGG }["v"])!!.size)
    }

    @Test fun byttAvFlisErEnSkriving() {
        nett.legg(VEGG, "[$A,$B]"); hentAlt()
        si("""{"type":"lagre","id":"$VEGG","v":[$B,{"id":"n","type":"notat","x":0,"y":0,"b":1,"h":1}],"grunn":[$A,$B]}""")
        assertEquals(listOf("b", "n"), Json.kartliste(nett.rader[VEGG]!!.first)!!.map { it["id"] })
    }

    @Test fun ferskeLeserFraServerenOgFeilerUtenNett() {
        nett.legg(VEGG, "[$A,$B]")
        si("""{"type":"ferske","nr":7,"rader":["$VEGG","hjem.prove.rn.vegg.gang.Tor.naer"]}""")
        assertEquals(2, Json.kartliste(Json.kart(svar(7)["svar"])!![VEGG])!!.size); assertEquals(JSONObject.NULL, Json.kart(svar(7)["svar"])!!["hjem.prove.rn.vegg.gang.Tor.naer"])
        nett.nede = true
        si("""{"type":"ferske","nr":8,"rader":["$VEGG"]}"""); assertNotNull(svar(8)["feil"]); assertNull(svar(8)["svar"])
        nett.nede = false
        si("""{"type":"ferske","nr":9,"rader":["hjem.vegger.gang"]}"""); assertEquals("Ugyldig", svar(9)["feil"])
    }

    @Test fun kvitteringenFraIpadenKommerFram() {
        si("""{"type":"lagre","id":"hjem.rn.valg.sendt.gang","v":{"id":"s1","tid":1,"venter":{"$VEGG":["a"]}}}""")
        assertEquals("s1", Json.kart(nett.rader["hjem.rn.valg.sendt.gang"]!!.first)!!["id"])
        nett.legg("hjem.rn.valg.mottatt.gang", """{"id":"s1","tid":2}"""); hentAlt()
        assertEquals("s1", Json.kart(sagt.last { it["type"] == "rad" }["v"])!!["id"])
    }

    @Test fun favorittLagresOgFjernes() {
        val id = "hjem.prove.rn.fav.Tor.f1"
        si("""{"type":"lagre","id":"$id","v":{"id":"f1","type":"klokke","b":1,"h":1,"tid":1,"valg":{}}}"""); assertNotNull(nett.rader[id])
        si("""{"type":"slett","id":"$id"}"""); assertNull(nett.rader[id])
    }

    @Test fun andreRaderKanIkkeSkrives() {
        for (id in listOf("hjem.prove.rn", "hjem.tillatt", "hjem.vegger.gang", "sparemal", Rad.HENNES)) {
            si("""{"type":"lagre","nr":3,"id":"$id","v":{"x":1}}"""); assertEquals("Ikke tillatt", svar(3)["feil"])
            si("""{"type":"slett","nr":4,"id":"$id"}"""); assertEquals("Ikke tillatt", svar(4)["feil"])
        }
        assertTrue(nett.slettet.isEmpty()); assertNull(nett.rader["hjem.tillatt"]); assertNull(nett.rader[Rad.HENNES])
    }

    @Test fun visAlltidKanIkkeSlaasPaaHerfra() {
        si("""{"type":"lagre","id":"hjem.prove.rn.innhold.x","v":{"type":"epost","naarLaast":"alltid","post":{"id":"9"}}}""")
        assertNull(Json.kart(nett.rader["hjem.prove.rn.innhold.x"]!!.first)!!["naarLaast"])
        si("""{"type":"lagre","id":"$VEGG","v":[{"id":"a","type":"klokke","x":0,"y":0,"b":1,"h":1,"laast":"alltid"}]}""")
        assertNull(Json.kartliste(nett.rader[VEGG]!!.first)!![0]["laast"])
        si("""{"type":"lagre","id":"hjem.prove.rn.innhold.x","v":{"type":"epost","naarLaast":"skjul"}}""")
        assertEquals("skjul", Json.kart(nett.rader["hjem.prove.rn.innhold.x"]!!.first)!!["naarLaast"])
    }

    // ---------- sperren ----------

    @Test fun elisabethFaarBareDetHunHarTilgangTil() {
        profil = "Elisabeth"
        si("""{"type":"abonner","kilder":["vaer","hus","handleliste","post","penger","helse.sovn","elisabeth.vaner","loft.okter"]}""")
        assertEquals(setOf("vaer", "handleliste"), hentet.toSet())
        assertEquals("mangler", sagt.last { it["navn"] == "hus" }["status"])
        // Tor slår på huset og av været, fra iPhonen sin
        nett.legg(Rad.HENNES, """{"paa":["hus"],"av":["vaer"]}"""); hentet.clear(); hentAlt()
        assertEquals(setOf("hus", "handleliste"), hentet.toSet()); assertEquals("mangler", sagt.last { it["navn"] == "vaer" }["status"])
    }
    @Test fun postPengerHelseOgElisabethsEgneHentesAldriForNoen() {
        nett.legg("hjem.tillatt", """{"kilder":{"elisabeth.vaner":{"tabell":"vaner_data","valg":{}},"lure":{"tabell":"vaner_data","valg":{}},"mat":{"tabell":"mat_dager","valg":{}},"bilag":{"tabell":"b","valg":{},"vern":"penger"},"moter":{"tabell":"mote_moter","valg":{"select":"id"},"kunTor":true}},"tabeller":["vaner_data","mote_moter"]}""")
        nett.legg(Rad.HENNES, """{"paa":["post","penger","elisabeth.vaner","lure"]}""")
        for (p in listOf("Tor", "Elisabeth")) {
            profil = p; hentet.clear(); hentAlt()
            si("""{"type":"abonner","kilder":["post","postantall","penger","pengeframdrift","formueretning","bilag","elisabeth.vaner","elisabeth","lure","mat","helse.vekt","epost:1:2","moter"]}""")
            assertEquals(if (p == "Tor") listOf("mote_moter") else emptyList(), hentet)
            si("""{"type":"rest","nr":5,"metode":"GET","tabell":"vaner_data","valg":{}}"""); assertEquals("Ikke tillatt", svar(5)["feil"])
            si("""{"type":"abonner","kilder":[]}""")
        }
    }
    /** Siden ber om kildene på nytt hver gang den tegner. Uten dette gikk siden og appen i ring til appen stoppet (28.12.2026). */
    @Test fun sammeSvarSendesBareEnGang() {
        repeat(50) { si("""{"type":"abonner","kilder":["post","finnesIkke","huskeliste"]}"""); si("""{"type":"abonner","kilder":["huskeliste"]}""") }
        for (n in listOf("post", "finnesIkke")) assertEquals(1, sagt.count { it["navn"] == n })
        assertEquals(listOf("henter", "klar"), sagt.filter { it["navn"] == "huskeliste" }.map { it["status"] })
        // Ny start av siden: den har ingenting og får alt igjen
        si("""{"type":"start"}"""); si("""{"type":"abonner","kilder":["huskeliste","post"]}"""); assertEquals(2, sagt.count { it["navn"] == "post" })
    }
    @Test fun bareLesingAvTabeller() {
        si("""{"type":"rest","nr":1,"metode":"GET","tabell":"gjory_rom","valg":{"select":"*"}}"""); assertNotNull(svar(1)["svar"])
        for (m in listOf("POST", "PATCH", "DELETE")) { si("""{"type":"rest","nr":2,"metode":"$m","tabell":"gjory_rom","valg":{"id":"eq.1"}}"""); assertEquals("Ikke tillatt", svar(2)["feil"]) }
        si("""{"type":"rest","nr":3,"metode":"GET","tabell":"hjem_liste","valg":{"select":"*,config(*)"}}"""); assertEquals("Ikke tillatt", svar(3)["feil"])
        si("""{"type":"rest","nr":4,"metode":"GET","tabell":"hjem_innstillinger","valg":{}}"""); assertEquals("Ikke tillatt", svar(4)["feil"])
        assertEquals(listOf("gjory_rom"), lest)
    }

    @Test fun datoen() { si("""{"type":"dato","nr":2,"verdi":1000}"""); assertEquals(1001.0, svar(2)["svar"]); si("""{"type":"dato","nr":77,"verdi":-1}"""); assertFalse(sagt.any { it["nr"] == 77.0 }) }
    @Test fun lukkSideOgHusk() {
        si("""{"type":"husk","navn":"telefon","verdi":"{}"}"""); si("""{"type":"dybde","n":2}"""); si("""{"type":"lukkSide"}""")
        assertEquals(1, lukket); assertEquals(2, bro.dybde); assertEquals("{}", telefon.husk()["telefon"])
        si("ikke json"); si("[]"); si("""{"type":"finnesIkke","nr":6}"""); assertEquals("ukjent", svar(6)["feil"])
    }
    @Test fun enAvvistRadStopperIkkeDeAndre() {
        hentAlt(); nett.nei = "hjem.prove.rn.fav.Tor.a"
        si("""{"type":"lagre","id":"hjem.prove.rn.fav.Tor.a","v":{"id":"a"}}"""); si("""{"type":"lagre","id":"hjem.prove.rn.fav.Tor.b","v":{"id":"b"}}""")
        assertNotNull(nett.rader["hjem.prove.rn.fav.Tor.b"]); assertNull(nett.rader["hjem.prove.rn.fav.Tor.a"]); assertEquals("ikkeLagret", sagt.last { it["type"] in listOf("lagret", "ikkeLagret") }["type"])
        nett.nei = null; si("""{"type":"proevIgjen"}"""); assertNotNull(nett.rader["hjem.prove.rn.fav.Tor.a"]); assertEquals(0, bro.rader.antallVenter)
    }
    @Test fun utloggingTommerAlt() { bro.tomAlt(); assertTrue(bro.rader.rader.isEmpty()); assertFalse("klokke" in Json.tekst(minne.v)) }
}
