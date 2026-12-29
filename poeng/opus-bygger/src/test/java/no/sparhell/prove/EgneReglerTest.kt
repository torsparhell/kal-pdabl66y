package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class EgneReglerTest {
    private val iDag = LocalDate.of(2026, 12, 15)

    private fun oppgave(sist: LocalDate?, intervall: Int = 7, navn: String = "Test", hvem: Hvem = Hvem.BEGGE, tur: Person = Person.ANNA, maaneder: Set<Int> = emptySet()) =
        Oppgave(navn, "r", navn, intervall, hvem = hvem, sistGjort = sist, tur = tur, maaneder = maaneder)

    private fun des(dag: Int) = LocalDate.of(2026, 12, dag)

    @Test fun forfallUtenFerieOgSesong() {
        assertEquals(des(17), Regler.forfall(oppgave(des(10)), iDag))
        assertEquals(iDag, Regler.forfall(oppgave(null), iDag))
        assertNull(Regler.forfall(oppgave(des(10)).copy(pauset = true), iDag))
        assertNull(Regler.dagerIgjen(oppgave(des(10)).copy(slettet = true), iDag))
    }

    @Test fun ferieSkyverForfall() {
        val o = oppgave(des(1)) // forfall 8. uten ferie
        assertEquals(des(10), Regler.forfall(o, iDag, listOf(Ferie(des(3), des(4)))))
        assertEquals(des(9), Regler.forfall(o, iDag, listOf(Ferie(des(8), des(8)))))
        assertEquals(des(8), Regler.forfall(o, iDag, listOf(Ferie(des(9), des(12)))))
        // Dagen den ble gjort, teller ikke.
        assertEquals(des(9), Regler.forfall(o, iDag, listOf(Ferie(LocalDate.of(2026, 11, 20), des(2)))))
    }

    @Test fun ferieSomSkyverInnINyFerieOgOverlapp() {
        val o = oppgave(des(1))
        assertEquals(des(12), Regler.forfall(o, iDag, listOf(Ferie(des(9), des(10)), Ferie(des(7), des(8)))))
        assertEquals(des(12), Regler.forfall(o, iDag, listOf(Ferie(des(3), des(5)), Ferie(des(4), des(6)), Ferie(des(4), des(4)))))
    }

    @Test fun sesongFlytterTilNesteMaanedSomErMed() {
        val sommer = setOf(5, 6)
        assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(oppgave(null, maaneder = sommer), iDag))
        assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(oppgave(LocalDate.of(2026, 6, 1), maaneder = sommer), iDag))
        assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(oppgave(LocalDate.of(2026, 6, 28), maaneder = sommer), iDag))
        // Er måneden med, blir den stående over tiden.
        assertEquals(LocalDate.of(2026, 6, 8), Regler.forfall(oppgave(LocalDate.of(2026, 6, 1), maaneder = setOf(6, 12)), iDag))
        assertEquals("Om 17 dager", Regler.statusTekst(oppgave(null, maaneder = setOf(1)), iDag))
    }

    @Test fun statustekster() {
        fun tekst(dagerIgjen: Long) = Regler.statusTekst(oppgave(iDag.minusDays(7 - dagerIgjen)), iDag)
        assertEquals("I dag", tekst(0))
        assertEquals("I morgen", tekst(1))
        assertEquals("Om 2 dager", tekst(2))
        assertEquals("1 dag over", tekst(-1))
        assertEquals("2 dager over", tekst(-2))
        assertEquals("Aldri gjort", Regler.statusTekst(oppgave(null), iDag))
        assertEquals("På pause", Regler.statusTekst(oppgave(null).copy(pauset = true), iDag))
    }

    @Test fun aaGjoreSortererNorsk() {
        val sist = iDag.minusDays(8)
        val oppgaver = listOf("Åpne", "Ære", "Øse", "vaske", "Bade").map { oppgave(sist, navn = it) } +
            oppgave(iDag.minusDays(20), navn = "Åre") + oppgave(iDag, navn = "Ikke ennå")
        assertEquals(listOf("Åre", "Bade", "vaske", "Ære", "Øse", "Åpne"), Regler.aaGjore(oppgaver, iDag).map { it.navn })
    }

    @Test fun aaGjoreForEnPerson() {
        val oppgaver = listOf(
            oppgave(null, navn = "a"), oppgave(null, navn = "b", hvem = Hvem.ANNA), oppgave(null, navn = "c", hvem = Hvem.BJORN),
            oppgave(null, navn = "d", hvem = Hvem.ANNENHVER, tur = Person.ANNA), oppgave(null, navn = "e", hvem = Hvem.ANNENHVER, tur = Person.BJORN),
        )
        assertEquals(listOf("a", "b", "d"), Regler.aaGjore(oppgaver, iDag, Person.ANNA).map { it.navn })
        assertEquals(listOf("a", "c", "e"), Regler.aaGjore(oppgaver, iDag, Person.BJORN).map { it.navn })
    }

    @Test fun grafene() {
        val gjort = listOf(
            Gjort("1", "o", Person.ANNA, LocalDate.of(2027, 2, 1)), Gjort("2", "o", Person.BJORN, LocalDate.of(2027, 2, 1)),
            Gjort("3", "o", Person.ANNA, LocalDate.of(2027, 2, 28)), Gjort("4", "o", Person.ANNA, LocalDate.of(2026, 2, 3)),
        )
        val februar = YearMonth.of(2027, 2)
        val perDag = Regler.perDag(gjort, februar)
        assertEquals(28, perDag.size)
        assertEquals(Dag(1, 1, 1), perDag.first())
        assertEquals(Dag(2, 0, 0), perDag[1])
        assertEquals(Dag(2, 1, 1), Regler.samlet(gjort, februar)[1])
        assertEquals(Dag(28, 2, 1), Regler.samlet(gjort, februar).last())
        assertEquals("februar 2027", maanedsnavn(februar))
    }

    @Test fun maalerenKrymper() {
        assertEquals(1f, andelIgjen(oppgave(iDag, 10), iDag)!!, 0.001f)
        assertEquals(0.5f, andelIgjen(oppgave(iDag.minusDays(5), 10), iDag)!!, 0.001f)
        assertEquals(0f, andelIgjen(oppgave(iDag.minusDays(50), 10), iDag)!!, 0.001f)
        assertNull(andelIgjen(oppgave(iDag).copy(pauset = true), iDag))
    }
}
