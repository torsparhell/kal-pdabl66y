package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit


object Regler {
    private fun nesteMaaned(fra: YearMonth, maaneder: Set<Int>): LocalDate {
        for (offset in 1..12) {
            val ym = fra.plusMonths(offset.toLong())
            if (ym.monthValue in maaneder) return ym.atDay(1)
        }
        return fra.plusMonths(13).atDay(1)
    }

    private fun norskRang(c: Char): Int {
        return when (val l = c.lowercaseChar()) {
            in 'a'..'z' -> l - 'a' + 1
            'æ' -> 27
            'ø' -> 28
            'å' -> 29
            else -> 100 + l.code
        }
    }

    private fun norskSammenlign(a: String, b: String): Int {
        val n = minOf(a.length, b.length)
        for (i in 0 until n) {
            val d = norskRang(a[i]) - norskRang(b[i])
            if (d != 0) return d
        }
        return a.length - b.length
    }

    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        var due = if (o.sistGjort == null) iDag else o.sistGjort.plusDays(o.intervallDager.toLong())
        if (o.sistGjort != null) {
            var candidate = due
            while (true) {
                val feriedager = mutableSetOf<LocalDate>()
                for (f in ferier) {
                    var d = f.fra
                    while (!d.isAfter(candidate) && !d.isAfter(f.til)) {
                        if (d.isAfter(o.sistGjort)) feriedager += d
                        d = d.plusDays(1)
                    }
                }
                val ny = due.plusDays(feriedager.size.toLong())
                if (ny == candidate) break
                candidate = ny
            }
            due = candidate
        }
        if (o.maaneder.isNotEmpty()) {
            if (due.isBefore(iDag) && iDag.monthValue !in o.maaneder) {
                return nesteMaaned(YearMonth.from(iDag), o.maaneder)
            }
            if (due.monthValue !in o.maaneder) {
                return nesteMaaned(YearMonth.from(due), o.maaneder)
            }
        }
        return due
    }

    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? {
        val f = forfall(o, iDag, ferier) ?: return null
        return ChronoUnit.DAYS.between(iDag, f).toInt()
    }

    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String {
        val d = dagerIgjen(o, iDag, ferier) ?: return "På pause"
        if (o.sistGjort == null && d == 0) return "Aldri gjort"
        return when {
            d == 0 -> "I dag"
            d == 1 -> "I morgen"
            d > 1 -> "Om $d dager"
            d == -1 -> "1 dag over"
            else -> "${-d} dager over"
        }
    }

    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> {
        val filtrert = oppgaver.filter { o ->
            val d = dagerIgjen(o, iDag, ferier)
            if (d == null || d > 0) return@filter false
            if (bare == null) return@filter true
            when (o.hvem) {
                Hvem.BEGGE -> true
                Hvem.ANNENHVER -> o.tur == bare
                Hvem.ANNA -> bare == Person.ANNA
                Hvem.BJORN -> bare == Person.BJORN
            }
        }
        return filtrert.sortedWith { a, b ->
            val da = dagerIgjen(a, iDag, ferier) ?: 0
            val db = dagerIgjen(b, iDag, ferier) ?: 0
            if (da != db) return@sortedWith da - db
            val navn = norskSammenlign(a.navn, b.navn)
            if (navn != 0) return@sortedWith navn
            a.id.compareTo(b.id)
        }
    }

    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        val antall = maaned.lengthOfMonth()
        return (1..antall).map { dag ->
            val gj = gjort.filter { it.dato.year == maaned.year && it.dato.monthValue == maaned.monthValue && it.dato.dayOfMonth == dag }
            Dag(dag, gj.count { it.person == Person.ANNA }, gj.count { it.person == Person.BJORN })
        }
    }

    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        var anna = 0
        var bjorn = 0
        return perDag(gjort, maaned).map { d ->
            anna += d.anna
            bjorn += d.bjorn
            Dag(d.dag, anna, bjorn)
        }
    }
}
