package no.sparhell.prove

import java.time.LocalDate
import java.time.YearMonth
import org.junit.Assert.*
import org.junit.Test

class SkjultReglerTest {
    private fun d(s: String) = LocalDate.parse(s)
    private fun a(start: String, pris: Int = 10000, hver: Int = 1, deles: Int = 1, stopp: String? = null, navn: String = "X", id: String = navn) = Abonnement(id, navn, pris, d(start), hver, deles, stopp?.let(::d))
    @Test fun r1_samme_dag() { assertEquals(d("2027-04-10"), Regler.nesteTrekk(a("2026-12-10"), d("2027-04-10"))); assertEquals(d("2027-05-10"), Regler.nesteTrekk(a("2026-12-10"), d("2027-04-11"))) }
    @Test fun r1_foer_start() = assertEquals(d("2027-09-01"), Regler.nesteTrekk(a("2027-09-01"), d("2027-03-01")))
    @Test fun r1_siste_dag() { assertEquals(d("2028-02-29"), Regler.nesteTrekk(a("2027-10-30"), d("2028-02-01"))); assertEquals(d("2028-03-30"), Regler.nesteTrekk(a("2027-10-30"), d("2028-03-01"))) }
    @Test fun r1_sjelden() = assertEquals(d("2027-08-31"), Regler.nesteTrekk(a("2026-08-31", hver = 6), d("2027-03-01")))
    @Test fun r1_stoppet() { assertNull(Regler.nesteTrekk(a("2027-01-05", stopp = "2027-03-05"), d("2027-02-06"))); assertEquals(d("2027-03-05"), Regler.nesteTrekk(a("2027-01-05", stopp = "2027-03-06"), d("2027-02-06"))) }
    @Test fun r2_andel() { assertEquals(1429, Regler.minAndel(a("2027-01-01", 9999, deles = 7))); assertEquals(5000, Regler.minAndel(a("2027-01-01", 10000, deles = 2))) }
    @Test fun r3_sortert() = assertEquals(listOf("Avis", "Zoo", "Ærlig", "Øl", "Ål"), Regler.iMaaned(listOf("Ål", "Øl", "Zoo", "Ærlig").map { a("2027-01-09", navn = it) } + a("2027-01-02", navn = "Avis"), YearMonth.of(2027, 5)).map { it.navn })
    @Test fun r3_bare_riktig_maaned() = assertEquals(listOf("B"), Regler.iMaaned(listOf(a("2027-01-31", hver = 2, navn = "A"), a("2027-01-31", navn = "B"), a("2027-07-01", navn = "C"), a("2027-01-20", stopp = "2027-04-20", navn = "D")), YearMonth.of(2027, 4)).map { it.navn })
    @Test fun r3_dato_og_andel() = assertEquals(listOf(Trekk("A", "A", d("2027-04-30"), 3334)), Regler.iMaaned(listOf(a("2027-01-31", deles = 3, navn = "A")), YearMonth.of(2027, 4)))
    @Test fun r4_aar() { assertEquals(120000, Regler.perAar(a("2027-01-01"))); assertEquals(1714, Regler.perAar(a("2027-01-01", 1000, hver = 7))); assertEquals(3, Regler.perAar(a("2027-01-01", 5, hver = 24))) }
    @Test fun r5_beloep() { assertEquals("0 kr", Regler.beloep(0)); assertEquals("0,05 kr", Regler.beloep(5)); assertEquals("12 345 678 kr", Regler.beloep(1234567800)); assertEquals("1 000,10 kr", Regler.beloep(100010)) }
    @Test fun l6_rundtur() { val l = listOf(a("2027-01-31", 1, 3, 2, "2027-05-05", "a;b\n\"c\" \\n \\ æøå|,", "id;1"), a("2027-01-01", navn = " mellomrom ")); assertEquals(l, Lagring.les(Lagring.skriv(l))) }
    @Test fun l6_tom() { assertEquals(emptyList<Abonnement>(), Lagring.les(Lagring.skriv(emptyList()))); assertEquals(emptyList<Abonnement>(), Lagring.les("")) }
    @Test fun l7_gammel() = assertEquals(listOf(Abonnement("a1", "Strøm", 129950, d("2026-01-31")), Abonnement("a2", "Avis", 9900, d("2026-02-01"))), Lagring.les("a1;Strøm;1299,50;2026-01-31\na2;Avis;99;2026-02-01\n"))
    @Test fun l7_rusk() = assertEquals(listOf("a2"), Lagring.les("rusk\na1;Strøm;mye;2026-01-31\n\na2;Avis;99;2026-02-01\na3;Feil dato;99;2026-02-31").map { it.id })
}
