package no.sparhell.prove

import java.time.LocalDate
import java.util.UUID
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
 *
 * Det som vises er alltid [base] (sist kjente innhold på tjeneren) med køen lagt oppå. Kan brukes fra flere tråder:
 * [laas] holdes bare et øyeblikk, aldri mens vi venter på nettet.
 */
class Lager(private val tjener: Tjener) {
    private val _innhold = MutableStateFlow(Innhold())
    val innhold: StateFlow<Innhold> = _innhold

    private val laas = Any()
    private val synkLaas = Any()
    private var base = Innhold()
    private val ko = mutableListOf<Post>()
    private val logg = mutableListOf<Avkryssing>()

    /** Sender køen i rekkefølge og henter alt. Venter på nettet, så aldri kall den på hovedtråden. */
    fun synk(): Boolean = synchronized(synkLaas) {
        try {
            var fersk: Innhold? = null
            while (true) {
                val post = synchronized(laas) { ko.firstOrNull() } ?: break
                val endring = if (post.vakt == null) {
                    post.endring
                } else {
                    // Den andre telefonen kan ha krysset av i mellomtiden, så se hva tjeneren har nå.
                    val naa = fersk ?: tjener.hent()
                    fersk = naa
                    tilpass(post, naa)
                }
                if (endring != null) {
                    tjener.send(endring)
                    fersk = fersk?.let { bruk(it, endring) }
                }
                synchronized(laas) {
                    ko.removeAt(0)
                    if (endring != null) base = bruk(base, endring)
                    vis()
                }
            }
            val hentet = tjener.hent()
            synchronized(laas) {
                base = hentet
                vis()
            }
            true
        } catch (e: Exception) {
            false // det som ikke er sendt, ligger fortsatt i køen
        }
    }

    fun antallIKo(): Int = synchronized(laas) { ko.size }

    fun nyttRom(navn: String): Rom {
        val rom = Rom(UUID.randomUUID().toString(), navn.trim())
        synchronized(laas) { leggIKo(Post(Endring.NyttRom(rom))) }
        return rom
    }

    fun nyOppgave(o: Oppgave) {
        synchronized(laas) { leggIKo(Post(Endring.NyOppgave(o))) }
    }

    /** Sender bare feltene som er annerledes enn før. */
    fun endreOppgave(id: String, felt: Map<String, Any?>) {
        synchronized(laas) {
            val o = finn(id)
            // Ukjente felt skal stoppe her, ikke i køen.
            (o ?: Oppgave(id, "", "", 1)).medFelt(felt)
            val endret = if (o == null) felt.toMap() else felt.filter { (navn, verdi) -> o.medFelt(mapOf(navn to verdi)) != o }
            if (endret.isNotEmpty()) leggIKo(Post(Endring.EndreOppgave(id, endret)))
        }
    }

    fun gjort(oppgaveId: String, person: Person, dato: LocalDate): Gjort {
        val g = Gjort(UUID.randomUUID().toString(), oppgaveId, person, dato)
        synchronized(laas) {
            val o = finn(oppgaveId)
            val tidligere = gjortPaa(oppgaveId)
            leggIKo(Post(Endring.NyGjort(g)))
            if (o != null) {
                logg += Avkryssing(g, o.sistGjort, o.tur, tidligere.any { it.dato == o.sistGjort }, tidligere.map { it.id }.toSet())
                val tur = if (o.hvem == Hvem.ANNENHVER) denAndre(person) else o.tur
                settTilstand(o, nyeste(o.sistGjort, dato), tur, Vakt(g, false, tidligere.map { it.id }.toSet() + g.id))
            }
        }
        return g
    }

    fun angre(gjortId: String) {
        synchronized(laas) {
            val g = _innhold.value.gjort.find { it.id == gjortId } ?: return
            val alle = gjortPaa(g.oppgaveId)
            val igjen = alle.filter { it.id != gjortId }
            leggIKo(Post(Endring.SlettGjort(gjortId)))

            val plass = logg.indexOfFirst { it.gjort.id == gjortId }
            val egen = if (plass >= 0) logg.removeAt(plass) else null
            val o = finn(g.oppgaveId) ?: return
            val vakt = Vakt(g, true, alle.map { it.id }.toSet())
            val nyereIgjen = nyesteDato(igjen.filter { !it.dato.isBefore(g.dato) })

            if (egen == null) {
                // Krysset av på en annen telefon: vi vet ikke hva som var før, bare hva som er igjen.
                val varSist = o.sistGjort == g.dato
                val sist = if (varSist) nyesteDato(igjen) else nyeste(o.sistGjort, nyereIgjen)
                val tur = if (varSist && nyereIgjen == null && o.hvem == Hvem.ANNENHVER) g.person else o.tur
                settTilstand(o, sist, tur, vakt)
                return
            }

            // Datoen fra før kan ha kommet fra en avkryssing som siden er angret på den andre telefonen.
            val foerErBorte = egen.foerVarGjort && igjen.none { it.dato == egen.foerSist }
            var sist = if (foerErBorte) nyesteDato(igjen) else egen.foerSist
            val senere = logg.drop(plass).filter { it.gjort.oppgaveId == g.oppgaveId }
            // Senere avkryssinger husker denne som «før». Gi dem det som var før denne i stedet.
            senere.firstOrNull()?.foerTur = egen.foerTur
            for (s in senere) {
                if (s.foerSist == g.dato && igjen.none { it.dato == g.dato }) {
                    s.foerSist = sist
                    s.foerVarGjort = igjen.any { it.dato == sist }
                }
                sist = nyeste(sist, s.gjort.dato)
            }
            val nyereFraAndre = igjen.any { it.id !in egen.kjente && !it.dato.isBefore(g.dato) }
            val tur = if (senere.isEmpty() && !nyereFraAndre) egen.foerTur else o.tur
            settTilstand(o, nyeste(sist, nyereIgjen), tur, vakt)
        }
    }

