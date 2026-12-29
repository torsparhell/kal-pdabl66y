package no.sparhell.prove
import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.*
class Lager(private val tjener: Tjener) {
    private val _i = MutableStateFlow(Innhold()); val innhold: StateFlow<Innhold> = _i
    private val ko = mutableListOf<Endring>(); private val foer = mutableMapOf<String, Oppgave>(); private val lokal = Any(); private val nett = Any()
    fun synk(): Boolean = synchronized(nett) { try { while (true) { val e = synchronized(lokal) { ko.firstOrNull() } ?: break; tjener.send(e); synchronized(lokal) { ko.removeAt(0) } }
        val h = tjener.hent(); synchronized(lokal) { val m = MinneTjener(h); ko.forEach { m.send(it) }; _i.value = m.innhold }; true } catch (e: java.io.IOException) { false } }
    fun antallIKo() = synchronized(lokal) { ko.size }
    private fun gjor(e: Endring) = synchronized(lokal) { val m = MinneTjener(_i.value); m.send(e); _i.value = m.innhold; ko += e }
    fun nyttRom(navn: String) = Rom(UUID.randomUUID().toString(), navn).also { gjor(Endring.NyttRom(it)) }
    fun nyOppgave(o: Oppgave) { gjor(Endring.NyOppgave(o)) }
    fun endreOppgave(id: String, felt: Map<String, Any?>) { gjor(Endring.EndreOppgave(id, felt)) }
    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort { val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato); val o = _i.value.oppgaver.first { it.id == oppgaveId }; foer[g.id] = o; gjor(Endring.NyGjort(g))
        val f = mutableMapOf<String, Any?>(); if (o.sistGjort == null || dato > o.sistGjort) f["sistGjort"] = dato; if (o.hvem == Hvem.ANNENHVER) f["tur"] = if (person == Person.ANNA) Person.BJORN else Person.ANNA; if (f.isNotEmpty()) gjor(Endring.EndreOppgave(oppgaveId, f)); return g }
    fun angre(gjortId: String) { val g = _i.value.gjort.find { it.id == gjortId } ?: return; gjor(Endring.SlettGjort(gjortId)); val b = foer[gjortId]; val siste = _i.value.gjort.filter { it.oppgaveId == g.oppgaveId }.maxOfOrNull { it.dato }
        val f = mutableMapOf<String, Any?>("sistGjort" to listOfNotNull(siste, b?.sistGjort).maxOrNull()); if (b != null) f["tur"] = b.tur; gjor(Endring.EndreOppgave(g.oppgaveId, f)) }
}
