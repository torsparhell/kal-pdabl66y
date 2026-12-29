package no.sparhell.prove

import java.io.IOException
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class EgneLagerTest {
    private fun d(dag: Int) = LocalDate.of(2026, 12, dag)

    private val start = Oppgave("o", "r", "Støvsuge", 7, hvem = Hvem.ANNENHVER, sistGjort = d(3), tur = Person.ANNA)
    private val tjener = MinneTjener(Innhold(listOf(Rom("r", "Stue")), listOf(start)))

    private fun telefon() = Lager(tjener).also { assertTrue(it.synk()) }
    private fun Lager.o() = innhold.value.oppgaver.single { it.id == "o" }
    private fun paaTjener() = tjener.innhold.oppgaver.single { it.id == "o" }

    @Test fun utenNettMistesIngenting() {
        val a = telefon()
        tjener.nede = true
        val rom = a.nyttRom("Bad")
        a.nyOppgave(Oppgave("ny", rom.id, "Vaske", 3))
        a.endreOppgave("ny", mapOf("navn" to "Vaske gulv"))
        assertEquals(3, a.antallIKo())
        assertFalse(a.synk())
        assertEquals(3, a.antallIKo())
        assertEquals("Vaske gulv", a.innhold.value.oppgaver.last().navn)
        tjener.nede = false
        assertTrue(a.synk())
        assertTrue(a.synk())
        assertEquals(0, a.antallIKo())
        assertEquals(3, tjener.mottatt.size)
        assertEquals(tjener.innhold, a.innhold.value)
    }

    @Test fun bruddMidtIKoenSenderIkkeToGanger() {
        var igjen = 1
        val ustabil = object : Tjener {
            override fun hent() = tjener.hent()
            override fun send(e: Endring) {
                if (igjen-- == 0) throw IOException("brudd")
                tjener.send(e)
            }
        }
        val a = Lager(ustabil)
        assertTrue(a.synk())
        a.nyttRom("En")
        a.nyttRom("To")
        assertFalse(a.synk())
        assertEquals(1, a.antallIKo())
        assertTrue(a.synk())
        assertEquals(listOf("En", "To"), tjener.mottatt.map { (it as Endring.NyttRom).rom.navn })
    }

    @Test fun bareEndredeFeltSendes() {
        val a = telefon()
        val b = telefon()
        a.endreOppgave("o", mapOf("navn" to "Støvsuge stua", "intervallDager" to 7))
        b.endreOppgave("o", mapOf("navn" to "Støvsuge", "intervallDager" to 14))
        assertTrue(a.synk())
        assertTrue(b.synk())
        assertEquals("Støvsuge stua", paaTjener().navn)
        assertEquals(14, paaTjener().intervallDager)
        b.endreOppgave("o", mapOf("intervallDager" to 14))
        assertEquals(0, b.antallIKo())
    }

    @Test fun gjortBytterTurOgGaarAldriBakover() {
        val a = telefon()
        val g1 = a.gjort("o", Person.ANNA, d(10))
        assertEquals(d(10), a.o().sistGjort)
        assertEquals(Person.BJORN, a.o().tur)
        val g2 = a.gjort("o", Person.BJORN, d(5))
        assertEquals(d(10), a.o().sistGjort)
        assertTrue(g1.id != g2.id)
    }

    @Test fun angreFoerOgEtterSending() {
        for (send in listOf(false, true)) {
            val a = telefon()
            val g = a.gjort("o", Person.ANNA, d(10))
            if (send) assertTrue(a.synk())
            a.angre(g.id)
            assertEquals(start, a.o())
            assertTrue(a.synk())
            assertEquals(start, paaTjener())
            assertTrue(tjener.innhold.gjort.isEmpty())
        }
    }

    @Test fun angreMedNyereIgjenOgSaaDen() {
        val a = telefon()
        val g1 = a.gjort("o", Person.ANNA, d(8))
        val g2 = a.gjort("o", Person.BJORN, d(10))
        a.angre(g1.id)
        assertEquals(d(10), a.o().sistGjort)
        a.angre(g2.id)
        assertEquals(start, a.o())
    }

    @Test fun angreUkjentGjoerIngenting() {
        val a = telefon()
        a.angre("finnes ikke")
        assertEquals(0, a.antallIKo())
    }

    @Test fun angrePaaDenAndreTelefonen() {
        val a = telefon()
        val g = a.gjort("o", Person.ANNA, d(10))
        a.synk()
        val b = telefon()
        b.angre(g.id)
        assertNull(b.o().sistGjort)
        assertEquals(Person.ANNA, b.o().tur)
    }

    @Test fun eldreAvkryssingFraAnnenTelefonFlytterIkkeBakover() {
        val a = telefon()
        val b = telefon()
        val g = a.gjort("o", Person.ANNA, d(8))
        b.gjort("o", Person.BJORN, d(12))
        assertTrue(b.synk())
        assertTrue(a.synk())
        assertEquals(d(12), paaTjener().sistGjort)
        assertEquals(Person.ANNA, paaTjener().tur)
        assertEquals(2, tjener.innhold.gjort.size)
        a.angre(g.id)
        assertTrue(a.synk())
        assertEquals(d(12), paaTjener().sistGjort)
    }

    @Test fun angreUtenNettTarIkkeBortDenAndresAvkryssing() {
        val a = telefon()
        val b = telefon()
        val g = a.gjort("o", Person.ANNA, d(8))
        assertTrue(a.synk())
        b.gjort("o", Person.BJORN, d(12))
        assertTrue(b.synk())
        a.angre(g.id)
        assertTrue(a.synk())
        assertEquals(d(12), a.o().sistGjort)
        assertEquals(listOf(d(12)), a.innhold.value.gjort.map { it.dato })
    }
}
