package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReglerTest {
    private val iDag = LocalDate.of(2026, 3, 10)

    private fun o(
        navn: String = "O", intervall: Int = 7, sist: LocalDate? = null, hvem: Hvem = Hvem.BEGGE,
        pauset: Boolean = false, slettet: Boolean = false, maaneder: Set<Int> = emptySet(), tur: Person = Person.ANNA,
    ) = Oppgave("1", "r", navn, intervall, 1, hvem, sist, pauset, maaneder, tur, slettet)

    @Test fun regel1Forfall() {
        assertEquals(iDag, Regler.forfall(o(sist = null), iDag))
        assertEquals(LocalDate.of(2026, 3, 17), Regler.forfall(o(sist = iDag), iDag))
        assertNull(Regler.forfall(o(pauset = true), iDag))
        assertNull(Regler.forfall(o(slettet = true), iDag))
        assertNull(Regler.dagerIgjen(o(pauset = true), iDag))
        assertNull(Regler.dagerIgjen(o(slettet = true), iDag))
        assertEquals(0, Regler.dagerIgjen(o(sist = iDag.minusDays(7)), iDag))
        assertEquals(-3, Regler.dagerIgjen(o(sist = iDag.minusDays(10)), iDag))
    }

    @Test fun regel2EnFeriedag() {
        val ferier = listOf(Ferie(LocalDate.of(2026, 3, 14), LocalDate.of(2026, 3, 14)))
        assertEquals(LocalDate.of(2026, 3, 11), Regler.forfall(o(sist = LocalDate.of(2026, 3, 4)), iDag, ferier))
    }

    @Test fun regel2FlereDagerKjede() {
        val ferier = listOf(Ferie(LocalDate.of(2026, 3, 12), LocalDate.of(2026, 3, 14)))
        assertEquals(LocalDate.of(2026, 3, 15), Regler.forfall(o(sist = LocalDate.of(2026, 3, 5)), iDag, ferier))
    }

    @Test fun regel2OverlapTellerEnGang() {
        val ferier = listOf(
            Ferie(LocalDate.of(2026, 3, 11), LocalDate.of(2026, 3, 12)),
            Ferie(LocalDate.of(2026, 3, 12), LocalDate.of(2026, 3, 12)),
        )
        assertEquals(LocalDate.of(2026, 3, 13), Regler.forfall(o(sist = LocalDate.of(2026, 3, 5)), iDag, ferier))
    }

    @Test fun regel2DagerFoerSistGjortTellIkke() {
        val ferier = listOf(Ferie(LocalDate.of(2026, 3, 1), LocalDate.of(2026, 3, 9)))
        assertEquals(LocalDate.of(2026, 3, 17), Regler.forfall(o(sist = iDag), iDag, ferier))
    }

    @Test fun regel3Sesong() {
        val m = setOf(5, 6, 7)
        assertEquals(LocalDate.of(2026, 5, 1), Regler.forfall(o(maaneder = m, sist = LocalDate.of(2026, 3, 1)), iDag))
        assertEquals(LocalDate.of(2026, 5, 1), Regler.forfall(o(maaneder = m, sist = LocalDate.of(2026, 1, 1), intervall = 1), iDag))
        assertEquals(LocalDate.of(2026, 5, 1), Regler.forfall(o(maaneder = m, sist = null), iDag))
        assertEquals(LocalDate.of(2026, 5, 20), Regler.forfall(o(maaneder = m, sist = LocalDate.of(2026, 5, 13)), iDag))
        assertEquals(LocalDate.of(2026, 3, 12), Regler.forfall(o(sist = iDag.minusDays(5)), iDag))
    }

    @Test fun regel5Statustekster() {
        assertEquals("På pause", Regler.statusTekst(o(pauset = true), iDag))
        assertEquals("Aldri gjort", Regler.statusTekst(o(sist = null), iDag))
        assertEquals("I dag", Regler.statusTekst(o(sist = iDag.minusDays(7)), iDag))
        assertEquals("I morgen", Regler.statusTekst(o(sist = iDag.minusDays(6)), iDag))
        assertEquals("Om 3 dager", Regler.statusTekst(o(sist = iDag.minusDays(4)), iDag))
        assertEquals("1 dag over", Regler.statusTekst(o(sist = iDag.minusDays(8)), iDag))
        assertEquals("4 dager over", Regler.statusTekst(o(sist = iDag.minusDays(11)), iDag))
    }

    @Test fun regel6Rekkefolge() {
        val list = listOf(
            o("Ærlig", sist = iDag.minusDays(7)),
            o("Bjørn", sist = iDag.minusDays(7)),
            o("Anna", sist = iDag.minusDays(7)),
            o("Sei ikke nå", sist = iDag, intervall = 30),
            o("Sen", intervall = 30, sist = iDag.minusDays(31)),
        )
        assertEquals(listOf("Sen", "Anna", "Bjørn", "Ærlig"), Regler.aaGjore(list, iDag).map { it.navn })
    }

    @Test fun regel6BareEnPerson() {
        val a = o("A", hvem = Hvem.ANNENHVER, tur = Person.ANNA, sist = iDag.minusDays(9))
        val b = o("B", hvem = Hvem.ANNENHVER, tur = Person.BJORN, sist = iDag.minusDays(9))
        val c = o("C", hvem = Hvem.BEGGE, sist = iDag.minusDays(9))
        val d = o("D", hvem = Hvem.ANNA, sist = iDag.minusDays(9))
        val e = o("E", hvem = Hvem.BJORN, sist = iDag.minusDays(9))
        assertEquals(listOf("A", "C", "D"), Regler.aaGjore(listOf(a, b, c, d, e), iDag, Person.ANNA).map { it.navn })
        assertEquals(listOf("B", "C", "E"), Regler.aaGjore(listOf(a, b, c, d, e), iDag, Person.BJORN).map { it.navn })
        assertEquals(listOf("A", "B", "C", "D", "E"), Regler.aaGjore(listOf(a, b, c, d, e), iDag).map { it.navn })
    }

    @Test fun regel7PerDagOgSamlet() {
        val m = YearMonth.of(2026, 2)
        val g = listOf(
            Gjort("1", "o", Person.ANNA, LocalDate.of(2026, 2, 1)),
            Gjort("2", "o", Person.BJORN, LocalDate.of(2026, 2, 1)),
            Gjort("3", "o", Person.ANNA, LocalDate.of(2026, 2, 3)),
            Gjort("4", "o", Person.BJORN, LocalDate.of(2026, 1, 1)),
        )
        val per = Regler.perDag(g, m)
        assertEquals(28, per.size)
        assertEquals(Dag(1, 1, 1), per[0])
        assertEquals(Dag(3, 1, 0), per[2])
        assertEquals(0, per[27].bjorn)
        val s = Regler.samlet(g, m)
        assertEquals(Dag(1, 1, 1), s[0])
        assertEquals(Dag(2, 1, 1), s[1])
        assertEquals(Dag(3, 2, 1), s[2])
        assertEquals(Dag(28, 2, 1), s[27])
    }

    @Test fun regel2FeriedagMidtIIntervall() {
        val ferier = listOf(Ferie(LocalDate.of(2026, 3, 6), LocalDate.of(2026, 3, 6)))
        assertEquals(LocalDate.of(2026, 3, 13), Regler.forfall(o(sist = LocalDate.of(2026, 3, 5)), iDag, ferier))
    }

    @Test fun regel3OverTidOgDagensMaanedIkkeMed() {
        val m = setOf(3, 5)
        assertEquals(LocalDate.of(2026, 5, 1), Regler.forfall(o(maaneder = m, sist = LocalDate.of(2026, 3, 1), intervall = 1), LocalDate.of(2026, 4, 10)))
        assertEquals(LocalDate.of(2026, 5, 1), Regler.forfall(o(maaneder = m, sist = null), LocalDate.of(2026, 4, 10)))
    }

    @Test fun regel7FebruarOgDesember() {
        assertEquals(28, Regler.perDag(emptyList(), YearMonth.of(2026, 2)).size)
        assertEquals(29, Regler.perDag(emptyList(), YearMonth.of(2024, 2)).size)
        assertEquals(31, Regler.perDag(emptyList(), YearMonth.of(2026, 12)).size)
    }
}
