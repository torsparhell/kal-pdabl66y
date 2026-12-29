package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Test

class ReglerTest {
    private fun o(id: String, sist: LocalDate? = null, intervall: Int = 7, maaneder: Set<Int> = emptySet(), pauset: Boolean = false) =
        Oppgave(id, "r", id, intervall, 1, Hvem.BEGGE, sist, pauset = pauset, maaneder = maaneder)

    @Test fun forfallNullOgI_Dag() {
        val d = LocalDate.of(2026, 1, 15)
        assertNull(Regler.forfall(o("a", pauset = true), d))
        assertEquals(d, Regler.forfall(o("a", null), d))
        assertEquals(LocalDate.of(2026, 1, 22), Regler.forfall(o("a", d), d))
    }

    @Test fun ferieSkyver() {
        val sist = LocalDate.of(2026, 1, 1)
        val ferie = listOf(Ferie(LocalDate.of(2026, 1, 8), LocalDate.of(2026, 1, 9)))
        // grunnforfall 8. jan, ferie 8-9 -> 10. jan
        assertEquals(LocalDate.of(2026, 1, 10), Regler.forfall(o("a", sist, 7), LocalDate.of(2026, 1, 5), ferie))
    }

    @Test fun ferieOverlappOgKjede() {
        val sist = LocalDate.of(2026, 1, 1)
        val ferier = listOf(
            Ferie(LocalDate.of(2026, 1, 8), LocalDate.of(2026, 1, 10)),
            Ferie(LocalDate.of(2026, 1, 9), LocalDate.of(2026, 1, 11))
        )
        // feriedager 8,9,10,11 = 4 -> 12. jan
        assertEquals(LocalDate.of(2026, 1, 12), Regler.forfall(o("a", sist, 7), LocalDate.of(2026, 1, 5), ferier))
    }

    @Test fun sesongFlyttes() {
        val sist = LocalDate.of(2026, 3, 1)
        // forfall 8. mars, sesong april-juni -> 1. april
        assertEquals(LocalDate.of(2026, 4, 1), Regler.forfall(o("a", sist, 7, maaneder = setOf(4, 5, 6)), LocalDate.of(2026, 3, 5)))
    }

    @Test fun sesongOverTid() {
        val sist = LocalDate.of(2026, 6, 1)
        // forfall 8. juni (sesong), i dag 5. august (ikke sesong) -> 1. mai 2027
        assertEquals(LocalDate.of(2027, 5, 1), Regler.forfall(o("a", sist, 7, maaneder = setOf(5, 6, 7)), LocalDate.of(2026, 8, 5)))
    }

