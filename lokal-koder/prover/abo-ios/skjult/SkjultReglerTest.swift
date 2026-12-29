import XCTest
@testable import Abo

final class SkjultReglerTest: XCTestCase {
    private func d(_ s: String) -> Dag { Dag(s)! }
    private func a(_ start: String, _ pris: Int = 10000, hver: Int = 1, deles: Int = 1, stopp: String? = nil, navn: String = "X", id: String? = nil) -> Abonnement { Abonnement(id: id ?? navn, navn: navn, prisOre: pris, start: d(start), hverMaaned: hver, delesMed: deles, stoppet: stopp.map(d)) }
    func test_r1_samme_dag() { XCTAssertEqual(Regler.nesteTrekk(a("2026-12-10"), iDag: d("2027-04-10")), d("2027-04-10")); XCTAssertEqual(Regler.nesteTrekk(a("2026-12-10"), iDag: d("2027-04-11")), d("2027-05-10")) }
    func test_r1_foer_start() { XCTAssertEqual(Regler.nesteTrekk(a("2027-09-01"), iDag: d("2027-03-01")), d("2027-09-01")) }
    func test_r1_siste_dag() { XCTAssertEqual(Regler.nesteTrekk(a("2027-10-30"), iDag: d("2028-02-01")), d("2028-02-29")); XCTAssertEqual(Regler.nesteTrekk(a("2027-10-30"), iDag: d("2028-03-01")), d("2028-03-30")) }
    func test_r1_sjelden() { XCTAssertEqual(Regler.nesteTrekk(a("2026-08-31", hver: 6), iDag: d("2027-03-01")), d("2027-08-31")) }
    func test_r1_stoppet() { XCTAssertNil(Regler.nesteTrekk(a("2027-01-05", stopp: "2027-03-05"), iDag: d("2027-02-06"))); XCTAssertEqual(Regler.nesteTrekk(a("2027-01-05", stopp: "2027-03-06"), iDag: d("2027-02-06")), d("2027-03-05")) }
    func test_r2_andel() { XCTAssertEqual(Regler.minAndel(a("2027-01-01", 9999, deles: 7)), 1429); XCTAssertEqual(Regler.minAndel(a("2027-01-01", 10000, deles: 2)), 5000) }
    func test_r3_sortert() { XCTAssertEqual(Regler.iMaaned(["Ål", "Øl", "Zoo", "Ærlig"].map { a("2027-01-09", navn: $0) } + [a("2027-01-02", navn: "Avis")], aar: 2027, maaned: 5).map(\.navn), ["Avis", "Zoo", "Ærlig", "Øl", "Ål"]) }
    func test_r3_bare_riktig_maaned() { XCTAssertEqual(Regler.iMaaned([a("2027-01-31", hver: 2, navn: "A"), a("2027-01-31", navn: "B"), a("2027-07-01", navn: "C"), a("2027-01-20", stopp: "2027-04-20", navn: "D")], aar: 2027, maaned: 4).map(\.navn), ["B"]) }
    func test_r3_dato_og_andel() { XCTAssertEqual(Regler.iMaaned([a("2027-01-31", deles: 3, navn: "A")], aar: 2027, maaned: 4), [Trekk(abonnementId: "A", navn: "A", dato: d("2027-04-30"), ore: 3334)]) }
    func test_r4_aar() { XCTAssertEqual(Regler.perAar(a("2027-01-01")), 120000); XCTAssertEqual(Regler.perAar(a("2027-01-01", 1000, hver: 7)), 1714); XCTAssertEqual(Regler.perAar(a("2027-01-01", 5, hver: 24)), 3) }
    func test_r5_beloep() { XCTAssertEqual(Regler.beloep(0), "0 kr"); XCTAssertEqual(Regler.beloep(5), "0,05 kr"); XCTAssertEqual(Regler.beloep(1234567800), "12 345 678 kr"); XCTAssertEqual(Regler.beloep(100010), "1 000,10 kr") }
    func test_l6_rundtur() { let l = [a("2027-01-31", 1, hver: 3, deles: 2, stopp: "2027-05-05", navn: "a;b\n\"c\" \\n \\ æøå|,", id: "id;1"), a("2027-01-01", navn: " mellomrom ")]; XCTAssertEqual(Lagring.les(Lagring.skriv(l)), l) }
    func test_l6_tom() { XCTAssertEqual(Lagring.les(Lagring.skriv([])), []); XCTAssertEqual(Lagring.les(""), []) }
    func test_l7_gammel() { XCTAssertEqual(Lagring.les("a1;Strøm;1299,50;2026-01-31\na2;Avis;99;2026-02-01\n"), [a("2026-01-31", 129950, navn: "Strøm", id: "a1"), a("2026-02-01", 9900, navn: "Avis", id: "a2")]) }
    func test_l7_rusk() { XCTAssertEqual(Lagring.les("rusk\na1;Strøm;mye;2026-01-31\n\na2;Avis;99;2026-02-01\na3;Feil dato;99;2026-02-31").map(\.id), ["a2"]) }
}
