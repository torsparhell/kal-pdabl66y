package no.sparhell.prove

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LagerTest {
    private val d = LocalDate.of(2026, 1, 15)

    @Test fun synkNedeMistetIngenting() {
        val tjener = MinneTjener().apply { nede = true }
        val lager = Lager(tjener)
        val o = Oppgave("1", "r", "Test", 7)
        lager.nyOppgave(o)
        assertFalse(lager.synk())
        assertEquals(1, lager.antallIKo())
        tjener.nede = false
        assertTrue(lager.synk())
        assertEquals(0, lager.antallIKo())
        assertEquals(1, tjener.innhold.oppgaver.size)
        // sendt bare én gang
        assertTrue(lager.synk())
        assertEquals(1, tjener.mottatt.size)
    }

    @Test fun gjortOgAngre() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, hvem = Hvem.ANNENHVER, sistGjort = LocalDate.of(2026, 1, 1), tur = Person.ANNA))))
        val lager = Lager(tjener)
        lager.synk()
        val g = lager.gjort("1", Person.ANNA, d)
        assertEquals(d, lager.innhold.value.oppgaver.first().sistGjort)
        assertEquals(Person.BJORN, lager.innhold.value.oppgaver.first().tur)
        assertTrue(lager.synk())
        lager.angre(g.id)
        assertEquals(LocalDate.of(2026, 1, 1), lager.innhold.value.oppgaver.first().sistGjort)
        assertEquals(Person.ANNA, lager.innhold.value.oppgaver.first().tur)
        lager.angre("finnes-ikke")
        assertEquals(2, lager.antallIKo()) // SlettGjort + Endre fra angre; angre på ukjent gjør ingenting
    }

    @Test fun eldreGjortFlytterIkkeBakover() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, sistGjort = d))))
        val lager = Lager(tjener); lager.synk()
        lager.gjort("1", Person.ANNA, d.minusDays(5))
        assertEquals(d, lager.innhold.value.oppgaver.first().sistGjort)
    }

    @Test fun endreBareFeltene() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val lager = Lager(tjener); lager.synk()
        lager.endreOppgave("1", mapOf("navn" to "Ny", "intervallDager" to 7))
        assertEquals(1, lager.antallIKo())
        assertTrue(lager.synk())
        val endring = tjener.mottatt.last() as Endring.EndreOppgave
        assertEquals(setOf("navn"), endring.felt.keys)
    }

    @Test fun angreMedNyere() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, sistGjort = LocalDate.of(2026, 1, 1)))))
        val lager = Lager(tjener); lager.synk()
        val g1 = lager.gjort("1", Person.ANNA, LocalDate.of(2026, 1, 10))
        lager.gjort("1", Person.BJORN, LocalDate.of(2026, 1, 12))
        lager.angre(g1.id)
        assertEquals(LocalDate.of(2026, 1, 12), lager.innhold.value.oppgaver.first().sistGjort)
    }
}