    // ---- Under her: kalles bare mens laas holdes (unntatt tilpass og bruk, som ikke rører tilstanden) ----

    private fun finn(id: String): Oppgave? = _innhold.value.oppgaver.find { it.id == id }

    private fun gjortPaa(oppgaveId: String): List<Gjort> = _innhold.value.gjort.filter { it.oppgaveId == oppgaveId }

    private fun settTilstand(o: Oppgave, sist: LocalDate?, tur: Person, vakt: Vakt) {
        val felt = mutableMapOf<String, Any?>()
        if (sist != o.sistGjort) felt["sistGjort"] = sist
        if (tur != o.tur) felt["tur"] = tur
        if (felt.isNotEmpty()) leggIKo(Post(Endring.EndreOppgave(o.id, felt), vakt))
    }

    private fun leggIKo(post: Post) {
        ko += post
        vis()
    }

    private fun vis() {
        _innhold.value = ko.fold(base) { i, post -> tilpass(post, i)?.let { bruk(i, it) } ?: i }
    }

    /** Endringen slik den skal være når den møter [i], så den aldri overskriver en nyere avkryssing fra den andre telefonen. */
    private fun tilpass(post: Post, i: Innhold): Endring? {
        val vakt = post.vakt ?: return post.endring
        val e = post.endring as? Endring.EndreOppgave ?: return post.endring
        val ukjente = i.gjort.filter { it.oppgaveId == e.id && it.id !in vakt.kjente }
        val felt = e.felt.toMutableMap()
        val sist = felt["sistGjort"] as LocalDate?
        if (vakt.angret) {
            val nyere = nyesteDato(ukjente.filter { !it.dato.isBefore(vakt.gjort.dato) })
            if (nyere != null) {
                felt.remove("tur")
                if ("sistGjort" in felt) felt["sistGjort"] = nyeste(sist, nyere)
            }
        } else {
            val hosTjener = i.oppgaver.find { it.id == e.id }?.sistGjort
            if (sist != null && hosTjener != null && hosTjener.isAfter(sist)) felt.remove("sistGjort")
            if (ukjente.any { it.dato.isAfter(vakt.gjort.dato) }) felt.remove("tur")
        }
        return if (felt.isEmpty()) null else Endring.EndreOppgave(e.id, felt)
    }

    private fun bruk(i: Innhold, e: Endring): Innhold = when (e) {
        is Endring.NyttRom -> if (i.rom.any { it.id == e.rom.id }) i else i.copy(rom = i.rom + e.rom)
        is Endring.NyOppgave -> if (i.oppgaver.any { it.id == e.oppgave.id }) i else i.copy(oppgaver = i.oppgaver + e.oppgave)
        is Endring.EndreOppgave -> i.copy(oppgaver = i.oppgaver.map { if (it.id == e.id) it.medFelt(e.felt) else it })
        is Endring.NyGjort -> if (i.gjort.any { it.id == e.gjort.id }) i else i.copy(gjort = i.gjort + e.gjort)
        is Endring.SlettGjort -> i.copy(gjort = i.gjort.filter { it.id != e.gjortId })
    }

    private fun denAndre(p: Person): Person = if (p == Person.ANNA) Person.BJORN else Person.ANNA

    private fun nyeste(a: LocalDate?, b: LocalDate?): LocalDate? = when {
        a == null -> b
        b == null -> a
        a.isAfter(b) -> a
        else -> b
    }

    private fun nyesteDato(gjort: List<Gjort>): LocalDate? = gjort.fold(null as LocalDate?) { d, g -> nyeste(d, g.dato) }

    private class Post(val endring: Endring, val vakt: Vakt? = null)

    /** Følger endringer som kommer av en avkryssing. [kjente] er avkryssingene telefonen visste om da. */
    private class Vakt(val gjort: Gjort, val angret: Boolean, val kjente: Set<String>)

    /** Hva som gjaldt før en avkryssing på denne telefonen, så den kan angres. */
    private class Avkryssing(val gjort: Gjort, var foerSist: LocalDate?, var foerTur: Person, var foerVarGjort: Boolean, val kjente: Set<String>)
}