    @Test fun statusOgDager() {
        val d = LocalDate.of(2026, 1, 15)
        assertEquals("Aldri gjort", Regler.statusTekst(o("a", null), d))
        assertEquals("I morgen", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 9), d))
        assertEquals("Om 5 dager", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 13), d))
        assertEquals("1 dag over", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 7), d))
        assertEquals("2 dager over", Regler.statusTekst(o("a", LocalDate.of(2026, 1, 7), 6), d))
        assertEquals(-2, Regler.dagerIgjen(o("a", LocalDate.of(2026, 1, 7), 6), d))
        assertEquals("På pause", Regler.statusTekst(o("a", pauset = true), d))
        assertNull(Regler.dagerIgjen(o("a", pauset = true), d))
    }

    @Test fun aaGjoreSorteringOgFilter() {
        val d = LocalDate.of(2026, 1, 15)
        val liste = listOf(
            Oppgave("1", "r", "Åpen", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 10)),
            Oppgave("2", "r", "Zebra", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 13)),
            Oppgave("3", "r", "Æble", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 13)),
            Oppgave("4", "r", "Annas", 1, 1, Hvem.ANNA, LocalDate.of(2026, 1, 14)),
            Oppgave("5", "r", "Bjørns", 1, 1, Hvem.BJORN, LocalDate.of(2026, 1, 14)),
            Oppgave("6", "r", "Omgang", 1, 1, Hvem.ANNENHVER, LocalDate.of(2026, 1, 14), tur = Person.BJORN)
        )
        assertEquals(listOf("Åpen", "Zebra", "Æble", "Annas", "Bjørns", "Omgang"), Regler.aaGjore(liste, d).map { it.navn })
        assertEquals(listOf("Åpen", "Zebra", "Æble", "Annas"), Regler.aaGjore(liste, d, bare = Person.ANNA).map { it.navn })
    }

    @Test fun ferieEtterForfallPavaerIkke() {
        val d = LocalDate.of(2026, 1, 15)
        // grunnforfall 4. jan; ferien 10.-12. jan ligger etter forfallet og skal ikke skyve
        assertEquals(
            LocalDate.of(2026, 1, 4),
            Regler.forfall(o("a", LocalDate.of(2026, 1, 1), 3), d, listOf(Ferie(LocalDate.of(2026, 1, 10), LocalDate.of(2026, 1, 12))))
        )
    }

    @Test fun feriedagPaForfallsdagenTellteMed() {
        // grunnforfall 8. jan, én feriedag 8. jan -> 9. jan
        assertEquals(
            LocalDate.of(2026, 1, 9),
            Regler.forfall(o("a", LocalDate.of(2026, 1, 1), 7), LocalDate.of(2026, 1, 2), listOf(Ferie(LocalDate.of(2026, 1, 8), LocalDate.of(2026, 1, 8))))
        )
    }

    @Test fun feriedagPaSistGjortTellteIkkeMed() {
        // Ferie som bare dekker selve sistGjort-dagen skal ikke skyve noe.
        assertEquals(
            LocalDate.of(2026, 1, 8),
            Regler.forfall(o("a", LocalDate.of(2026, 1, 1), 7), LocalDate.of(2026, 1, 2), listOf(Ferie(LocalDate.of(2026, 1, 1), LocalDate.of(2026, 1, 1))))
        )
        // Regel 2: feriedager ETTER sistGjort og til og med forfallsdagen teller med,
        // også når de ligger før selve forfallsdagen. 2. og 3. jan -> to ekstra dager.
        assertEquals(
            LocalDate.of(2026, 1, 10),
            Regler.forfall(o("a", LocalDate.of(2026, 1, 1), 7), LocalDate.of(2026, 1, 2), listOf(Ferie(LocalDate.of(2026, 1, 1), LocalDate.of(2026, 1, 3))))
        )
    }

    @Test fun aaGjoreBjornFiltrer() {
        val d = LocalDate.of(2026, 1, 15)
        // Regel 6: mest over tid først, ellers norsk alfabetisk rekkefølge.
        val liste = listOf(
            Oppgave("1", "r", "Begge", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14)),
            Oppgave("2", "r", "BareBjorn", 1, 1, Hvem.BJORN, LocalDate.of(2026, 1, 10)),
            Oppgave("3", "r", "BareAnna", 1, 1, Hvem.ANNA, LocalDate.of(2026, 1, 10)),
            Oppgave("4", "r", "OmgangBjorn", 1, 1, Hvem.ANNENHVER, LocalDate.of(2026, 1, 12), tur = Person.BJORN),
            Oppgave("5", "r", "OmgangAnna", 1, 1, Hvem.ANNENHVER, LocalDate.of(2026, 1, 12), tur = Person.ANNA)
        )
        // Regel 6: bare Bjørns oppgaver, BEGGE og ANNENHVER når det er Bjørns tur.
        // Mest over tid først (-4, -2, -1), og like dager i norsk alfabetisk rekkefølge.
        assertEquals(listOf("BareBjorn", "OmgangBjorn", "Begge"), Regler.aaGjore(liste, d, bare = Person.BJORN).map { it.navn })
        assertEquals(listOf("BareAnna", "OmgangAnna", "Begge"), Regler.aaGjore(liste, d, bare = Person.ANNA).map { it.navn })
        // ANNENHVER med annens tur skal ikke med i noen av filtrerte listene.
        assertFalse(Regler.aaGjore(liste, d, bare = Person.BJORN).any { it.navn == "OmgangAnna" })
        assertFalse(Regler.aaGjore(liste, d, bare = Person.ANNA).any { it.navn == "OmgangBjorn" })
        // Uten filter kommer alle oppgaver som bør gjøres med, i samme rekkefølge.
        assertEquals(listOf("BareAnna", "BareBjorn", "OmgangAnna", "OmgangBjorn", "Begge"), Regler.aaGjore(liste, d).map { it.navn })
    }

    @Test fun sesongAldriGjort() {
        val sesong = setOf(6, 7, 8)
        // aldri gjort, i dag 15. jan (ikke sesong) -> 1. juni
        assertEquals(LocalDate.of(2026, 6, 1), Regler.forfall(o("a", null, 7, maaneder = sesong), LocalDate.of(2026, 1, 15)))
        // aldri gjort, i dag 20. juni (sesong) -> i dag
        assertEquals(LocalDate.of(2026, 6, 20), Regler.forfall(o("a", null, 7, maaneder = sesong), LocalDate.of(2026, 6, 20)))
    }

    @Test fun aGjoreNorskRekkefolgeStoreBokstaver() {
        val d = LocalDate.of(2026, 1, 15)
        val sist = LocalDate.of(2026, 1, 14)
        val liste = listOf(
            Oppgave("1", "r", "Ærlig", 1, 1, Hvem.BEGGE, sist),
            Oppgave("2", "r", "Ørken", 1, 1, Hvem.BEGGE, sist),
            Oppgave("3", "r", "Aa", 1, 1, Hvem.BEGGE, sist),
            Oppgave("4", "r", "Zebra", 1, 1, Hvem.BEGGE, sist)
        )
        assertEquals(listOf("Aa", "Zebra", "Ærlig", "Ørken"), Regler.aaGjore(liste, d).map { it.navn })
    }

    @Test fun sortertRomNorskOgSlettetBort() {
        val d = LocalDate.of(2026, 1, 15)
        val liste = listOf(
            Oppgave("1", "r", "Åpne", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14)),
            Oppgave("2", "r", "Zeta", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14)),
            Oppgave("3", "r", "Gammeldags", 30, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14)),
            Oppgave("4", "r", "Slettet", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14), slettet = true),
            Oppgave("5", "r", "På pause", 1, 1, Hvem.BEGGE, LocalDate.of(2026, 1, 14), pauset = true)
        )
        // Slettet er borte, pausede nederst, ellers mest over tid først og norsk alfabetisk.
        assertEquals(listOf("Zeta", "Åpne", "Gammeldags", "På pause"), Regler.sortertRom(liste, d).map { it.navn })
    }

    @Test fun perDagOgSamlet() {
        val ym = YearMonth.of(2026, 2)
        val gjort = listOf(
            Gjort("1", "x", Person.ANNA, LocalDate.of(2026, 2, 1)),
            Gjort("2", "x", Person.BJORN, LocalDate.of(2026, 2, 1)),
            Gjort("3", "x", Person.ANNA, LocalDate.of(2026, 2, 3))
        )
        assertEquals(28, Regler.perDag(gjort, ym).size)
        assertEquals(Dag(1, 1, 1), Regler.perDag(gjort, ym).first())
        assertEquals(Dag(3, 2, 1), Regler.samlet(gjort, ym)[2])
    }

    @Test fun sesongOverTilNesteAr() {
        // Regel 3: forfall 4. januar og desember-januar er med i sesongen -> blir stående.
        assertEquals(
            LocalDate.of(2027, 1, 4),
            Regler.forfall(o("a", LocalDate.of(2026, 12, 30), 5, maaneder = setOf(12, 1, 2)), LocalDate.of(2026, 12, 31))
        )
        // Regel 3: forfall 4. juni, sesong desember-februar -> første dag i neste måned som er med.
        assertEquals(
            LocalDate.of(2026, 12, 1),
            Regler.forfall(o("a", LocalDate.of(2026, 5, 30), 5, maaneder = setOf(12, 1, 2)), LocalDate.of(2026, 6, 4))
        )
    }

    @Test fun ferieGjorAtOppgavenIkkeErAaGjore() {
        val iDag = LocalDate.of(2026, 1, 4)
        val feriedag = listOf(Ferie(LocalDate.of(2026, 1, 4), LocalDate.of(2026, 1, 4)))
        val liste = listOf(o("a", LocalDate.of(2026, 1, 1), 3))
        // Regel 2: feriedag 4. jan skyver forfallet til 5. jan.
        assertEquals(LocalDate.of(2026, 1, 5), Regler.forfall(liste.single(), iDag, feriedag))
        // Regel 6: da er oppgaven ikke å gjøre ennå.
        assertEquals(1, Regler.aaGjore(liste, iDag).size)
        assertEquals(0, Regler.aaGjore(liste, iDag, ferier = feriedag).size)
        // Regel 4: dagerIgjen er et antall dager (1), ikke en dato.
        assertEquals(1, Regler.dagerIgjen(liste.single(), iDag, feriedag))
        // Regel 5: én dag til forfall er «I morgen».
        assertEquals("I morgen", Regler.statusTekst(liste.single(), iDag, feriedag))
    }
}
