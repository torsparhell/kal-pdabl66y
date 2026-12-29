package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? = TODO()
    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? = TODO()
    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String = TODO()
    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> = TODO()
    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> = TODO()
    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> = TODO()
}
