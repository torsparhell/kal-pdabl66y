package no.sparhell.prove

import java.time.LocalDate

// LÅST FIL: oppdiktede eksempeldata.
object Eksempel {
    fun innhold(iDag: LocalDate): Innhold {
        val rom = listOf(Rom("k", "Kjøkken"), Rom("s", "Stue"), Rom("b", "Bad"), Rom("u", "Ute"))
        val o = listOf(
            Oppgave("k1", "k", "Tørke benker", 1, 1, Hvem.BEGGE, iDag), Oppgave("k2", "k", "Rengjøre vask", 7, 1, Hvem.ANNENHVER, iDag.minusDays(9), tur = Person.BJORN),
            Oppgave("k3", "k", "Vaske ovnen", 60, 3, Hvem.BJORN, iDag.minusDays(20)), Oppgave("s1", "s", "Støvsuge stua", 7, 2, Hvem.ANNENHVER, iDag.minusDays(7), tur = Person.ANNA),
            Oppgave("s2", "s", "Vanne planter", 5, 1, Hvem.ANNA, iDag.minusDays(2)), Oppgave("b1", "b", "Vaske toalettet", 7, 2, Hvem.BEGGE, null),
            Oppgave("b2", "b", "Bytte håndklær", 4, 1, Hvem.BEGGE, iDag.minusDays(3)), Oppgave("u1", "u", "Klippe plenen", 10, 3, Hvem.BJORN, iDag.minusDays(100), maaneder = setOf(5, 6, 7, 8, 9)),
            Oppgave("u2", "u", "Rydde boden", 90, 3, Hvem.BEGGE, iDag.minusDays(30), pauset = true))
        val g = (0..120).filter { it % 3 != 1 }.mapIndexed { n, d -> Gjort("g$n", o[n % 7].id, if (n % 5 < 3) Person.ANNA else Person.BJORN, iDag.minusDays(d.toLong())) }
        return Innhold(rom, o, g)
    }
}
