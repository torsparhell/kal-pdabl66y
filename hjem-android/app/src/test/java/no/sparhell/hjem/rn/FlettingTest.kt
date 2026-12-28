package no.sparhell.hjem.rn

import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.annotation.Config

internal fun j(s: String) = Json.les(s)!!
internal fun k(s: String) = Json.kart(j(s))!!
internal fun kl(s: String) = Json.kartliste(j(s))!!

/** De samme prøvene som FlettingTester i tester/Tester/Hjem/VeggTester.swift */
@RunWith(AndroidJUnit4::class) @Config(sdk = [35])
class FlettingTest {
    private fun flis(id: String, x: Int, y: Int, b: Int = 1, h: Int = 1): Kart = k("""{"id":"$id","type":"$id","x":$x,"y":$y,"b":$b,"h":$h}""")
    private fun plass(l: List<Kart>, id: String) = l.first { it["id"] == id }.let { f -> listOf("x", "y", "b", "h").map { (f[it] as Double).toInt() } }
    private fun ider(l: List<Kart>) = l.map { it["id"] }

    @Test fun trykkFraToSkjermerBeholdes() {
        val ut = Fletting.flett(k("""{"logg":[{"id":"a","n":1}]}"""), k("""{"logg":[{"id":"a","n":1},{"id":"b","n":1}]}"""), k("""{"logg":[{"id":"a","n":1},{"id":"c","n":1}]}"""))
        assertEquals(setOf("a", "b", "c"), ider(Json.kartliste(ut["logg"])!!).toSet())
    }
    @Test fun toNyeFliserSamtidigBeholdesOgLiggerIkkeOppaaHverandre() {
        val g = listOf(flis("a", 0, 0)); val ut = Fletting.flettVegg(g, g + flis("b", 1, 0), g + flis("c", 1, 0, 2, 2))
        assertEquals(setOf("a", "b", "c"), ider(ut).toSet()); assertEquals(listOf(1, 0, 1, 1), plass(ut, "b")); assertEquals(listOf(0, 1, 2, 2), plass(ut, "c"))
    }
    @Test fun plassenFolgerFlisaSomEtt() = assertEquals(listOf(2, 0, 1, 1), plass(Fletting.flettVegg(listOf(flis("a", 0, 0)), listOf(flis("a", 2, 0)), listOf(flis("a", 0, 3))), "a"))
    @Test fun tattBortHerOgFlyttetEnAnnenDer() {
        val ut = Fletting.flettVegg(listOf(flis("a", 0, 0), flis("b", 1, 0)), listOf(flis("b", 1, 0)), listOf(flis("a", 0, 0), flis("b", 2, 2)))
        assertEquals(listOf("b"), ider(ut)); assertEquals(listOf(2, 2, 1, 1), plass(ut, "b"))
    }
    @Test fun avkryssingerSlaasSammenFeltForFelt() = assertEquals(k("""{"kryss":{"x":1,"y":2,"z":3}}"""), Fletting.flett(k("""{"kryss":{"x":1}}"""), k("""{"kryss":{"x":1,"y":2}}"""), k("""{"kryss":{"x":1,"z":3}}""")))
    @Test fun slettetHerBlirBorte() {
        assertEquals(k("""{"a":1}"""), Fletting.flett(k("""{"a":1,"b":2}"""), k("""{"a":1}"""), k("""{"a":1,"b":2}""")))
        assertEquals(k("""{"rader":[]}"""), Fletting.flett(k("""{"rader":[{"id":"1","t":"x"}]}"""), k("""{"rader":[]}"""), k("""{"rader":[{"id":"1","t":"x"}]}""")))
    }
    @Test fun detSomErEndretHerVinnerIDetSammeFeltet() = assertEquals(k("""{"navn":"b","farge":"g"}"""), Fletting.flett(k("""{"navn":"a","farge":"r"}"""), k("""{"navn":"b","farge":"r"}"""), k("""{"navn":"c","farge":"g"}""")))
    @Test fun lageretDypt() = assertEquals(k("""{"dager":{"1":{"rett":"c"},"2":{"rett":"b"}}}"""), Fletting.flett(k("""{"dager":{"1":{"rett":"a"}}}"""), k("""{"dager":{"1":{"rett":"a"},"2":{"rett":"b"}}}"""), k("""{"dager":{"1":{"rett":"c"}}}""")))
    @Test fun vanligeListerErstattes() = assertEquals(k("""{"v":[1,2,3]}"""), Fletting.flett(k("""{"v":[1,2]}"""), k("""{"v":[1,2,3]}"""), k("""{"v":[1,2]}""")))
    @Test fun byttetHerOgNyFlisDer() {
        // Full vegg: a byttes ut med n her, mens b flyttes der. Begge gjelder.
        val g = listOf(flis("a", 0, 0), flis("b", 1, 0)); val ut = Fletting.flettVegg(g, listOf(flis("b", 1, 0), flis("n", 0, 0)), listOf(flis("a", 0, 0), flis("b", 2, 0)))
        assertEquals(setOf("b", "n"), ider(ut).toSet()); assertEquals(listOf(0, 0, 1, 1), plass(ut, "n")); assertEquals(listOf(2, 0, 1, 1), plass(ut, "b"))
    }
}
