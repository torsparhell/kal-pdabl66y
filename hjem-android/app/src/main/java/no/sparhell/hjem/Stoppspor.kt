package no.sparhell.hjem

/**
 * Gjør Androids egen rapport om et stopp til tekst: hvilken tråd det var, og funksjonene den sto i. Resten av rapporten (minnet,
 * loggen, filene) leses aldri. Formatet er Androids «tombstone.proto»; bare feltene som trengs, er med.
 */
object Stoppspor {
    private class Felt(val nr: Int, val tall: Long, val fra: Int, val til: Int)

    private fun felter(d: ByteArray, fra: Int, til: Int): List<Felt> {
        var i = fra
        fun varint(): Long { var v = 0L; var s = 0; while (true) { val b = d[i++].toInt(); v = v or ((b and 127).toLong() shl s); if (b >= 0) return v; s += 7 } }
        val ut = mutableListOf<Felt>()
        while (i < til) {
            val n = varint(); val nr = (n ushr 3).toInt()
            when ((n and 7).toInt()) {
                0 -> ut += Felt(nr, varint(), 0, 0)
                1 -> i += 8
                2 -> { val l = varint().toInt(); require(l >= 0 && i + l <= til); ut += Felt(nr, 0, i, i + l); i += l }
                5 -> i += 4
                else -> error("ukjent felt")
            }
        }
        return ut
    }

    fun krasj(d: ByteArray): String {
        val alt = felter(d, 0, d.size)
        fun List<Felt>.tekst(nr: Int) = firstOrNull { it.nr == nr }?.let { String(d, it.fra, it.til - it.fra) }.orEmpty()
        val tid = alt.firstOrNull { it.nr == 6 }?.tall
        val signal = alt.firstOrNull { it.nr == 10 }?.let { felter(d, it.fra, it.til) }.orEmpty()
        // threads: tråd-id → tråden
        val trad = alt.filter { it.nr == 16 }.map { felter(d, it.fra, it.til) }.firstOrNull { p -> p.any { it.nr == 1 && it.tall == tid } }
            ?.firstOrNull { it.nr == 2 }?.let { felter(d, it.fra, it.til) }.orEmpty()
        val linjer = trad.filter { it.nr == 4 }.take(120).mapIndexed { n, f ->
            val r = felter(d, f.fra, f.til)
            "#%02d %s %s (%x)".format(n, r.tekst(6).substringAfterLast('/'), r.tekst(4).take(300), r.firstOrNull { it.nr == 1 }?.tall ?: 0L)
        }
        return (listOf("${trad.tekst(2)}: ${signal.tekst(2)} ${signal.tekst(4)}".trim()) + linjer).joinToString("\n")
    }

    /** Hovedtråden og trådene til React Native, der en frys sitter */
    fun frys(t: String): String = t.split("\n\n").filter { it.startsWith("\"main\"") || it.startsWith("\"mqt_") }.joinToString("\n\n").ifEmpty { "uten spor" }
}
