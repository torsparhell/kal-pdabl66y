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

    @Test fun toTelefonerUlikeFeltOverskriverIkkeHverandre() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val a = Lager(tjener)
        val b = Lager(tjener)
        assertTrue(a.synk())
        assertTrue(b.synk())
        a.endreOppgave("1", mapOf("navn" to "Nytt navn"))
        assertTrue(a.synk())
        assertTrue(b.synk())
        b.endreOppgave("1", mapOf("intervallDager" to 14))
        assertTrue(b.synk())
        assertEquals("Nytt navn", tjener.innhold.oppgaver.single().navn)
        assertEquals(14, tjener.innhold.oppgaver.single().intervallDager)
        assertEquals("Nytt navn", b.innhold.value.oppgaver.single().navn)
        assertTrue(a.synk())
        assertEquals("Nytt navn", a.innhold.value.oppgaver.single().navn)
        assertEquals(14, a.innhold.value.oppgaver.single().intervallDager)
    }

    @Test fun endringVisesMedEnGang() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val lager = Lager(tjener); lager.synk()
        lager.nyOppgave(Oppgave("2", "r", "Ny", 7))
        assertEquals(2, lager.innhold.value.oppgaver.size)
        assertEquals(1, lager.antallIKo())
        lager.endreOppgave("1", mapOf("navn" to "Endret"))
        assertEquals("Endret", lager.innhold.value.oppgaver.first().navn)
        assertEquals(2, lager.antallIKo())
        assertTrue(lager.synk())
        assertEquals("Endret", tjener.innhold.oppgaver.first().navn)
        assertEquals(0, lager.antallIKo())
    }

    @Test fun kunEndredeFeltSendesTilTjener() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val lager = Lager(tjener); lager.synk()
        lager.endreOppgave("1", mapOf("navn" to "Test", "intervallDager" to 14, "pauset" to true))
        assertEquals(1, lager.antallIKo())
        assertTrue(lager.synk())
        val e = tjener.mottatt.single() as Endring.EndreOppgave
        assertEquals(setOf("intervallDager", "pauset"), e.felt.keys)
    }

    @Test fun gjortBytterKunTurVedAnnenHver() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, hvem = Hvem.BEGGE))))
        val lager = Lager(tjener); lager.synk()
        val g = lager.gjort("1", Person.BJORN, d)
        assertEquals(Person.ANNA, lager.innhold.value.oppgaver.single().tur)
        lager.angre(g.id)
        assertEquals(Person.ANNA, lager.innhold.value.oppgaver.single().tur)
    }

    @Test fun angreUtenSenereGjortTilbakeTilForste() {
        val start = LocalDate.of(2026, 1, 1)
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, sistGjort = start))))
        val lager = Lager(tjener); lager.synk()
        val g = lager.gjort("1", Person.ANNA, LocalDate.of(2026, 1, 20))
        assertTrue(lager.synk())
        lager.angre(g.id)
        assertEquals(start, lager.innhold.value.oppgaver.single().sistGjort)
        assertTrue(lager.synk())
        assertTrue(tjener.innhold.gjort.isEmpty())
    }

    @Test fun angreMedNyere() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7, sistGjort = LocalDate.of(2026, 1, 1)))))
        val lager = Lager(tjener); lager.synk()
        val g1 = lager.gjort("1", Person.ANNA, LocalDate.of(2026, 1, 10))
        lager.gjort("1", Person.BJORN, LocalDate.of(2026, 1, 12))
        lager.angre(g1.id)
        assertEquals(LocalDate.of(2026, 1, 12), lager.innhold.value.oppgaver.first().sistGjort)
    }

    @Test fun unikeIdOgKoenSendesIRekkefolge() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val lager = Lager(tjener)
        assertTrue(lager.synk())
        val g1 = lager.gjort("1", Person.ANNA, d)
        val g2 = lager.gjort("1", Person.ANNA, d.plusDays(1))
        assertTrue(g1.id != g2.id)
        lager.endreOppgave("1", mapOf("navn" to "Nytt"))
        assertEquals(5, lager.antallIKo())
        assertTrue(lager.synk())
        assertEquals(0, lager.antallIKo())
        // Regel 8: køen sendes i rekkefølge, én gang.
        assertTrue(tjener.mottatt[0] is Endring.NyGjort)
        assertEquals(d, (tjener.mottatt[0] as Endring.NyGjort).gjort.dato)
        assertTrue(tjener.mottatt[2] is Endring.NyGjort)
        assertEquals(d.plusDays(1), (tjener.mottatt[2] as Endring.NyGjort).gjort.dato)
        assertTrue(tjener.mottatt.last() is Endring.EndreOppgave)
        assertEquals("Nytt", tjener.innhold.oppgaver.single().navn)
        assertEquals(d.plusDays(1), tjener.innhold.oppgaver.single().sistGjort)
    }

    @Test fun madeOfflineBlirSendtNaarNettetErTilbake() {
        val tjener = MinneTjener(Innhold(oppgaver = listOf(Oppgave("1", "r", "Test", 7))))
        val lager = Lager(tjener)
        assertTrue(lager.synk())
        tjener.nede = true
        val g = lager.gjort("1", Person.BJORN, d)
        assertFalse(lager.synk())
        // Regel 8 og 10: NyGjort og den tilhørende EndreOppgave (sistGjort) ligger begge i køen.
        assertEquals(2, lager.antallIKo())
        assertEquals(d, lager.innhold.value.oppgaver.single().sistGjort)
        tjener.nede = false
        assertTrue(lager.synk())
        assertEquals(0, lager.antallIKo())
        assertEquals(listOf(g.id), tjener.innhold.gjort.map { it.id })
        assertTrue(lager.synk())
        assertEquals(1, tjener.innhold.gjort.size)
    }
}
