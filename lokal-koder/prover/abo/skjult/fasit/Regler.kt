package no.sparhell.prove

import java.text.Collator
import java.time.LocalDate
import java.time.YearMonth
import java.util.Locale

object Regler {
    private fun trekk(a: Abonnement) = generateSequence(0L) { it + 1 }.map { a.start.plusMonths(it * a.hverMaaned) }.takeWhile { a.stoppet == null || it < a.stoppet }
    fun nesteTrekk(a: Abonnement, iDag: LocalDate): LocalDate? = trekk(a).firstOrNull { it >= iDag }
    fun minAndel(a: Abonnement): Int = (a.prisOre + a.delesMed - 1) / a.delesMed
    fun iMaaned(alle: List<Abonnement>, maaned: YearMonth): List<Trekk> {
        val c = Collator.getInstance(Locale("nb", "NO"))
        return alle.flatMap { a -> trekk(a).takeWhile { YearMonth.from(it) <= maaned }.filter { YearMonth.from(it) == maaned }.map { Trekk(a.id, a.navn, it, minAndel(a)) }.toList() }
            .sortedWith(compareBy<Trekk> { it.dato }.thenComparing({ it.navn }, c))
    }
    fun perAar(a: Abonnement): Int = ((minAndel(a) * 24L + a.hverMaaned) / (2L * a.hverMaaned)).toInt()
    fun beloep(ore: Int): String {
        val k = (ore / 100).toString().reversed().chunked(3).joinToString(" ").reversed()
        return if (ore % 100 == 0) "$k kr" else "$k,${(ore % 100).toString().padStart(2, '0')} kr"
    }
}
