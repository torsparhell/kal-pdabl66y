package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReglerTest {
    private val iDag = LocalDate.of(2026, 12, 10)
    private fun o(navn: String = "A", intervall: Int = 7, sist: LocalDate? = iDag, hvem: Hvem = Hvem.BEGGE, maaneder: Set<Int> = emptySet()) =
        Oppgave(navn, "r", navn, intervall, hvem = hvem, sistGjort = sist, maaneder = maaneder)

    @Test fun forfallOgPause() {
        assertEquals(iDag, Regler.forfall(o(sist = null), iDag))
        assertEquals(iDag.plusDays(7), Regler.forfall(o(), iDag))
        assertNull(Regler.forfall(o().copy(pauset = true), iDag))
        assertNull(Regler.forfall(o().copy(slettet = true), iDag))
    }

    @Test fun ferieSkyverOgOverlappTellerEnGang() {
        val ferier = listOf(Ferie(iDag.plusDays(6), iDag.plusDays(8)), Ferie(iDag.plusDays(7), iDag.plusDays(9)))
        assertEquals(iDag.plusDays(11), Regler.forfall(o(), iDag, ferier))
    }

    @Test fun sesong() {
        val sommer = setOf(5, 6, 7, 8, 9)
        val mai = LocalDate.of(2027, 5, 1)
        assertEquals(mai, Regler.forfall(o(sist = LocalDate.of(2026, 9, 1), maaneder = sommer), iDag))
        assertEquals(mai, Regler.forfall(o(sist = null, maaneder = sommer), iDag))
    }

    @Test fun statustekster() {
        fun tekst(dager: Long) = Regler.statusTekst(o(sist = iDag.minusDays(7 - dager)), iDag)
        assertEquals("I dag", tekst(0))
        assertEquals("I morgen", tekst(1))
        assertEquals("Om 3 dager", tekst(3))
        assertEquals("1 dag over", tekst(-1))
        assertEquals("4 dager over", tekst(-4))
        assertEquals("Aldri gjort", Regler.statusTekst(o(sist = null), iDag))
    }

    @Test fun norskRekkefolgeOgPerson() {
        val liste = listOf(o("Åre", sist = null), o("Øse", sist = null), o("Ære", sist = null), o("Zink", sist = null))
        assertEquals(listOf("Zink", "Ære", "Øse", "Åre"), Regler.aaGjore(liste, iDag).map { it.navn })
        val tur = o("T", sist = null, hvem = Hvem.ANNENHVER).copy(tur = Person.BJORN)
        assertEquals(0, Regler.aaGjore(listOf(tur), iDag, Person.ANNA).size)
        assertEquals(1, Regler.aaGjore(listOf(tur), iDag, Person.BJORN).size)
    }

    @Test fun grafer() {
        val gjort = listOf(Gjort("1", "a", Person.ANNA, LocalDate.of(2026, 2, 1)), Gjort("2", "a", Person.BJORN, LocalDate.of(2026, 2, 3)))
        val februar = YearMonth.of(2026, 2)
        assertEquals(28, Regler.perDag(gjort, februar).size)
        assertEquals(Dag(3, 0, 1), Regler.perDag(gjort, februar)[2])
        assertEquals(Dag(28, 1, 1), Regler.samlet(gjort, februar).last())
    }
}
