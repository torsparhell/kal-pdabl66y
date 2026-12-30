package no.sparhell.prove

import java.time.LocalDate

// LÅST FIL: typene er gitt og kan ikke endres.
enum class Person(val navn: String) { ANNA("Anna"), BJORN("Bjørn") }
enum class Hvem { BEGGE, ANNENHVER, ANNA, BJORN }
data class Rom(val id: String, val navn: String)
/** innsats 1 = lett, 2 = middels, 3 = tung. maaneder tom = hele året. tur brukes bare når hvem = ANNENHVER. */
data class Oppgave(
    val id: String, val romId: String, val navn: String, val intervallDager: Int, val innsats: Int = 1, val hvem: Hvem = Hvem.BEGGE,
    val sistGjort: LocalDate? = null, val pauset: Boolean = false, val maaneder: Set<Int> = emptySet(), val tur: Person = Person.ANNA, val slettet: Boolean = false,
)
data class Gjort(val id: String, val oppgaveId: String, val person: Person, val dato: LocalDate)
data class Ferie(val fra: LocalDate, val til: LocalDate)
data class Dag(val dag: Int, val anna: Int, val bjorn: Int)

/** Én endring som sendes til tjeneren. */
sealed interface Endring {
    data class NyttRom(val rom: Rom) : Endring
    data class NyOppgave(val oppgave: Oppgave) : Endring
    /** Bare feltene som faktisk er endret. Nøkler: navn, intervallDager, innsats, hvem, sistGjort, pauset, maaneder, tur, slettet, romId. */
    data class EndreOppgave(val id: String, val felt: Map<String, Any?>) : Endring
    data class NyGjort(val gjort: Gjort) : Endring
    data class SlettGjort(val gjortId: String) : Endring
}
data class Innhold(val rom: List<Rom> = emptyList(), val oppgaver: List<Oppgave> = emptyList(), val gjort: List<Gjort> = emptyList())

/** Den delte databasen. Kaster java.io.IOException når nettet er borte. */
interface Tjener { fun send(e: Endring); fun hent(): Innhold }

/** Falsk tjener i minnet, delt av flere telefoner. */
class MinneTjener(var innhold: Innhold = Innhold()) : Tjener {
    var nede = false
    val mottatt = mutableListOf<Endring>()
    override fun hent(): Innhold { if (nede) throw java.io.IOException("nede"); return innhold }
    override fun send(e: Endring) {
        if (nede) throw java.io.IOException("nede")
        mottatt += e
        val i = innhold
        innhold = when (e) {
            is Endring.NyttRom -> if (i.rom.any { it.id == e.rom.id }) i else i.copy(rom = i.rom + e.rom)
            is Endring.NyOppgave -> if (i.oppgaver.any { it.id == e.oppgave.id }) i else i.copy(oppgaver = i.oppgaver + e.oppgave)
            is Endring.EndreOppgave -> i.copy(oppgaver = i.oppgaver.map { if (it.id == e.id) it.medFelt(e.felt) else it })
            is Endring.NyGjort -> if (i.gjort.any { it.id == e.gjort.id }) i else i.copy(gjort = i.gjort + e.gjort)
            is Endring.SlettGjort -> i.copy(gjort = i.gjort.filter { it.id != e.gjortId })
        }
    }
}
@Suppress("UNCHECKED_CAST")
fun Oppgave.medFelt(f: Map<String, Any?>): Oppgave = f.entries.fold(this) { o, (k, v) -> when (k) {
    "navn" -> o.copy(navn = v as String); "intervallDager" -> o.copy(intervallDager = v as Int); "innsats" -> o.copy(innsats = v as Int); "hvem" -> o.copy(hvem = v as Hvem)
    "sistGjort" -> o.copy(sistGjort = v as LocalDate?); "pauset" -> o.copy(pauset = v as Boolean); "maaneder" -> o.copy(maaneder = v as Set<Int>); "tur" -> o.copy(tur = v as Person)
    "slettet" -> o.copy(slettet = v as Boolean); "romId" -> o.copy(romId = v as String); else -> error("Ukjent felt $k")
} }
