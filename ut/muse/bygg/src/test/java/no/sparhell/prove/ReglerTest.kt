package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class ReglerTest {
    private fun o(id: String, sist: LocalDate? = null, intervall: Int = 7, maaneder: Set<Int> = emptySet(), pauset: Boolean = false) =
        Oppgave(id, "r", id, intervall, 1, Hvem.BEGGE, sist, pauset = pauset, maaneder = maaneder)

    @Test fun forfallNullOgI_Dag() {
        val d = LocalDate.of(2026, 1, 15)
        assertNull(Regler.forfall(o("a", pauset = true), d))
        assertEquals(d, Regler.forfall(o("a", null), d))
        assertEquals(LocalDate.of(2026, 1, 22), Regler.forfall(o("a", d), d))
    }

    @Test fun ferieSkyver() {
        val sist = LocalDate.of(2026, 1, 1)
        val ferie = listOf(Ferie(LocalDate.of(2026, 1, 8), LocalDate.of(2026, 1, 9)))
        // grunnforfall 8. jan, ferie 8-9 -> 10. jan
        assertEquals(LocalDate.of(2026, 1, 10), Regler.forfall(o("a", sist, 7), LocalDate.of(2026, 1, 5), ferie))
    }

    @Test fun ferieOverlappOgKjede() {
        val sist = LocalDate.of(2026, 1, 1)
        val ferier = listOf(
            Ferie(LocalDate.of(2026, 1, 8), LocalDate.of(2026, 1, 10)),
            Ferie(LocalDate.of(2026, 1, 9), LocalDate.of(2026, 1, 11))
        )
        // feriedager 8,9,10,11 = 4 -> 12. jan
        assertEquals(LocalDate.of(2026, 1, 12), Regler.forfall(o("a", sist, 7), LocalDate.of(2026, 1, 5), ferier))
    }

    @Test fun sesongFlyttes() {
        val sist = LocalDate.of(2026, 3, 1)
        // forfall 8. mars, sesong april-juni -> 1. april
        assertEquals(LocalDate.of(2026, 4, 1), Regler.forfall(o("a", sist, 7, maaneder = setOf(4, 5, 6)), LocalDate.of(2026, 3, 5)))
    }

    @Test fun sesongOverTid() {
        val sist = LocalDate.of(2026, 6, 1)
        // forfall 8. juni (sesong), i dag 5. august (ikke sesong) -> 1. mai 2027
        assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(o("a", sist, 7, maaneder = setOf(5, 6, 7)), LocalDate.of(2026, 8, 5)))
    }

    @Test fun statusOgDager() {
        val d = LocalDate.of(2026, 1, 15)
        assertEquals("Aldri gjort", Regler.statusTekst(o("a", null), d))
        assertEquals("I morgen", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 9), d))
        assertEquals("Om 5 dager", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 13), d))
        assertEquals("1 dag over", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 7), d))
        assertEquals("2 dager over", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 6), d))
        assertEquals(-2, Regler.dagerIgjen(o("a", LocalDate.of(2026, 1, 7), 6), d))
        assertEquals("På pause", Regler.statusTekst(o("a", pauset = true), d))
        assertNull(Regler.dagerIgjen(o("a", pauset = true), d))
    }

    @Test fun aaGjoreSorteringOgFilter() {
        val d = LocalDate.of(2026, 1, 15)
        val liste = listOf(
            Oppgave("1", "r", "Åpen", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 10)),
            Oppgave("2", "r", "Zebra", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 13)),
            Oppgave("3", "r", "Æble", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 13)),
            Oppgave("4", "r", "Annas", 1, 1, Hvem.ANNA, LocalDate.of(2026, 1, 14)),
            Oppgave("5", "r", "Bjørns", 1, 1, Hvem.BJORN, LocalDate.of(2026, 1, 14)),
            Oppgave("6", "r", "Omgang", 1, 1, Hvem.ANNENHVER, LocalDate.of(2026, 1, 14), tur = Person.BJORN)
        )
        assertEquals(listOf("Åpen", "Zebra", "Æble", "Annas", "Bjørns", "Omgang"), Regler.aaGjore(liste, d).map { it.navn })
        assertEquals(listOf("Åpen", "Zebra", "Æble", "Annas"), Regler.aaGjore(liste, d, bare = Person.ANNA).map { it.navn })
    }

    @Test fun perDagOgSamlet() {
        val ym = YearMonth.of(2026, 2)
        val gjort = listOf(
            Gjort("1", "x", Person.ANNA, LocalDate.of(2026, 2, 1)),
            Gjort("2", "x", Person.BJORN, LocalDate.of(2026, 2, 1)),
            Gjort("3", "x", Person.ANNA, LocalDate.of(2026, 2, 3))
        )
        assertEquals(28, Regler.perDag(gjort, ym).size)
        assertEquals(Dag(1, 1, 1), Regler.perDag(gjort, ym).first())
        assertEquals(Dag(3, 2, 1), Regler.samlet(gjort, ym)[2])
    }
}
