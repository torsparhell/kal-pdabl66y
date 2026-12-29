package no.sparhell.prove
import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.*
import org.junit.Test

class SkjultReglerTest {
    private val d = LocalDate.of(2027, 1, 20)
    private fun o(sist: LocalDate? = d.minusDays(7), int: Int = 7, m: Set<Int> = emptySet(), hvem: Hvem = Hvem.BEGGE, navn: String = "x", id: String = navn, tur: Person = Person.ANNA, pause: Boolean = false, slettet: Boolean = false) =
        Oppgave(id, "r", navn, int, 1, hvem, sist, pause, m, tur, slettet)
    @Test fun r1_vanlig() { assertEquals(d, Regler.forfall(o(), d)); assertEquals(d, Regler.forfall(o(null), d)); assertNull(Regler.forfall(o(pause = true), d)); assertNull(Regler.forfall(o(slettet = true), d)) }
    @Test fun r2_ferie() = assertEquals(d.plusDays(3), Regler.forfall(o(), d, listOf(Ferie(d.minusDays(5), d.minusDays(3)))))
    @Test fun r2_ferie_skyver_inn_i_ny_ferie() = assertEquals(d.plusDays(4), Regler.forfall(o(), d, listOf(Ferie(d.minusDays(2), d.minusDays(1)), Ferie(d.plusDays(1), d.plusDays(2)))))
    @Test fun r2_overlapp_teller_en_gang() = assertEquals(d.plusDays(3), Regler.forfall(o(), d, listOf(Ferie(d.minusDays(5), d.minusDays(4)), Ferie(d.minusDays(4), d.minusDays(3)))))
    @Test fun r2_ferie_foer_sist_gjort() = assertEquals(d, Regler.forfall(o(), d, listOf(Ferie(d.minusDays(20), d.minusDays(7)))))
    @Test fun r3_sesong() { assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(o(m = setOf(5, 6)), d)); assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(o(null, m = setOf(5, 6)), d)) }
    @Test fun r3_sesong_over_tiden() = assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(o(LocalDate.of(2026, 8, 1), m = setOf(5, 6, 7, 8)), d))
    @Test fun r3_sesong_over_aarsskiftet() = assertEquals(LocalDate.of(2028, 1, 1), Regler.forfall(o(LocalDate.of(2027, 1, 28), m = setOf(1)), LocalDate.of(2027, 2, 10)))
    @Test fun r4_r5_tekst() {
        fun t(dager: Long) = Regler.statusTekst(o(d.minusDays(7 - dager)), d)
        assertEquals(listOf("3 dager over", "1 dag over", "I dag", "I morgen", "Om 2 dager"), listOf(t(-3), t(-1), t(0), t(1), t(2)))
        assertEquals("På pause", Regler.statusTekst(o(pause = true), d)); assertEquals("Aldri gjort", Regler.statusTekst(o(null), d)); assertEquals(-3, Regler.dagerIgjen(o(d.minusDays(10)), d))
    }
    @Test fun r6_rekkefolge() {
        val l = listOf(o(navn = "Åpne"), o(navn = "Ærlig"), o(navn = "Zoo"), o(navn = "Ørken"), o(d.minusDays(9), navn = "Først"), o(d, navn = "Ikke"))
        assertEquals(listOf("Først", "Zoo", "Ærlig", "Ørken", "Åpne"), Regler.aaGjore(l, d).map { it.navn })
    }
    @Test fun r6_bare_en() {
        val l = listOf(o(navn = "a"), o(navn = "b", hvem = Hvem.BJORN), o(navn = "c", hvem = Hvem.ANNENHVER, tur = Person.BJORN), o(navn = "d", hvem = Hvem.ANNENHVER), o(navn = "e", hvem = Hvem.ANNA))
        assertEquals(listOf("a", "d", "e"), Regler.aaGjore(l, d, Person.ANNA).map { it.navn }); assertEquals(listOf("a", "b", "c"), Regler.aaGjore(l, d, Person.BJORN).map { it.navn })
    }
    @Test fun r7_grafer() {
        val g = listOf(Gjort("1", "x", Person.ANNA, LocalDate.of(2028, 2, 1)), Gjort("2", "x", Person.BJORN, LocalDate.of(2028, 2, 1)), Gjort("3", "x", Person.ANNA, LocalDate.of(2028, 2, 29)), Gjort("4", "x", Person.ANNA, LocalDate.of(2027, 2, 1)))
        val p = Regler.perDag(g, YearMonth.of(2028, 2)); assertEquals(29, p.size); assertEquals(Dag(1, 1, 1), p[0]); assertEquals(Dag(2, 0, 0), p[1])
        val s = Regler.samlet(g, YearMonth.of(2028, 2)); assertEquals(Dag(15, 1, 1), s[14]); assertEquals(Dag(29, 2, 1), s[28])
    }
}
