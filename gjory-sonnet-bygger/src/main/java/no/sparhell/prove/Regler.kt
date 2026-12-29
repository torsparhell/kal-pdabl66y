package no.sparhell.prove

import java.text.Normalizer
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        val sist = o.sistGjort
        var dag: LocalDate = iDag
        if (sist != null) {
            dag = sist.plusDays(o.intervallDager.toLong())
            // Går én dag om gangen, så nye feriedager innenfor det skjøvne forfallet også teller.
            var d = sist.plusDays(1)
            while (!d.isAfter(dag)) {
                if (ferier.any { !d.isBefore(it.fra) && !d.isAfter(it.til) }) dag = dag.plusDays(1)
                d = d.plusDays(1)
            }
        }
        val maaneder = o.maaneder.filter { it in 1..12 }.toSet()
        if (maaneder.isEmpty()) return dag
        if (dag.monthValue !in maaneder) dag = nesteSesongstart(dag, maaneder)
        if (dag.isBefore(iDag) && iDag.monthValue !in maaneder) dag = nesteSesongstart(iDag, maaneder)
        return dag
    }

    private fun nesteSesongstart(etter: LocalDate, maaneder: Set<Int>): LocalDate {
        var m = YearMonth.from(etter).plusMonths(1)
        while (m.monthValue !in maaneder) m = m.plusMonths(1)
        return m.atDay(1)
    }

    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? =
        forfall(o, iDag, ferier)?.let { ChronoUnit.DAYS.between(iDag, it).toInt() }

    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String {
        val d = dagerIgjen(o, iDag, ferier) ?: return "På pause"
        return when {
            o.sistGjort == null && d <= 0 -> "Aldri gjort"
            d == 0 -> "I dag"
            d == 1 -> "I morgen"
            d > 1 -> "Om $d dager"
            d == -1 -> "1 dag over"
            else -> "${-d} dager over"
        }
    }

    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> =
        oppgaver.filter { bare == null || erFor(it, bare) }
            .mapNotNull { o -> forfall(o, iDag, ferier)?.takeIf { !it.isAfter(iDag) }?.let { o to it } }
            .sortedWith(compareBy<Pair<Oppgave, LocalDate>> { it.second }.thenBy { sorteringsnokkel(it.first.navn) })
            .map { it.first }

    private fun erFor(o: Oppgave, p: Person): Boolean = when (o.hvem) {
        Hvem.BEGGE -> true
        Hvem.ANNENHVER -> o.tur == p
        Hvem.ANNA -> p == Person.ANNA
        Hvem.BJORN -> p == Person.BJORN
    }

    /** Norsk rekkefølge uten å være avhengig av språkdata på telefonen: æ, ø og å kommer etter z. */
    private fun sorteringsnokkel(navn: String): String = buildString {
        for (c in navn.lowercase()) {
            when (c) {
                'æ', 'ä' -> append('{')
                'ø', 'ö' -> append('|')
                'å' -> append('}')
                else -> append(Normalizer.normalize(c.toString(), Normalizer.Form.NFD)[0])
            }
        }
    }

    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        val iMaaneden = gjort.filter { YearMonth.from(it.dato) == maaned }.groupBy { it.dato.dayOfMonth }
        return (1..maaned.lengthOfMonth()).map { dag ->
            val d = iMaaneden[dag].orEmpty()
            Dag(dag, d.count { it.person == Person.ANNA }, d.count { it.person == Person.BJORN })
        }
    }

    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        var anna = 0
        var bjorn = 0
        return perDag(gjort, maaned).map {
            anna += it.anna
            bjorn += it.bjorn
            Dag(it.dag, anna, bjorn)
        }
    }
}
