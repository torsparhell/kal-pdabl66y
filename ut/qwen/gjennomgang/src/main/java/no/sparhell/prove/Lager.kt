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
    /** Oppgavens sistGjort/tur før første lokale Gjort. */
    private val opprinnelig = mutableMapOf<String, Pair<LocalDate?, Person>>()

    /** Sender koen, henter alt og viser det. Aldri unntak. */
    @Synchronized
    fun synk(): Boolean = try {
        while (ko.isNotEmpty()) {
            val e = ko.first()
            tjener.send(e)
            ko.removeFirst()
        }
        val hentet = tjener.hent()
        _innhold.value = ko.fold(hentet) { acc, e -> applyEndring(acc, e) }
        true
    } catch (e: Exception) {
        false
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
            if (!opprinnelig.containsKey(o.id)) opprinnelig[o.id] = Pair(o.sistGjort, o.tur)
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
        val g = _innhold.value.gjort.find { it.id == gjortId } ?: return
        lokalt(Endring.SlettGjort(gjortId))
        val o = _innhold.value.oppgaver.find { it.id == g.oppgaveId } ?: return
        val igjen = _innhold.value.gjort.filter { it.oppgaveId == g.oppgaveId }
        val felt = mutableMapOf<String, Any?>()
        if (igjen.isEmpty()) {
            foer.remove(gjortId)
            val snap = opprinnelig.remove(g.oppgaveId)
            felt["sistGjort"] = snap?.first
            felt["tur"] = snap?.second ?: o.tur
        } else {
            val nyeste = igjen.maxByOrNull { it.dato }!!
            felt["sistGjort"] = nyeste.dato
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = andre(nyeste.person)
        }
        endreOppgave(o.id, felt)
    }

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
