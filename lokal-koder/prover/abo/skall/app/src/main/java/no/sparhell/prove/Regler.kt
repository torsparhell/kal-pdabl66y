package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {
    fun nesteTrekk(a: Abonnement, iDag: LocalDate): LocalDate? = TODO()
    fun minAndel(a: Abonnement): Int = TODO()
    fun iMaaned(alle: List<Abonnement>, maaned: YearMonth): List<Trekk> = TODO()
    fun perAar(a: Abonnement): Int = TODO()
    fun beloep(ore: Int): String = TODO()
}
