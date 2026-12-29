package no.sparhell.prove

import java.text.Normalizer
import java.time.LocalDate
import java.time.YearMonth
import java.time.temporal.ChronoUnit
import java.util.Locale

/** Regnestykkene. Signaturene kan ikke endres. */
object Regler {
    fun forfall(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): LocalDate? {
        if (o.pauset || o.slettet) return null
        val sist = o.sistGjort
        val dato = if (sist == null) iDag else skyvForFerie(sist, sist.plusDays(o.intervallDager.toLong()), ferier)
        return flyttTilSesong(dato, iDag, o.maaneder)
    }

    fun dagerIgjen(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): Int? =
        forfall(o, iDag, ferier)?.let { ChronoUnit.DAYS.between(iDag, it).toInt() }

    fun statusTekst(o: Oppgave, iDag: LocalDate, ferier: List<Ferie> = emptyList()): String {
        val dager = dagerIgjen(o, iDag, ferier) ?: return "På pause"
        return when {
            o.sistGjort == null && dager == 0 -> "Aldri gjort"
            dager == 0 -> "I dag"
            dager == 1 -> "I morgen"
            dager > 1 -> "Om $dager dager"
            dager == -1 -> "1 dag over"
            else -> "${-dager} dager over"
        }
    }

    fun aaGjore(oppgaver: List<Oppgave>, iDag: LocalDate, bare: Person? = null, ferier: List<Ferie> = emptyList()): List<Oppgave> =
        oppgaver
            .filter { bare == null || gjelder(it, bare) }
            .mapNotNull { o -> dagerIgjen(o, iDag, ferier)?.takeIf { it <= 0 }?.let { o to it } }
            .sortedWith(compareBy({ it.second }, { sorteringsnokkel(it.first.navn) }, { it.first.navn }))
            .map { it.first }

    fun perDag(gjort: List<Gjort>, maaned: YearMonth): List<Dag> {
        val iMaaneden = gjort.filter { YearMonth.from(it.dato) == maaned }
        return (1..maaned.lengthOfMonth()).map { dag ->
            val dagens = iMaaneden.filter { it.dato.dayOfMonth == dag }
            Dag(dag, dagens.count { it.person == Person.ANNA }, dagens.count { it.person == Person.BJORN })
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

    /** Nøkkel som sorterer norsk uansett språk på telefonen: æ, ø, å sist, og é som e. */
    internal fun sorteringsnokkel(navn: String): String = buildString {
        for (tegn in Normalizer.normalize(navn.trim(), Normalizer.Form.NFC).lowercase(Locale.ROOT)) {
            when (tegn) {
                'æ', 'ä' -> append('\uE001')
                'ø', 'ö' -> append('\uE002')
                'å' -> append('\uE003')
                else -> Normalizer.normalize(tegn.toString(), Normalizer.Form.NFD)
                    .filterTo(this) { Character.getType(it) != Character.NON_SPACING_MARK.toInt() }
            }
        }
    }

    private fun gjelder(o: Oppgave, person: Person): Boolean = when (o.hvem) {
        Hvem.BEGGE -> true
        Hvem.ANNENHVER -> o.tur == person
        Hvem.ANNA -> person == Person.ANNA
        Hvem.BJORN -> person == Person.BJORN
    }

    private fun skyvForFerie(sist: LocalDate, forfall: LocalDate, ferier: List<Ferie>): LocalDate {
        var dato = forfall
        var taltTil = sist // alle feriedager til og med denne er talt
        for (f in ferier.sortedBy { it.fra }) {
            if (f.fra.isAfter(dato)) break
            val start = if (f.fra.isAfter(taltTil)) f.fra else taltTil.plusDays(1)
            if (start.isAfter(f.til) || start.isAfter(dato)) continue
            dato = dato.plusDays(ChronoUnit.DAYS.between(start, f.til) + 1)
            taltTil = f.til
        }
        return dato
    }

    private fun flyttTilSesong(dato: LocalDate, iDag: LocalDate, maaneder: Set<Int>): LocalDate {
        if (maaneder.none { it in 1..12 }) return dato
        val iSesong = if (dato.monthValue in maaneder) dato else forsteISesongEtter(dato, maaneder)
        return if (iSesong.isBefore(iDag) && iDag.monthValue !in maaneder) forsteISesongEtter(iDag, maaneder) else iSesong
    }

    private fun forsteISesongEtter(dato: LocalDate, maaneder: Set<Int>): LocalDate {
        var forste = dato.withDayOfMonth(1).plusMonths(1)
        while (forste.monthValue !in maaneder) forste = forste.plusMonths(1)
        return forste
    }
}
