package no.sparhell.prove

import java.io.IOException
import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til. */
class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold

    /** Kontroll som gjøres mot tjeneren rett før sending, i tilfelle den andre telefonen har gjort noe nyere. */
    private sealed interface Vern {
        data class EtterGjort(val sistEtter: LocalDate) : Vern
        data class EtterAngre(val kjente: Set<String>) : Vern
    }

    private class Post(val endring: Endring, val vern: Vern? = null)

    /** Hvordan oppgaven var før den første avkryssingen på denne telefonen. */
    private class Logg(val sist: LocalDate?, val tur: Person, val fraFor: Set<String>)

    private val las = Any()
    private val synkLas = Any()
    private var fraTjener = Innhold()
    private val ko = mutableListOf<Post>()
    private var underSending: Post? = null
    private val logger = mutableMapOf<String, Logg>()
    private val gjortPoster = mutableMapOf<String, Pair<Post, Post?>>()

    /** Blokkerer mens nettet brukes, og skal derfor aldri kalles på hovedtråden. */
    fun synk(): Boolean = synchronized(synkLas) {
        try {
            while (true) {
                val post = synchronized(las) { ko.firstOrNull().also { underSending = it } } ?: break
                val endring = kontroller(post)
                if (endring != null) tjener.send(endring)
                synchronized(las) {
                    ko.remove(post)
                    underSending = null
                    if (endring != null) fraTjener = fraTjener.med(endring)
                    vis()
                }
            }
            val alt = tjener.hent()
            synchronized(las) {
                fraTjener = alt
                vis()
            }
            true
        } catch (e: IOException) {
            synchronized(las) { underSending = null }
            false
        }
    }

    fun antallIKo(): Int = synchronized(las) { ko.size }

    fun nyttRom(navn: String): Rom {
        val rom = Rom(UUID.randomUUID().toString(), navn)
        synchronized(las) { leggIKo(Post(Endring.NyttRom(rom))) }
        return rom
    }

    fun nyOppgave(o: Oppgave) {
        synchronized(las) { leggIKo(Post(Endring.NyOppgave(o))) }
    }

    fun endreOppgave(id: String, felt: Map<String, Any?>) {
        synchronized(las) {
            val o = finn(id) ?: return
            val endret = bareEndret(o, felt)
            if (endret.isEmpty()) return
            // Settes dato eller tur for hånd, gjelder ikke lenger det vi husket fra før.
            if ("sistGjort" in endret || "tur" in endret) logger.remove(id)
            leggIKo(Post(Endring.EndreOppgave(id, endret)))
        }
    }

    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort = synchronized(las) {
        val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato)
        val o = finn(oppgaveId)
        if (o != null) {
            logger.getOrPut(oppgaveId) {
                Logg(o.sistGjort, o.tur, _innhold.value.gjort.filter { it.oppgaveId == oppgaveId }.map { it.id }.toSet())
            }
        }
        val ny = Post(Endring.NyGjort(g))
        leggIKo(ny)
        var endre: Post? = null
        if (o != null) {
            val sist = nyeste(o.sistGjort, dato) ?: dato
            val felt = mutableMapOf<String, Any?>("sistGjort" to sist)
            if (o.hvem == Hvem.ANNENHVER) felt["tur"] = person.andre()
            // Tur sendes også når den ser uendret ut her, for tjeneren kan ha en annen verdi.
            val endret = bareEndret(o, felt) + felt.filterKeys { it == "tur" }
            if (endret.isNotEmpty()) {
                endre = Post(Endring.EndreOppgave(oppgaveId, endret), Vern.EtterGjort(sist))
                leggIKo(endre)
            }
        }
        gjortPoster[g.id] = ny to endre
        g
    }

    fun angre(gjortId: String) {
        synchronized(las) {
            val g = _innhold.value.gjort.find { it.id == gjortId } ?: return
            val o = finn(g.oppgaveId)
            val kjente = _innhold.value.gjort.map { it.id }.toSet()
            val poster = gjortPoster.remove(gjortId)

            // Det som ikke er sendt ennå, tas bare ut av køen.
            val nyFjernet = poster != null && taUtAvKo(poster.first)
            poster?.second?.let { taUtAvKo(it) }
            if (!nyFjernet) ko.add(Post(Endring.SlettGjort(gjortId)))
            vis()

            if (o == null) return
            val naa = finn(o.id) ?: return
            val igjen = _innhold.value.gjort.filter { it.oppgaveId == o.id }
            val logg = logger[o.id]
            var sist = o.sistGjort
            var tur = o.tur
            if (logg != null && gjortId !in logg.fraFor) {
                val nye = igjen.filter { it.id !in logg.fraFor }.sortedBy { it.dato }
                sist = nyeste(logg.sist, nye.lastOrNull()?.dato)
                if (o.hvem == Hvem.ANNENHVER) tur = nye.lastOrNull()?.person?.andre() ?: logg.tur
                if (nye.isEmpty()) logger.remove(o.id)
            } else {
                // Avkryssing vi ikke har historikk for: bare den nyeste påvirker oppgaven.
                val forrige = o.sistGjort
                if (forrige != null && !g.dato.isBefore(forrige)) {
                    sist = igjen.maxOfOrNull { it.dato }
                    if (o.hvem == Hvem.ANNENHVER && igjen.none { !it.dato.isBefore(g.dato) }) tur = g.person
                }
            }
            val endret = bareEndret(naa, mapOf("sistGjort" to sist, "tur" to tur))
            if (endret.isNotEmpty()) ko.add(Post(Endring.EndreOppgave(o.id, endret), Vern.EtterAngre(kjente)))
            vis()
        }
    }

    private fun kontroller(post: Post): Endring? {
        val vern = post.vern
        val e = post.endring
        if (vern == null || e !is Endring.EndreOppgave) return e
        val tjenerens = tjener.hent()
        val felt = e.felt.toMutableMap()
        when (vern) {
            is Vern.EtterGjort -> {
                val sist = tjenerens.oppgaver.find { it.id == e.id }?.sistGjort
                if (sist != null && sist.isAfter(vern.sistEtter)) {
                    felt.remove("sistGjort")
                    felt.remove("tur")
                }
            }
            is Vern.EtterAngre -> {
                val ukjent = tjenerens.gjort.filter { it.oppgaveId == e.id && it.id !in vern.kjente }.maxByOrNull { it.dato }
                if (ukjent != null) {
                    felt.remove("tur")
                    if ("sistGjort" in felt) felt["sistGjort"] = nyeste(felt["sistGjort"] as LocalDate?, ukjent.dato)
                }
            }
        }
        return if (felt.isEmpty()) null else Endring.EndreOppgave(e.id, felt)
    }

    private fun taUtAvKo(post: Post): Boolean = post !== underSending && ko.remove(post)

    private fun leggIKo(post: Post) {
        ko.add(post)
        vis()
    }

    private fun vis() {
        _innhold.value = ko.fold(fraTjener) { i, p -> i.med(p.endring) }
    }

    private fun finn(id: String): Oppgave? = _innhold.value.oppgaver.find { it.id == id }

    private fun nyeste(a: LocalDate?, b: LocalDate?): LocalDate? = listOfNotNull(a, b).maxOrNull()

    private fun bareEndret(o: Oppgave, felt: Map<String, Any?>): Map<String, Any?> =
        felt.filter { (k, v) -> o.medFelt(mapOf(k to v)) != o }

    private fun Innhold.med(e: Endring): Innhold = when (e) {
        is Endring.NyttRom -> if (rom.any { it.id == e.rom.id }) this else copy(rom = rom + e.rom)
        is Endring.NyOppgave -> if (oppgaver.any { it.id == e.oppgave.id }) this else copy(oppgaver = oppgaver + e.oppgave)
        is Endring.EndreOppgave -> copy(oppgaver = oppgaver.map { if (it.id == e.id) it.medFelt(e.felt) else it })
        is Endring.NyGjort -> if (gjort.any { it.id == e.gjort.id }) this else copy(gjort = gjort + e.gjort)
        is Endring.SlettGjort -> copy(gjort = gjort.filter { it.id != e.gjortId })
    }
}

fun Person.andre(): Person = if (this == Person.ANNA) Person.BJORN else Person.ANNA
