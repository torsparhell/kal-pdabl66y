package no.sparhell.prove
import java.time.*
object Regler {
    private fun neste(fra: LocalDate, m: Set<Int>): LocalDate { var x = fra.withDayOfMonth(1).plusMonths(1); while (x.monthValue !in m) x = x.plusMonths(1); return x }
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        val s = o.sistGjort; var f = iDag
        if (s != null) { var igjen = o.intervallDager; f = s; while (igjen > 0) { f = f.plusDays(1); if (ferier.none { f >= it.fra && f <= it.til }) igjen-- } }
        if (o.maaneder.isNotEmpty()) { if (f.monthValue !in o.maaneder) f = neste(f, o.maaneder); if (f < iDag && iDag.monthValue !in o.maaneder) f = neste(iDag, o.maaneder) }
        return f
    }
    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()) = forfall(o, iDag, ferier)?.let { java.time.temporal.ChronoUnit.DAYS.between(iDag, it).toInt() }
    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String { val n = dagerIgjen(o, iDag, ferier) ?: return "På pause"; return when { o.sistGjort == null && n == 0 -> "Aldri gjort"; n == 0 -> "I dag"; n == 1 -> "I morgen"; n > 1 -> "Om $n dager"; n == -1 -> "1 dag over"; else -> "${-n} dager over" } }
    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> { val c = java.text.Collator.getInstance(java.util.Locale("nb", "NO"))
        return oppgaver.filter { (dagerIgjen(it, iDag, ferier) ?: 1) <= 0 && (bare == null || it.hvem == Hvem.BEGGE || it.hvem.name == bare.name || it.hvem == Hvem.ANNENHVER && it.tur == bare) }.sortedWith(compareBy<Oppgave> { dagerIgjen(it, iDag, ferier) }.thenComparator { a, b -> c.compare(a.navn, b.navn) }) }
    fun perDag(gjort: List<Gjort>, maaned: YearMonth) = (1..maaned.lengthOfMonth()).map { n -> val g = gjort.filter { it.dato == maaned.atDay(n) }; Dag(n, g.count { it.person == Person.ANNA }, g.count { it.person == Person.BJORN }) }
    fun samlet(gjort: List<Gjort>, maaned: YearMonth): List<Dag> { var a = 0; var b = 0; return perDag(gjort, maaned).map { a += it.anna; b += it.bjorn; Dag(it.dag, a, b) } }
}
