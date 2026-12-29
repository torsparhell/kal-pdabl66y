package no.sparhell.prove

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LagerTest {
    private val iDag = LocalDate.of(2026, 3, 10)

    private fun tommTjener() = MinneTjener(
        Innhold(
            listOf(Rom("r", "Rom")),
            listOf(
                Oppgave("o1", "r", "Oppgave", 7, 1, Hvem.BEGGE, LocalDate.of(2026, 3, 1)),
                Oppgave("o2", "r", "Omgang", 7, 1, Hvem.ANNENHVER, LocalDate.of(2026, 3, 1), tur = Person.ANNA),
            ),
            emptyList(),
        ),
    )

    @Test
    fun regel8EndringerKommerMedEnGangOgKoemToemmes() {
        val t = tommTjener()
        val l = Lager(t)
        assertTrue(l.synk())
        val r = l.nyttRom("Vaskerom")
        assertTrue(l.synk())
        assertTrue(l.synk())
        assertEquals(0, l.antallIKo())
        assertEquals(2, t.innhold.rom.size)
        assertEquals("Vaskerom", t.innhold.rom.last().navn)
        assertEquals(r, l.innhold.value.rom.last())
    }

    @Test
    fun regel8NedeIngenMistning() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        t.nede = true
        val r = l.nyttRom("Bad")
        assertEquals(false, l.synk())
        assertEquals(1, l.antallIKo())
        assertEquals("Bad", l.innhold.value.rom.last().navn)
        t.nede = false
        assertEquals(true, l.synk())
        assertEquals(0, l.antallIKo())
        assertEquals(1, t.innhold.rom.count { it.navn == "Bad" })
        assertEquals("Bad", t.innhold.rom.last().navn)
        assertEquals(Endring.NyttRom(r), t.mottatt.last())
    }

    @Test
    fun regel8SendesBareEnGang() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        l.nyttRom("K")
        l.synk()
        l.synk()
        assertEquals(1, t.mottatt.count { it is Endring.NyttRom })
    }

    @Test
    fun regel9BareEndredeFelt() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        l.endreOppgave(
            "o1",
            mapOf<String, Any?>(
                "navn" to "Nytt navn",
                "intervallDager" to 7,
                "innsats" to 1,
                "hvem" to Hvem.BEGGE,
                "pauset" to false,
            ),
        )
        l.synk()
        val e = t.mottatt.filterIsInstance<Endring.EndreOppgave>().single()
        assertEquals(setOf("navn"), e.felt.keys)
        assertEquals("Nytt navn", l.innhold.value.oppgaver.first { it.id == "o1" }.navn)
    }

    @Test
    fun regel9ToTelefonerUlikeFelt() {
        val t = tommTjener()
        val a = Lager(t)
        val b = Lager(t)
        a.synk()
        b.synk()
        a.endreOppgave("o1", mapOf<String, Any?>("navn" to "A navn"))
        a.synk()
        b.synk()
        b.endreOppgave("o1", mapOf<String, Any?>("intervallDager" to 30))
        b.synk()
        val o = t.innhold.oppgaver.first { it.id == "o1" }
        assertEquals("A navn", o.navn)
        assertEquals(30, o.intervallDager)
    }

    @Test
    fun regel10Gjort() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        val g = l.gjort("o1", Person.BJORN, iDag)
        assertNotEquals("", g.id)
        assertEquals(iDag, l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
        l.gjort("o2", Person.ANNA, iDag)
        assertEquals(Person.BJORN, l.innhold.value.oppgaver.first { it.id == "o2" }.tur)
        l.synk()
        val eldre = l.gjort("o1", Person.ANNA, LocalDate.of(2026, 3, 2))
        assertEquals(iDag, l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
        assertTrue(eldre.id.isNotBlank())
    }

    @Test
    fun regel11Angre() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        val gammel = LocalDate.of(2026, 3, 1)
        val g = l.gjort("o2", Person.ANNA, iDag)
        assertEquals(Person.BJORN, l.innhold.value.oppgaver.first { it.id == "o2" }.tur)
        l.angre(g.id)
        assertEquals(gammel, l.innhold.value.oppgaver.first { it.id == "o2" }.sistGjort)
        assertEquals(Person.ANNA, l.innhold.value.oppgaver.first { it.id == "o2" }.tur)
        l.synk()
        assertNull(t.innhold.gjort.firstOrNull())
        assertEquals(gammel, t.innhold.oppgaver.first { it.id == "o2" }.sistGjort)
        l.angre("finnesIkke")
        assertEquals(0, l.antallIKo())
    }

    @Test
    fun regel11NyereGjortStyr() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        val gammel = l.gjort("o1", Person.ANNA, LocalDate.of(2026, 3, 2))
        val ny = l.gjort("o1", Person.BJORN, LocalDate.of(2026, 3, 9))
        l.angre(ny.id)
        assertEquals(LocalDate.of(2026, 3, 2), l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
        l.angre(gammel.id)
        assertEquals(LocalDate.of(2026, 3, 1), l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
    }

    @Test
    fun regel11AngreNaarSendt() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        val g = l.gjort("o1", Person.ANNA, iDag)
        l.synk()
        assertTrue(t.innhold.gjort.any { it.id == g.id })
        l.angre(g.id)
        l.synk()
        assertEquals(0, t.innhold.gjort.size)
        assertEquals(LocalDate.of(2026, 3, 1), t.innhold.oppgaver.first { it.id == "o1" }.sistGjort)
    }

    @Test
    fun regel12AntallIKo() {
        val t = tommTjener()
        val l = Lager(t)
        l.synk()
        l.nyttRom("A")
        l.nyttRom("B")
        assertEquals(2, l.antallIKo())
        l.synk()
        assertEquals(0, l.antallIKo())
    }

    @Test
    fun regel11EldreHistorikkOgAngreIFeilRekkefolge() {
        val t = tommTjener()
        t.innhold = t.innhold.copy(gjort = listOf(Gjort("x", "o1", Person.ANNA, LocalDate.of(2026, 2, 1))))
        val l = Lager(t)
        l.synk()
        val a = l.gjort("o1", Person.ANNA, LocalDate.of(2026, 3, 5))
        val b = l.gjort("o1", Person.BJORN, iDag)
        l.angre(a.id)
        assertEquals(iDag, l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
        l.angre(b.id)
        assertEquals(LocalDate.of(2026, 3, 1), l.innhold.value.oppgaver.first { it.id == "o1" }.sistGjort)
    }

    @Test
    fun regel10EldreDatoFraAnnenTelefon() {
        val t = tommTjener()
        val a = Lager(t)
        val b = Lager(t)
        a.synk()
        b.synk()
        a.gjort("o1", Person.ANNA, LocalDate.of(2026, 3, 5))
        b.gjort("o1", Person.BJORN, iDag)
        b.synk()
        a.synk()
        assertEquals(iDag, t.innhold.oppgaver.first { it.id == "o1" }.sistGjort)
    }
}
