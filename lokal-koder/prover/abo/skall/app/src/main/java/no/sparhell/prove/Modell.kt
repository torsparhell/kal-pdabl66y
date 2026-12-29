package no.sparhell.prove

import java.time.LocalDate

// LÅST FIL: typene er gitt og kan ikke endres.
data class Abonnement(
    val id: String, val navn: String, val prisOre: Int, val start: LocalDate, val hverMaaned: Int = 1, val delesMed: Int = 1, val stoppet: LocalDate? = null,
)
data class Trekk(val abonnementId: String, val navn: String, val dato: LocalDate, val ore: Int)
