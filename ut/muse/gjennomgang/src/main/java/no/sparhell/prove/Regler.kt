package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        val base = if (o.sistGjort == null) iDag else o.sistGjort.plusDays(o.intervallDager.toLong())
        // Ferie: teller distinkte feriedager etter sistGjort (eller etter i går når aldri gjort) og til og med nåværende forfall, iterativt.
        val lower = o.sistGjort ?: iDag.minusDays(1)
        var candidate = base
        while (true) {
            val days = mutableSetOf<LocalDate>()
            for (f in ferier) {
                var d = f.fra
                while (!d.isAfter(f.til)) {
                    if (d.isAfter(lower) && !d.isAfter(candidate)) days.add(d)
                    d = d.plusDays(1)
                }
            }
            val shifted = base.plusDays(days.size.toLong())
            if (shifted == candidate) break
            candidate = shifted
        }
        var result = candidate
        if (o.maaneder.isNotEmpty()) {
            // Over tid og dagens måned ikke med: første dag i dagens måned.
            if (result.isBefore(iDag) && iDag.monthValue !in o.maaneder) {
                var ym = YearMonth.of(iDag.year, iDag.monthValue)
                for (k in 1..12) {
                    val next = ym.plusMonths(k.toLong())
                    if (next.monthValue in o.maaneder) { result = next.atDay(1); break }
                }
            } else if (result.monthValue !in o.maaneder) {
                var ym = YearMonth.of(result.year, result.monthValue)
                for (k in 1..12) {
                    val next = ym.plusMonths(k.toLong())
                    if (next.monthValue in o.maaneder) { result = next.atDay(1); break }
                }
            }
        }
        return result
    }
    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? {
        val f = forfall(o, iDag, ferier) ?: return null
        return ChronoUnit.DAYS.between(iDag, f).toInt()
    }
    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String {
        if (o.pauset || o.slettet) return "På pause"
        val f = forfall(o, iDag, ferier)
        if (f == null) return "På pause"
        if (o.sistGjort == null && f == iDag) return "Aldri gjort"
        val d = ChronoUnit.DAYS.between(iDag, f).toInt()
        return when {
            d == 0 -> "I dag"
            d == 1 -> "I morgen"
            d > 1 -> "Om $d dager"
            d == -1 -> "1 dag over"
            else -> "${-d} dager over"
        }
    }
    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> {
        val filtered = oppgaver.filter { o ->
            val f = forfall(o, iDag, ferier)
            if (f == null || f.isAfter(iDag)) return@filter false
            if (bare != null) {
                when (o.hvem) {
                    Hvem.BEGGE -> true
                    Hvem.ANNENHVER -> o.tur == bare
                    Hvem.ANNA -> bare == Person.ANNA
                    Hvem.BJORN -> bare == Person.BJORN
                }
            } else true
        }
        return filtered.sortedWith(compareBy({ dagerIgjen(it, iDag, ferier) ?: 0 }, { norskNøkkel(it.navn) }, { it.id }))
    }
    private fun norskNøkkel(navn: String): String {
        return navn.lowercase().replace('æ', '{').replace('ø', '|').replace('å', '}')
    }

    /** Alle oppgaver i visningsrekkefølge: mest over tid først, så navn i norsk alfabetisk rekkefølge. */
    fun sortertRom(oppgaver: List<Oppgave>, iDag: LocalDate, ferier: List<Ferie> = emptyList()): List<Oppgave> =
        oppgaver.filter { !it.slettet }.sortedWith(
            compareBy({ Regler.dagerIgjen(it, iDag, ferier) ?: Int.MAX_VALUE }, { norskNøkkel(it.navn) }, { it.id })
        )
    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        val len = maaned.lengthOfMonth()
        return (1..len).map { day ->
            val entries = gjort.filter { it.dato.year == maaned.year && it.dato.monthValue == maaned.monthValue && it.dato.dayOfMonth == day }
            Dag(day, entries.count { it.person == Person.ANNA }, entries.count { it.person == Person.BJORN })
        }
    }
    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        var a = 0; var b = 0
        return perDag(gjort, maaned).map { d -> a += d.anna; b += d.bjorn; Dag(d.dag, a, b) }
    }
}
