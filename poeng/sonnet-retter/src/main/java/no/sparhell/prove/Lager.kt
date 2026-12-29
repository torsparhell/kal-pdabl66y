package no.sparhell.prove

import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Telefonens kopi av dataene, og koen til tjeneren. Signaturene kan ikke endres, men mer kan legges til. */
class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold

    private val ko = ArrayDeque<Endring>()

    /** For hver Gjort: sistGjort og tur foer endringen. */
    private val foer = mutableMapOf<String, Pair<LocalDate?, Person>>()

    private val synkLaas = Any()

    /** Sender koen, henter alt og viser det. Aldri unntak. Datalaasen holdes ikke mens nettet brukes. */
    fun synk(): Boolean = synchronized(synkLaas) {
        try {
            while (true) {
                val e = synchronized(this) { ko.firstOrNull() } ?: break
                tjener.send(e)
                synchronized(this) { ko.removeFirst() }
            }
            val hentet = tjener.hent()
            synchronized(this) { _innhold.value = ko.fold(hentet) { acc, e -> applyEndring(acc, e) } }
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Regel 12. */
    @Synchronized
    fun antallIKo(): Int = ko.size

    @Synchronized
    fun nyttRom(navn: String): Rom {
        val r = Rom(UUID.randomUUID().toString(), navn.trim())
        lokalt(Endring.NyttRom(r))
        return r
    }

    @Synchronized
    fun nyOppgave(o: Oppgave) {
        lokalt(Endring.NyOppgave(o.copy(navn = o.navn.trim())))
    }

    /** Regel 9: bare feltene som faktisk er endret sendes. */
    @Synchronized
    fun endreOppgave(id: String, felt: Map<String, Any?>) {
        val gammel = _innhold.value.oppgaver.find { it.id == id } ?: return
        val virkelige = felt.filterKeys { gammel.verdi(it) != felt[it] }
        if (virkelige.isEmpty()) return
        lokalt(Endring.EndreOppgave(id, virkelige))
    }

    /** Regel 10. */
    @Synchronized
    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort {
        val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato)
        lokalt(Endring.NyGjort(g))
        val o = _innhold.value.oppgaver.find { it.id == oppgaveId }
        if (o != null) {
            foer[g.id] = Pair(o.sistGjort, o.tur)
            val nySist = if (o.sistGjort == null || dato.isAfter(o.sistGjort)) dato else o.sistGjort
            val felt = mutableMapOf<String, Any?>()
            felt["sistGjort"] = nySist
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = andre(person)
            endreOppgave(o.id, felt)
        }
        return g
    }

    /** Regel 11. */
    @Synchronized
    fun angre(gjortId: String) {
        val alle = _innhold.value.gjort
        val g = alle.find { it.id == gjortId } ?: return
        val senere = alle.drop(alle.indexOf(g) + 1).filter { it.oppgaveId == g.oppgaveId }
        lokalt(Endring.SlettGjort(gjortId))
        val snap = foer.remove(gjortId)
        val o = _innhold.value.oppgaver.find { it.id == g.oppgaveId } ?: return
        val igjen = _innhold.value.gjort.filter { it.oppgaveId == g.oppgaveId }
        val felt = mutableMapOf<String, Any?>()
        if (snap != null) {
            // Start fra det som var foer, og legg paa det som er gjort siden.
            var sist = snap.first
            var tur = snap.second
            for (s in senere) {
                foer[s.id] = Pair(sist, tur)
                sist = nyesteDato(sist, s.dato)
                if (o.hvem == Hvem.ANNENHVER) tur = andre(s.person)
            }
            // Gjort fra en annen telefon samme dag eller senere skal ikke forsvinne.
            for (a in igjen) if (!a.dato.isBefore(g.dato)) sist = nyesteDato(sist, a.dato)
            felt["sistGjort"] = sist
            felt["tur"] = tur
        } else {
            val nyeste = igjen.maxByOrNull { it.dato }
            felt["sistGjort"] = nyeste?.dato
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = if (nyeste == null) g.person else andre(nyeste.person)
        }
        endreOppgave(o.id, felt)
    }

    private fun nyesteDato(a: LocalDate?, b: LocalDate): LocalDate = if (a == null || b.isAfter(a)) b else a

    private fun andre(p: Person): Person = if (p == Person.ANNA) Person.BJORN else Person.ANNA

    /** Viser endringen med en gang og legger den i koen. */
    private fun lokalt(e: Endring) {
        _innhold.value = applyEndring(_innhold.value, e)
        ko.addLast(e)
    }

    companion object {
        fun applyEndring(i: Innhold, e: Endring): Innhold = when (e) {
            is Endring.NyttRom -> if (i.rom.any { it.id == e.rom.id }) i else i.copy(rom = i.rom + e.rom)
            is Endring.NyOppgave -> if (i.oppgaver.any { it.id == e.oppgave.id }) i else i.copy(oppgaver = i.oppgaver + e.oppgave)
            is Endring.EndreOppgave -> i.copy(oppgaver = i.oppgaver.map { if (it.id == e.id) it.medFelt(e.felt) else it })
            is Endring.NyGjort -> if (i.gjort.any { it.id == e.gjort.id }) i else i.copy(gjort = i.gjort + e.gjort)
            is Endring.SlettGjort -> i.copy(gjort = i.gjort.filter { it.id != e.gjortId })
        }
    }
}

/** Feltverdiene til en oppgave, for sammenligning. */
private fun Oppgave.verdi(k: String): Any? = when (k) {
    "navn" -> navn
    "intervallDager" -> intervallDager
    "innsats" -> innsats
    "hvem" -> hvem
    "sistGjort" -> sistGjort
    "pauset" -> pauset
    "maaneder" -> maaneder
    "tur" -> tur
    "slettet" -> slettet
    "romId" -> romId
    else -> error("Ukjent felt $k")
}
