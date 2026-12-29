package no.sparhell.prove

import java.time.LocalDate

object Lagring {
    private const val V2 = "v2"
    private fun ut(s: String) = s.replace("\\", "\\\\").replace("\n", "\\n").replace("\r", "\\r").replace(";", "\\s")
    private fun inn(s: String): String = Regex("\\\\(.)").replace(s) { when (it.groupValues[1]) { "n" -> "\n"; "r" -> "\r"; "s" -> ";"; else -> "\\" } }
    fun skriv(alle: List<Abonnement>): String = (listOf(V2) + alle.map { a -> listOf(ut(a.id), ut(a.navn), a.prisOre, a.start, a.hverMaaned, a.delesMed, a.stoppet ?: "").joinToString(";") }).joinToString("\n")
    fun les(tekst: String): List<Abonnement> {
        val l = tekst.split("\n").map { it.trimEnd('\r') }.filter { it.isNotBlank() }
        return if (l.firstOrNull() == V2) l.drop(1).mapNotNull { x -> runCatching { val f = x.split(";"); Abonnement(inn(f[0]), inn(f[1]), f[2].toInt(), LocalDate.parse(f[3]), f[4].toInt(), f[5].toInt(), f[6].ifEmpty { null }?.let(LocalDate::parse)) }.getOrNull() }
        else l.mapNotNull { x -> runCatching { val f = x.split(";"); require(f.size == 4); Abonnement(f[0], f[1], ore(f[2])!!, LocalDate.parse(f[3])) }.getOrNull() }
    }
    fun ore(s: String): Int? = runCatching { s.trim().replace(" ", "").replace(",", ".").toBigDecimal().movePointRight(2).toBigIntegerExact().intValueExact() }.getOrNull()
}
