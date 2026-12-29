package no.sparhell.prove

import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold
    private val ko = mutableListOf<Endring>()
    private val forGjort = mutableMapOf<String, Oppgave>() // gjortId -> oppgave før gjort()

    fun synk(): Boolean {
        try {
            while (ko.isNotEmpty()) {
                val e = ko.first()
                tjener.send(e)
                ko.removeAt(0)
            }
        } catch (e: Exception) {
            return false
        }
        return try {
            _innhold.value = tjener.hent()
            true
        } catch (e: Exception) {
            false
        }
    }

    fun antallIKo(): Int = ko.size

    fun nyttRom(navn: String): Rom {
        val rom = Rom(UUID.randomUUID().toString(), navn)
        _innhold.value = _innhold.value.copy(rom = _innhold.value.rom + rom)
        ko.add(Endring.NyttRom(rom))
        return rom
    }

    fun nyOppgave(o: Oppgave) {
        if (_innhold.value.oppgaver.none { it.id == o.id }) {
            _innhold.value = _innhold.value.copy(oppgaver = _innhold.value.oppgaver + o)
        }
        ko.add(Endring.NyOppgave(o))
    }

    fun endreOppgave(id: String, felt: Map<String, Any?>) {
        val gammel = _innhold.value.oppgaver.firstOrNull { it.id == id } ?: return
        val filtrert = filtrerEndret(gammel, felt)
        if (filtrert.isEmpty()) return
        _innhold.value = _innhold.value.copy(oppgaver = _innhold.value.oppgaver.map { if (it.id == id) it.medFelt(filtrert) else it })
        ko.add(Endring.EndreOppgave(id, filtrert))
    }

    private fun filtrerEndret(gammel: Oppgave, felt: Map<String, Any?>): Map<String, Any?> {
        val ny = try { gammel.medFelt(felt) } catch (e: Exception) { return felt }
        val resultat = mutableMapOf<String, Any?>()
        for ((k, v) in felt) {
            val gammelVerdi = when (k) {
                "navn" -> gammel.navn; "intervallDager" -> gammel.intervallDager; "innsats" -> gammel.innsats
                "hvem" -> gammel.hvem; "sistGjort" -> gammel.sistGjort; "pauset" -> gammel.pauset
                "maaneder" -> gammel.maaneder; "tur" -> gammel.tur; "slettet" -> gammel.slettet; "romId" -> gammel.romId
                else -> null
            }
            if (gammelVerdi != v) resultat[k] = v
        }
        return resultat
    }

    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort {
        val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato)
        val oppgave = _innhold.value.oppgaver.firstOrNull { it.id == oppgaveId }
        if (oppgave != null) forGjort[g.id] = oppgave
        _innhold.value = _innhold.value.copy(gjort = _innhold.value.gjort + g)
        ko.add(Endring.NyGjort(g))
        if (oppgave != null) {
            val nySist = if (oppgave.sistGjort == null || dato.isAfter(oppgave.sistGjort)) dato else oppgave.sistGjort
            val nyTur = if (oppgave.hvem == Hvem.ANNENHVER) if (oppgave.tur == Person.ANNA) Person.BJORN else Person.ANNA else oppgave.tur
            val felt = mutableMapOf<String, Any?>()
            if (nySist != oppgave.sistGjort) felt["sistGjort"] = nySist
            if (nyTur != oppgave.tur) felt["tur"] = nyTur
            if (felt.isNotEmpty()) {
                _innhold.value = _innhold.value.copy(oppgaver = _innhold.value.oppgaver.map { if (it.id == oppgaveId) it.medFelt(felt) else it })
                ko.add(Endring.EndreOppgave(oppgaveId, felt))
            }
        }
        return g
    }

    fun angre(gjortId: String) {
        val gjort = _innhold.value.gjort.firstOrNull { it.id == gjortId } ?: return
        val gjortForOppgave = _innhold.value.gjort.filter { it.oppgaveId == gjort.oppgaveId }
        val varNyeste = gjortForOppgave.maxByOrNull { it.dato }?.id == gjortId
        val gjordEtter = _innhold.value.gjort.filter { it.id != gjortId }
        _innhold.value = _innhold.value.copy(gjort = gjordEtter)
        ko.add(Endring.SlettGjort(gjortId))
        val oppgave = _innhold.value.oppgaver.firstOrNull { it.id == gjort.oppgaveId }
        if (oppgave != null) {
            val gjenstående = gjordEtter.filter { it.oppgaveId == gjort.oppgaveId }
            val nySist = if (gjenstående.isNotEmpty()) gjenstående.maxByOrNull { it.dato }?.dato else forGjort[gjortId]?.sistGjort
            val felt = mutableMapOf<String, Any?>()
            if (nySist != oppgave.sistGjort) felt["sistGjort"] = nySist
            if (varNyeste) {
                val før = forGjort[gjortId]
                if (før != null && før.tur != oppgave.tur) felt["tur"] = før.tur
            }
            if (felt.isNotEmpty()) {
                _innhold.value = _innhold.value.copy(oppgaver = _innhold.value.oppgaver.map { if (it.id == gjort.oppgaveId) it.medFelt(felt) else it })
                ko.add(Endring.EndreOppgave(gjort.oppgaveId, felt))
            }
        }
        forGjort.remove(gjortId)
    }
}
