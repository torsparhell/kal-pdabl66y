package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {

    /** Regel 1, 2 og 3. */
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        val raa = o.sistGjort?.plusDays(o.intervallDager.toLong()) ?: iDag
        return sesong(o, ferieforskjoyv(o, raa, ferier), iDag)
    }

    /** Regel 4. */
    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? =
        forfall(o, iDag, ferier)?.let { ChronoUnit.DAYS.between(iDag, it).toInt() }

    /** Regel 5. */
    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String {
        if (o.pauset || o.slettet) return "På pause"
        val f = forfall(o, iDag, ferier) ?: return "På pause"
        val n = ChronoUnit.DAYS.between(iDag, f)
        if (o.sistGjort == null && n == 0L) return "Aldri gjort"
        return when {
            n == 0L -> "I dag"
            n == 1L -> "I morgen"
            n > 1L -> "Om $n dager"
            n == -1L -> "1 dag over"
            else -> "${-n} dager over"
        }
    }

    /** Regel 6. */
    fun aaGjore(
        oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList(),
    ): List<Oppgave> = oppgaver
        .mapNotNull { o ->
            if (o.slettet || o.pauset) return@mapNotNull null
            if (bare != null && !gorNoen(bare, o)) return@mapNotNull null
            val f = forfall(o, iDag, ferier) ?: return@mapNotNull null
            if (f.isAfter(iDag)) return@mapNotNull null
            Triple(f, o, o.navn)
        }
        .sortedWith { x, y ->
            val c = x.first.compareTo(y.first)
            if (c != 0) c else foersteForskjell(navnNokkel(x.third), navnNokkel(y.third))
        }
        .map { it.second }

    /** Regel 7. */
    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> =
        tell(gjort, maaned).map { (d, par) -> Dag(d, par.first, par.second) }

    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        var a = 0
        var b = 0
        return tell(gjort, maaned).map { (d, par) ->
            a += par.first
            b += par.second
            Dag(d, a, b)
        }
    }

    // --- hjelpere ---

    private fun gorNoen(bare: Person, o: Oppgave): Boolean = when (o.hvem) {
        Hvem.BEGGE -> true
        Hvem.ANNA -> bare == Person.ANNA
        Hvem.BJORN -> bare == Person.BJORN
        Hvem.ANNENHVER -> o.tur == bare
    }

    /** Norsk alfabetisk rekkefolge: æ, ø, å bak z. */
    private fun navnNokkel(n: String): List<Int> = n.trim().lowercase(Locale("nb")).map { c ->
        when (c) {
            'æ' -> 123
            'ø' -> 124
            'å' -> 125
            else -> c.code
        }
    }

    /** Sammenligner to ord tegn for tegn. */
    private fun foersteForskjell(a: List<Int>, b: List<Int>): Int {
        for (i in 0 until minOf(a.size, b.size)) {
            val c = a[i].compareTo(b[i])
            if (c != 0) return c
        }
        return a.size.compareTo(b.size)
    }

    /** Regel 2: hver feriedag etter sistGjort og til og med forfallet skyver forfallet en dag. */
    private fun ferieforskjoyv(o: Oppgave, raa: LocalDate, ferier: List<Ferie>): LocalDate {
        if (o.slettet || o.pauset || ferier.isEmpty()) return raa
        val grense = o.sistGjort
        val feriedager = sortedSetOf<LocalDate>()
        for (f in ferier) {
            var d = minOf(f.fra, f.til)
            val slutt = maxOf(f.fra, f.til)
            while (!d.isAfter(slutt) && feriedager.size < 5000) {
                if (grense == null || d.isAfter(grense)) feriedager += d
                d = d.plusDays(1)
            }
        }
        var f = raa
        var trygd = 0
        while (feriedager.contains(f) && trygd++ < 400) f = f.plusDays(1)
        return f
    }

    /** Regel 3. */
    private fun sesong(o: Oppgave, f: LocalDate, iDag: LocalDate): LocalDate {
        if (o.maaneder.isEmpty()) return f
        if (o.sistGjort == null) {
            return if (o.maaneder.contains(iDag.monthValue)) iDag else forsteDag(YearMonth.from(iDag), o.maaneder)
        }
        if (f.isBefore(iDag) && !o.maaneder.contains(iDag.monthValue)) return forsteDag(YearMonth.from(iDag), o.maaneder)
        if (o.maaneder.contains(f.monthValue)) return f
        return forsteDag(YearMonth.from(f), o.maaneder)
    }

    /** Forste dag i den forste maneden i maaneder som kommer etter fraMaaned. */
    private fun forsteDag(fraMaaned: YearMonth, maaneder: Set<Int>): LocalDate {
        var y = fraMaaned.plusMonths(1)
        for (i in 0 until 24) {
            if (maaneder.contains(y.monthValue)) return y.atDay(1)
            y = y.plusMonths(1)
        }
        return fraMaaned.plusMonths(12).atDay(1)
    }

    private fun tell(gjort: List<Gjort>, maaned: YearMonth): Map<Int, Pair<Int, Int>> {
        val a = IntArray(maaned.lengthOfMonth())
        val b = IntArray(maaned.lengthOfMonth())
        for (g in gjort) {
            val d = g.dato
            if (d.year != maaned.year || d.monthValue != maaned.monthValue) continue
            if (d.dayOfMonth < 1 || d.dayOfMonth > maaned.lengthOfMonth()) continue
            if (g.person == Person.ANNA) a[d.dayOfMonth - 1]++ else b[d.dayOfMonth - 1]++
        }
        return (1..maaned.lengthOfMonth()).associateWith { i -> a[i - 1] to b[i - 1] }
    }
}
