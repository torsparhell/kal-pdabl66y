package no.sparhell.prove

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LagerTest {
    private val iDag = LocalDate.of(2026, 12, 10)
    private val start = Oppgave("o", "r", "Vaske", 7, hvem = Hvem.ANNENHVER, sistGjort = iDag.minusDays(10))
    private fun tjener() = MinneTjener(Innhold(oppgaver = listOf(start)))
    private fun lager(t: Tjener) = Lager(t).also { it.synk() }
    private fun Lager.o() = innhold.value.oppgaver.single()

    @Test fun uteAvNettMisterIngentingOgSenderEnGang() {
        val t = tjener()
        val l = lager(t)
        t.nede = true
        l.gjort("o", Person.ANNA, iDag)
        assertEquals(iDag, l.o().sistGjort)
        assertFalse(l.synk())
        assertEquals(2, l.antallIKo())
        t.nede = false
        assertTrue(l.synk())
        assertTrue(l.synk())
        assertEquals(2, t.mottatt.size)
        assertEquals(0, l.antallIKo())
    }

    @Test fun ulikeFeltOverskrivesIkke() {
        val t = tjener()
        val a = lager(t)
        val b = lager(t)
        a.endreOppgave("o", mapOf("navn" to "Skure", "innsats" to 1))
        b.endreOppgave("o", mapOf("innsats" to 3))
        a.synk()
        b.synk()
        assertEquals("Skure", t.innhold.oppgaver.single().navn)
        assertEquals(3, t.innhold.oppgaver.single().innsats)
    }

    @Test fun eldreDatoFlytterIkkeBakover() {
        val t = tjener()
        val a = lager(t)
        val b = lager(t)
        a.gjort("o", Person.ANNA, iDag.minusDays(2))
        b.gjort("o", Person.BJORN, iDag)
        b.synk()
        a.synk()
        assertEquals(iDag, t.innhold.oppgaver.single().sistGjort)
        assertEquals(Person.ANNA, t.innhold.oppgaver.single().tur)
    }

    @Test fun angreEtterSending() {
        val t = tjener()
        val l = lager(t)
        val g = l.gjort("o", Person.ANNA, iDag)
        l.synk()
        l.angre(g.id)
        l.synk()
        assertEquals(start, t.innhold.oppgaver.single())
        assertTrue(t.innhold.gjort.isEmpty())
    }

    @Test fun angreIRekkefolge() {
        val l = lager(tjener())
        val a = l.gjort("o", Person.ANNA, iDag.minusDays(1))
        val b = l.gjort("o", Person.BJORN, iDag)
        l.angre(a.id)
        assertEquals(iDag, l.o().sistGjort)
        l.angre(b.id)
        assertEquals(start, l.o())
    }

    @Test fun angreUkjentGjorIngenting() {
        val l = lager(tjener())
        l.angre("finnes-ikke")
        assertEquals(0, l.antallIKo())
        assertEquals(start, l.o())
    }

    @Test fun angreNarAldriGjort() {
        val l = lager(MinneTjener(Innhold(oppgaver = listOf(start.copy(sistGjort = null)))))
        l.angre(l.gjort("o", Person.ANNA, iDag).id)
        assertNull(l.o().sistGjort)
    }
}
