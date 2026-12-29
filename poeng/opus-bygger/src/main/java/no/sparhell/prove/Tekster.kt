package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit

private val Maaneder = listOf(
    "januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember",
)

fun maanedsnavn(m: YearMonth): String = "${Maaneder[m.monthValue - 1]} ${m.year}"

fun datotekst(d: LocalDate): String = "${d.dayOfMonth}. ${Maaneder[d.monthValue - 1]} ${d.year}"

fun Hvem.tekst(): String = when (this) {
    Hvem.BEGGE -> "Begge"
    Hvem.ANNENHVER -> "Annenhver"
    Hvem.ANNA -> "Anna"
    Hvem.BJORN -> "Bjørn"
}

fun innsatsTekst(innsats: Int): String = when (innsats) {
    1 -> "Lett"
    2 -> "Middels"
    else -> "Tung"
}

fun intervallTekst(dager: Int): String = if (dager == 1) "Hver dag" else "Hver $dager. dag"

/** Linjen under statusen, for eksempel «Hver 7. dag · Bjørns tur». */
fun detaljer(o: Oppgave): String {
    val hvem = when (o.hvem) {
        Hvem.BEGGE -> "Begge"
        Hvem.ANNENHVER -> "${o.tur.navn}s tur"
        Hvem.ANNA -> "Bare Anna"
        Hvem.BJORN -> "Bare Bjørn"
    }
    return "${intervallTekst(o.intervallDager)} · $hvem"
}

/** Når oppgaven sist ble gjort, og av hvem når det finnes en avkryssing for den datoen. */
fun sistGjortTekst(o: Oppgave, gjort: List<Gjort>): String {
    val dato = o.sistGjort ?: return "Oppgaven er ikke gjort ennå"
    val person = gjort.lastOrNull { it.oppgaveId == o.id && it.dato == dato }?.person
    return "Sist gjort ${datotekst(dato)}" + if (person == null) "" else " av ${person.navn}"
}

/** Hvor mye av tiden som er igjen til forfall: 1 = nettopp gjort, 0 = bør gjøres. null når oppgaven er på pause. */
fun andelIgjen(o: Oppgave, iDag: LocalDate): Float? {
    val forfall = Regler.forfall(o, iDag) ?: return null
    val igjen = ChronoUnit.DAYS.between(iDag, forfall)
    val hele = o.sistGjort?.let { ChronoUnit.DAYS.between(it, forfall) } ?: o.intervallDager.toLong()
    return (igjen.toFloat() / hele.coerceAtLeast(1L).toFloat()).coerceIn(0f, 1f)
}

/** Antall dager skrevet i et felt, eller null når det ikke går an å bruke. */
fun lesDager(tekst: String): Int? = tekst.toIntOrNull()?.takeIf { it in 1..3650 }
