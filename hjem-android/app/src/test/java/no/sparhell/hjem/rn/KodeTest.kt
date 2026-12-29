package no.sparhell.hjem.rn

import android.util.Base64
import androidx.test.ext.junit.runners.AndroidJUnit4
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config
import java.io.File

/** Koden over nett: kontrollen, prøvestarten og veien tilbake til koden som fulgte med */
@RunWith(AndroidJUnit4::class) @Config(sdk = [35])
class KodeTest {
    private val mappe = File(System.getProperty("java.io.tmpdir"), "rnkode-${System.nanoTime()}").also { it.mkdirs() }
    private val lager = prove()
    private val logg = mutableListOf<String>()
    private val nett = HashMap<String, ByteArray>()
    private var hentet = 0
    private class Vert : RNVert { override val motor = "a1"; override var kode: String? = null; var starter = 0; override fun start() { starter++ }; var omstarter = 0; override fun omstart() { omstarter++ } }
    private var vert = Vert()
    @After fun rydd() { mappe.deleteRecursively() }

    private fun fil(tegn: Char): Pair<String, ByteArray> { val d = RNKode.HODE.toByteArray() + Base64.encode(ByteArray(3000) { tegn.code.toByte() }, Base64.DEFAULT); return RNKode.sum(d) to d }
    private fun utgave(sha: String, bro: Int = RNKode.BRO, motor: String = "a1", plattform: String? = "android", kode: String = "https://x/$sha") =
        """{${if (plattform == null) "" else "\"plattform\":\"$plattform\","}"kode":"$kode","sha":"$sha","motor":"$motor","bro":$bro}"""
    private fun rad(vararg u: String, ios: String = "") = Json.les("""{"v":{$ios"android":{"utgaver":[${u.joinToString(",")}]}}}""")
    /** En ny start av appen: ny vert, samme lager */
    private fun medKode(versjon: String = "1", f: suspend (RNKode) -> Unit) = runBlocking {
        val jobb = Job(); vert = Vert()
        val k = RNKode(lager, mappe, vert, CoroutineScope(Dispatchers.Default + jobb), { a -> hentet++; nett[a] ?: throw java.io.IOException("404") }, { s, m -> logg += "$s $m" }, Dispatchers.Default)
        k.start(versjon); f(k); jobb.cancel()
    }
    private suspend fun vent(f: () -> Boolean) { for (i in 0..200) { if (f()) return; delay(10) }; throw AssertionError("kom aldri: $logg") }

    @Test fun nyKodeGjelderFraNesteStart() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> assertNull(vert.kode); k.oppe(); hent(k, sha); assertNull(vert.kode); assertEquals(1, vert.starter) }
        medKode { k -> assertEquals("$sha.hbc", File(vert.kode!!).name); assertEquals(3000, File(vert.kode!!).length().toInt()); k.oppe(); assertEquals(sha, k.iBruk); k.ta(rad(utgave(sha))); assertEquals(1, hentet) }
        // Ny versjon av appen begynner med koden som fulgte med
        medKode("2") { k -> assertEquals("innebygd", k.iBruk) }
    }
    private suspend fun hent(k: RNKode, sha: String) { k.ta(rad(utgave(sha))); vent { logg.any { "gjelder fra neste start: ${sha.take(12)}" in it } } }
    @Test fun feilShaBrukesAldri() {
        val (sha, _) = fil('x'); nett["https://x/$sha"] = fil('y').second
        medKode { k -> k.ta(rad(utgave(sha))); vent { logg.any { "stemmer ikke" in it } }; assertEquals("innebygd", k.iBruk) }
    }
    @Test fun koden_til_iphone_brukes_aldri() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k ->
            k.ta(Json.les("""{"v":{"kode":"https://x/$sha","sha":"$sha","motor":"a1","bro":1,"utgaver":[${utgave(sha)}]}}"""))
            k.ta(rad(utgave(sha, plattform = null), utgave(sha, plattform = "ios"), utgave(sha, motor = "f272d8d119aa"), utgave(sha, motor = "a2"), utgave(sha, bro = RNKode.BRO + 1), utgave(sha, kode = "http://x/$sha")))
            delay(100); assertEquals(0, hentet); assertEquals("innebygd", k.iBruk)
        }
        // Riktig merket, men innholdet er JavaScript for iPhone
        val js = "var a = 1;".repeat(500).toByteArray(); val s = RNKode.sum(js); nett["https://x/$s"] = js
        medKode { k -> k.ta(rad(utgave(s))); vent { logg.any { "ikke laget for Android" in it } }; assertEquals("innebygd", k.iBruk) }
    }
    @Test fun kodeSomKrasjerToGangerVedStartTasUt() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> k.oppe(); hent(k, sha) }
        repeat(2) { medKode { k -> assertEquals(sha, k.iBruk) } }   // appen dør før siden er oppe
        medKode { k -> assertEquals("innebygd", k.iBruk); assertFalse(k.stoppet); k.ta(rad(utgave(sha))); delay(80); assertEquals("innebygd", k.iBruk); assertEquals(1, hentet) }
    }
    @Test fun feilFoerSidenErTegnetStarterAppenPaaNyttOgSaaTilbake() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> k.oppe(); hent(k, sha) }
        repeat(2) { medKode { k -> assertEquals(sha, k.iBruk); k.feilet(true); k.feilet(true); k.lukket(); assertEquals(1, vert.omstarter); assertFalse(k.stoppet) } }
        medKode { k ->
            assertEquals("innebygd", k.iBruk); assertTrue(logg.any { "kom ikke i gang" in it })
            // Den innebygde feiler også: stopper med «Prøv igjen», aldri i ring
            k.feilet(true); assertTrue(k.stoppet); assertEquals(0, vert.omstarter); k.provIgjen(); assertEquals(1, vert.omstarter)
        }
        medKode { k -> assertFalse(k.stoppet); k.oppe(); k.feilet(false); assertFalse(k.stoppet) }
    }
    @Test fun skadetFilPaaTelefonenGirDenInnebygde() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> hent(k, sha); k.oppe() }
        File(mappe, "$sha.hbc").appendText("skade")
        medKode { k -> assertEquals("innebygd", k.iBruk) }
    }
    @Test fun radenSlettetGirDenInnebygde() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> hent(k, sha); k.oppe() }
        medKode { k -> assertEquals(sha, k.iBruk); k.oppe(); k.ta(null) }
        medKode { k -> assertEquals("innebygd", k.iBruk) }
    }
    @Test fun lukketFoerDenErOppeTellerIkkeSomFeil() { repeat(4) { medKode { k -> assertFalse(k.stoppet); k.lukket() } } }
    @Test fun innebygdSomKrasjerToGangerStopper() {
        medKode { }; medKode { }; medKode { k -> assertTrue(k.stoppet); assertEquals(0, vert.starter); k.provIgjen(); assertFalse(k.stoppet); assertEquals(1, vert.starter) }
    }
    @Test fun omstartIBakgrunnenProvesIgjenNaarSidenErFramme() {
        val (sha, d) = fil('x'); nett["https://x/$sha"] = d
        medKode { k -> k.framme(); assertEquals(0, vert.omstarter); k.oppe(); hent(k, sha) }
        medKode { k -> k.feilet(dod = true); assertTrue(k.starterOm); assertEquals(1, vert.omstarter); k.framme(); assertEquals(2, vert.omstarter) }
    }
}
