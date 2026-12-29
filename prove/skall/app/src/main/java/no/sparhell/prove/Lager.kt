package no.sparhell.prove

import java.time.LocalDate
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til. */
class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold
    fun synk(): Boolean = TODO()
    fun antallIKo(): Int = TODO()
    fun nyttRom(navn: String): Rom = TODO()
    fun nyOppgave(o: Oppgave) { TODO() }
    fun endreOppgave(id: String, felt: Map<String, Any?>) { TODO() }
    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort = TODO()
    fun angre(gjortId: String) { TODO() }
}
