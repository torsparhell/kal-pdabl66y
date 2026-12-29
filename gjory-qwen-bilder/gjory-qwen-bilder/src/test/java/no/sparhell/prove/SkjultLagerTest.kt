package no.sparhell.prove
import java.time.LocalDate
import org.junit.Assert.*
import org.junit.Test

class SkjultLagerTest {
    private val d = LocalDate.of(2027, 1, 20)
    private val start = Innhold(listOf(Rom("r", "Rom")), listOf(Oppgave("a", "r", "A", 7, hvem = Hvem.ANNENHVER, sistGjort = d.minusDays(9)), Oppgave("b", "r", "B", 7)))
    private val t = MinneTjener(start)
    private fun ny() = Lager(t).also { assertTrue(it.synk()) }
    private fun Lager.o(id: String) = innhold.value.oppgaver.first { it.id == id }
    @Test fun l8_henter() = assertEquals(start, ny().innhold.value)
    @Test fun l8_uten_nett() {
        val l = ny(); t.nede = true
        l.gjort("a", Person.ANNA, d); assertEquals(d, l.o("a").sistGjort); assertFalse(l.synk()); val n = l.antallIKo(); assertTrue(n > 0)
        t.nede = false; assertTrue(l.synk()); assertEquals(0, l.antallIKo()); assertEquals(1, t.innhold.gjort.size); assertEquals(d, l.o("a").sistGjort)
        val m = t.mottatt.size; l.synk(); assertEquals("sendt to ganger", m, t.mottatt.size)
    }
    @Test fun l9_to_telefoner() {
        val x = ny(); val y = ny()
        x.endreOppgave("b", mapOf("navn" to "Nytt")); y.endreOppgave("b", mapOf("intervallDager" to 30)); y.gjort("b", Person.BJORN, d)
        x.synk(); y.synk(); x.synk()
        for (l in listOf(x, y)) { assertEquals("Nytt", l.o("b").navn); assertEquals(30, l.o("b").intervallDager); assertEquals(d, l.o("b").sistGjort) }
    }
    @Test fun l10_eldre_dato() { val l = ny(); l.gjort("a", Person.ANNA, d); l.gjort("a", Person.BJORN, d.minusDays(4)); assertEquals(d, l.o("a").sistGjort) }
    @Test fun l10_tur() { val l = ny(); l.gjort("a", Person.ANNA, d); assertEquals(Person.BJORN, l.o("a").tur); l.synk(); assertEquals(Person.BJORN, t.innhold.oppgaver.first().tur) }
    @Test fun l11_angre_foer_sending() { val l = ny(); val g = l.gjort("a", Person.ANNA, d); l.angre(g.id); assertEquals(start.oppgaver[0], l.o("a")); l.synk(); assertEquals(start.oppgaver[0], t.innhold.oppgaver[0]); assertTrue(t.innhold.gjort.isEmpty()) }
    @Test fun l11_angre_etter_sending() { val l = ny(); val g = l.gjort("a", Person.ANNA, d); l.synk(); l.angre(g.id); l.synk(); assertEquals(start.oppgaver[0], t.innhold.oppgaver[0]); assertTrue(t.innhold.gjort.isEmpty()) }
    @Test fun l11_angre_naar_nyere_finnes() { val l = ny(); val g = l.gjort("b", Person.ANNA, d.minusDays(2)); l.gjort("b", Person.BJORN, d); l.angre(g.id); l.synk(); assertEquals(d, l.o("b").sistGjort); l.angre("finnes ikke") }
    @Test fun l12_nye() {
        val l = ny(); val r = l.nyttRom("Gang"); l.nyOppgave(Oppgave("c", r.id, "C", 3)); assertTrue(l.antallIKo() >= 2); l.synk()
        assertTrue(t.innhold.rom.any { it.navn == "Gang" }); assertTrue(t.innhold.oppgaver.any { it.id == "c" })
    }
}
