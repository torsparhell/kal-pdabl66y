package no.sparhell.prove

import java.time.LocalDate
import java.util.IdentityHashMap
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Telefonens kopi av dataene, og koen til tjeneren. Signaturene kan ikke endres, men mer kan legges til. */
class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold

    private val ko = ArrayDeque<Endring>()

    /** Øker for hver lokale endring, så appen vet når den skal synke. */
    private val _endringer = MutableStateFlow(0)
    val endringer: StateFlow<Int> = _endringer

    /** Tilstanden før en Gjort, og id-ene til de Gjort på oppgaven som fantes da. */
    private data class Foer(val sist: LocalDate?, val tur: Person, val kjente: Set<String>)
    private val foer = mutableMapOf<String, Foer>()

    /** Endringer av sistGjort som ikke skal sendes når tjeneren har en nyere dato enn denne. */
    private val vern = IdentityHashMap<Endring, LocalDate>()

    /** Én synk om gangen. Egen lås, så hovedtråden aldri venter på nettet. */
    private val synkLaas = Any()

    /** Sender koen, henter alt og viser det. Aldri unntak. */
    fun synk(): Boolean = synchronized(synkLaas) {
        try {
            while (true) {
                val e = synchronized(this) { ko.firstOrNull() } ?: break
                val ut = tilSending(e)
                if (ut != null) tjener.send(ut)
                synchronized(this) {
                    ko.removeFirst()
                    vern.remove(e)
                }
            }
            val hentet = tjener.hent()
            synchronized(this) {
                _innhold.value = ko.fold(hentet) { acc, e -> applyEndring(acc, e) }
            }
            true
        } catch (e: Exception) {
            false
        }
    }

    /** Tar bort sistGjort når den andre telefonen alt har sendt en nyere dato. Null: ingenting igjen å sende. */
    private fun tilSending(e: Endring): Endring? {
        if (e !is Endring.EndreOppgave || "sistGjort" !in e.felt) return e
        val grense = synchronized(this) { vern[e] } ?: return e
        val paaTjener = tjener.hent().oppgaver.find { it.id == e.id }?.sistGjort ?: return e
        if (!paaTjener.isAfter(grense)) return e
        val rest = e.felt - "sistGjort"
        return if (rest.isEmpty()) null else e.copy(felt = rest)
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
        val kjente = _innhold.value.gjort.filter { it.oppgaveId == oppgaveId }.map { it.id }.toSet()
        lokalt(Endring.NyGjort(g))
        val o = _innhold.value.oppgaver.find { it.id == oppgaveId }
        if (o != null) {
            foer[g.id] = Foer(o.sistGjort, o.tur, kjente)
            val nySist = if (o.sistGjort == null || dato.isAfter(o.sistGjort)) dato else o.sistGjort
            val felt = mutableMapOf<String, Any?>()
            felt["sistGjort"] = nySist
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = andre(person)
            endreVernet(o.id, felt, dato)
        }
        return g
    }

    /** Regel 11. */
    @Synchronized
    fun angre(gjortId: String) {
        val g = _innhold.value.gjort.find { it.id == gjortId } ?: return
        lokalt(Endring.SlettGjort(gjortId))
        val snap = foer.remove(gjortId)
        val o = _innhold.value.oppgaver.find { it.id == g.oppgaveId } ?: return
        val igjen = _innhold.value.gjort.filter { it.oppgaveId == g.oppgaveId }
        val felt = mutableMapOf<String, Any?>()
        if (snap != null) {
            // Det som var før, eller en nyere Gjort som er igjen.
            val senere = igjen.filter { it.id !in snap.kjente }
            val nyere = igjen.filter { it.id !in snap.kjente || it.dato.isAfter(g.dato) }
            felt["sistGjort"] = (nyere.map { it.dato } + listOfNotNull(snap.sist)).maxOrNull()
            if (senere.isEmpty()) felt["tur"] = snap.tur
            // Senere Gjort skal ikke angres tilbake til den som nå er borte.
            for ((id, s) in foer.toList()) {
                if (gjortId !in s.kjente) continue
                val mellom = senere.filter { it.id in s.kjente }
                foer[id] = s.copy(
                    sist = if (s.sist == g.dato) (mellom.map { it.dato } + listOfNotNull(snap.sist)).maxOrNull() else s.sist,
                    tur = if (mellom.isEmpty()) snap.tur else s.tur,
                )
            }
        } else {
            // Gjort fra en annen telefon: regn ut fra dem som er igjen.
            val nyeste = igjen.maxByOrNull { it.dato }
            if (o.sistGjort == g.dato) felt["sistGjort"] = nyeste?.dato
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = if (nyeste == null) g.person else andre(nyeste.person)
        }
        endreVernet(o.id, felt, g.dato)
    }

    private fun endreVernet(id: String, felt: Map<String, Any?>, grense: LocalDate) {
        val antall = ko.size
        endreOppgave(id, felt)
        if (ko.size > antall) vern[ko.last()] = grense
    }

    private fun andre(p: Person): Person = if (p == Person.ANNA) Person.BJORN else Person.ANNA

    /** Viser endringen med en gang og legger den i koen. */
    private fun lokalt(e: Endring) {
        _innhold.value = applyEndring(_innhold.value, e)
        ko.addLast(e)
        _endringer.value += 1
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
