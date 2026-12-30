package no.sparhell.prove

import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold
    private val ko = mutableListOf<Endring>()
    private val lock = Any()
    private val forrige = mutableMapOf<String, Pair<LocalDate?, Person>>()

    private fun feltVerdi(o: Oppgave, k: String): Any? = when (k) {
        "navn" -> o.navn
        "intervallDager" -> o.intervallDager
        "innsats" -> o.innsats
        "hvem" -> o.hvem
        "sistGjort" -> o.sistGjort
        "pauset" -> o.pauset
        "maaneder" -> o.maaneder
        "tur" -> o.tur
        "slettet" -> o.slettet
        "romId" -> o.romId
        else -> null
    }

    private fun andrePerson(p: Person) = if (p == Person.ANNA) Person.BJORN else Person.ANNA

    fun synk(): Boolean {
        synchronized(lock) {
            while (ko.isNotEmpty()) {
                try {
                    tjener.send(ko[0])
                } catch (e: Exception) {
                    return false
                }
                ko.removeAt(0)
            }
            try {
                _innhold.value = tjener.hent()
                return true
            } catch (e: Exception) {
                return false
            }
        }
    }

    fun antallIKo(): Int = synchronized(lock) { ko.size }

    fun nyttRom(navn: String): Rom {
        val rom = Rom(UUID.randomUUID().toString(), navn)
        synchronized(lock) {
            _innhold.value = _innhold.value.copy(rom = _innhold.value.rom + rom)
            ko += Endring.NyttRom(rom)
        }
        return rom
    }

    fun nyOppgave(o: Oppgave) {
        synchronized(lock) {
            val eksisterende = _innhold.value.oppgaver.any { it.id == o.id }
            _innhold.value = if (eksisterende) {
                _innhold.value.copy(oppgaver = _innhold.value.oppgaver.map { if (it.id == o.id) o else it })
            } else {
                _innhold.value.copy(oppgaver = _innhold.value.oppgaver + o)
            }
            ko += Endring.NyOppgave(o)
        }
    }

    fun endreOppgave(id: String, felt: Map<String, Any?>) {
        synchronized(lock) {
            val o = _innhold.value.oppgaver.firstOrNull { it.id == id }
            if (o == null) {
                ko += Endring.EndreOppgave(id, felt)
                return
            }
            val endret = felt.entries.filter { (k, v) -> feltVerdi(o, k) != v }.associate { it.key to it.value }
            if (endret.isEmpty()) return
            _innhold.value = _innhold.value.copy(oppgaver = _innhold.value.oppgaver.map { if (it.id == id) it.medFelt(endret) else it })
            ko += Endring.EndreOppgave(id, endret)
        }
    }

    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort {
        val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato)
        synchronized(lock) {
            val o = _innhold.value.oppgaver.firstOrNull { it.id == oppgaveId }
            if (o != null) forrige[g.id] = Pair(o.sistGjort, o.tur)
            val felt = mutableMapOf<String, Any?>()
            if (o != null) {
                val nySist = if (o.sistGjort == null || dato.isAfter(o.sistGjort)) dato else o.sistGjort
                if (nySist != o.sistGjort) felt["sistGjort"] = nySist
                if (o.hvem == Hvem.ANNENHVER) {
                    val nyTur = andrePerson(person)
                    if (nyTur != o.tur) felt["tur"] = nyTur
                }
            }
            _innhold.value = _innhold.value.copy(
                oppgaver = if (felt.isEmpty() || o == null) _innhold.value.oppgaver else _innhold.value.oppgaver.map { if (it.id == oppgaveId) it.medFelt(felt) else it },
                gjort = _innhold.value.gjort + g
            )
            ko += Endring.NyGjort(g)
            if (felt.isNotEmpty()) ko += Endring.EndreOppgave(oppgaveId, felt)
        }
        return g
    }

    fun angre(gjortId: String) {
        synchronized(lock) {
            val g = _innhold.value.gjort.firstOrNull { it.id == gjortId } ?: return
            val o = _innhold.value.oppgaver.firstOrNull { it.id == g.oppgaveId }
            val gj = _innhold.value.gjort.filter { it.id != gjortId }
            val felt = mutableMapOf<String, Any?>()
            if (o != null) {
                val igjen = gj.filter { it.oppgaveId == o.id }
                val nyere = igjen.any { it.dato.isAfter(g.dato) }
                val nySist: LocalDate?
                val nyTur: Person
                if (nyere) {
                    val nyeste = igjen.maxByOrNull { it.dato }
                    nySist = nyeste?.dato
                    nyTur = if (o.hvem == Hvem.ANNENHVER && nyeste != null) andrePerson(nyeste.person) else o.tur
                } else if (forrige.containsKey(gjortId)) {
                    val f = forrige.remove(gjortId)!!
                    nySist = f.first
                    nyTur = f.second
                } else {
                    nySist = igjen.maxByOrNull { it.dato }?.dato
                    nyTur = if (o.hvem == Hvem.ANNENHVER) andrePerson(o.tur) else o.tur
                }
                if (nySist != o.sistGjort) felt["sistGjort"] = nySist
                if (nyTur != o.tur) felt["tur"] = nyTur
            } else {
                forrige.remove(gjortId)
            }
            _innhold.value = _innhold.value.copy(
                oppgaver = if (felt.isEmpty() || o == null) _innhold.value.oppgaver else _innhold.value.oppgaver.map { if (it.id == o.id) it.medFelt(felt) else it },
                gjort = gj
            )
            ko += Endring.SlettGjort(gjortId)
            if (felt.isNotEmpty() && o != null) ko += Endring.EndreOppgave(o.id, felt)
        }
    }
}
