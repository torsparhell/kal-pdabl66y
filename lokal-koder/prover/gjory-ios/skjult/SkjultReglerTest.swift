import XCTest
@testable import Abo

final class SkjultReglerTest: XCTestCase {
    private let d = Dag(2027, 1, 20)
    private func o(_ sist: Dag? = Dag(2027, 1, 13), int: Int = 7, m: Set<Int> = [], hvem: Hvem = .begge, navn: String = "x", tur: Person = .anna, pause: Bool = false, slettet: Bool = false) -> Oppgave { Oppgave(id: navn, romId: "r", navn: navn, intervallDager: int, hvem: hvem, sistGjort: sist, pauset: pause, maaneder: m, tur: tur, slettet: slettet) }
    private func f(_ a: Int, _ b: Int) -> Ferie { Ferie(fra: d.pluss(a), til: d.pluss(b)) }
    func test_r1_vanlig() { XCTAssertEqual(Regler.forfall(o(), iDag: d), d); XCTAssertEqual(Regler.forfall(o(nil), iDag: d), d); XCTAssertNil(Regler.forfall(o(pause: true), iDag: d)); XCTAssertNil(Regler.forfall(o(slettet: true), iDag: d)) }
    func test_r2_ferie() { XCTAssertEqual(Regler.forfall(o(), iDag: d, ferier: [f(-5, -3)]), d.pluss(3)) }
    func test_r2_ferie_skyver_inn_i_ny_ferie() { XCTAssertEqual(Regler.forfall(o(), iDag: d, ferier: [f(-2, -1), f(1, 2)]), d.pluss(4)) }
    func test_r2_overlapp_teller_en_gang() { XCTAssertEqual(Regler.forfall(o(), iDag: d, ferier: [f(-5, -4), f(-4, -3)]), d.pluss(3)) }
    func test_r2_ferie_foer_sist_gjort() { XCTAssertEqual(Regler.forfall(o(), iDag: d, ferier: [f(-20, -7)]), d) }
    func test_r3_sesong() { XCTAssertEqual(Regler.forfall(o(m: [5, 6]), iDag: d), Dag(2027, 5, 1)); XCTAssertEqual(Regler.forfall(o(nil, m: [5, 6]), iDag: d), Dag(2027, 5, 1)) }
    func test_r3_sesong_over_tiden() { XCTAssertEqual(Regler.forfall(o(Dag(2026, 8, 1), m: [5, 6, 7, 8]), iDag: d), Dag(2027, 5, 1)) }
    func test_r3_sesong_over_aarsskiftet() { XCTAssertEqual(Regler.forfall(o(Dag(2027, 1, 28), m: [1]), iDag: Dag(2027, 2, 10)), Dag(2028, 1, 1)) }
    func test_r4_r5_tekst() {
        XCTAssertEqual([-3, -1, 0, 1, 2].map { Regler.statusTekst(o(d.pluss($0 - 7)), iDag: d) }, ["3 dager over", "1 dag over", "I dag", "I morgen", "Om 2 dager"])
        XCTAssertEqual(Regler.statusTekst(o(pause: true), iDag: d), "På pause"); XCTAssertEqual(Regler.statusTekst(o(nil), iDag: d), "Aldri gjort"); XCTAssertEqual(Regler.dagerIgjen(o(d.pluss(-10)), iDag: d), -3)
    }
    func test_r6_rekkefolge() { XCTAssertEqual(Regler.aaGjore([o(navn: "Åpne"), o(navn: "Ærlig"), o(navn: "Zoo"), o(navn: "Ørken"), o(d.pluss(-9), navn: "Først"), o(d, navn: "Ikke")], iDag: d).map(\.navn), ["Først", "Zoo", "Ærlig", "Ørken", "Åpne"]) }
    func test_r6_bare_en() {
        let l = [o(navn: "a"), o(hvem: .bjorn, navn: "b"), o(hvem: .annenhver, navn: "c", tur: .bjorn), o(hvem: .annenhver, navn: "d"), o(hvem: .anna, navn: "e")]
        XCTAssertEqual(Regler.aaGjore(l, iDag: d, bare: .anna).map(\.navn), ["a", "d", "e"]); XCTAssertEqual(Regler.aaGjore(l, iDag: d, bare: .bjorn).map(\.navn), ["a", "b", "c"])
    }
    func test_r7_grafer() {
        let g = [("1", Person.anna, Dag(2028, 2, 1)), ("2", .bjorn, Dag(2028, 2, 1)), ("3", .anna, Dag(2028, 2, 29)), ("4", .anna, Dag(2027, 2, 1))].map { Gjort(id: $0.0, oppgaveId: "x", person: $0.1, dato: $0.2) }
        let p = Regler.perDag(g, aar: 2028, maaned: 2), s = Regler.samlet(g, aar: 2028, maaned: 2); guard p.count == 29, s.count == 29 else { return XCTFail("feil antall dager") }
        XCTAssertEqual(p[0], DagSum(dag: 1, anna: 1, bjorn: 1)); XCTAssertEqual(p[1], DagSum(dag: 2, anna: 0, bjorn: 0)); XCTAssertEqual(s[14], DagSum(dag: 15, anna: 1, bjorn: 1)); XCTAssertEqual(s[28], DagSum(dag: 29, anna: 2, bjorn: 1))
    }
}

@MainActor final class SkjultLagerTest: XCTestCase {
    private let d = Dag(2027, 1, 20), start = Innhold(rom: [Rom(id: "r", navn: "Rom")], oppgaver: [Oppgave(id: "a", romId: "r", navn: "A", intervallDager: 7, hvem: .annenhver, sistGjort: Dag(2027, 1, 11)), Oppgave(id: "b", romId: "r", navn: "B", intervallDager: 7)])
    private func ny(_ t: MinneTjener) async -> Lager { let l = Lager(t); let ok = await l.synk(); XCTAssertTrue(ok); return l }
    private func o(_ l: Lager, _ id: String) -> Oppgave? { l.innhold.oppgaver.first { $0.id == id } }
    func test_l8_henter() async { let l = await ny(MinneTjener(start)); XCTAssertEqual(l.innhold, start) }
    func test_l8_uten_nett() async {
        let t = MinneTjener(start), l = await ny(t); await t.sett(nede: true); l.gjort("a", .anna, d); XCTAssertEqual(o(l, "a")?.sistGjort, d); let nei = await l.synk(); XCTAssertFalse(nei); XCTAssertGreaterThan(l.antallIKo, 0)
        await t.sett(nede: false); let ja = await l.synk(); XCTAssertTrue(ja); XCTAssertEqual(l.antallIKo, 0); let i = await t.innhold; XCTAssertEqual(i.gjort.count, 1); XCTAssertEqual(o(l, "a")?.sistGjort, d)
        let m = await t.mottatt.count; _ = await l.synk(); let n = await t.mottatt.count; XCTAssertEqual(m, n, "sendt to ganger")
    }
    func test_l8_to_synk_samtidig() async { let t = MinneTjener(start), l = await ny(t); await t.sett(forsinkelse: 60); l.endreOppgave("b", [.navn("Nytt")]); l.gjort("b", .anna, d); async let x = l.synk(); async let y = l.synk(); _ = await (x, y); let m = await t.mottatt; XCTAssertEqual(m.count, Set(m).count, "sendt to ganger"); XCTAssertEqual(l.antallIKo, 0); let i = await t.innhold; XCTAssertEqual(i.gjort.count, 1) }
    func test_l8_endring_under_synk() async {
        let t = MinneTjener(start), l = await ny(t); await t.sett(forsinkelse: 150); l.endreOppgave("a", [.navn("Først")]); let s = Task { await l.synk() }; try? await Task.sleep(for: .milliseconds(220)); l.endreOppgave("b", [.navn("Nytt")]); _ = await s.value
        XCTAssertEqual(o(l, "b")?.navn, "Nytt", "endringen forsvant fra telefonen"); _ = await l.synk(); let i = await t.innhold; XCTAssertEqual(i.oppgaver.map(\.navn), ["Først", "Nytt"])
    }
    func test_l9_to_telefoner() async {
        let t = MinneTjener(start), x = await ny(t), y = await ny(t); x.endreOppgave("b", [.navn("Nytt")]); y.endreOppgave("b", [.intervallDager(30)]); y.gjort("b", .bjorn, d); _ = await x.synk(); _ = await y.synk(); _ = await x.synk()
        for l in [x, y] { XCTAssertEqual(o(l, "b")?.navn, "Nytt"); XCTAssertEqual(o(l, "b")?.intervallDager, 30); XCTAssertEqual(o(l, "b")?.sistGjort, d) }
    }
    func test_l10_eldre_dato() async { let l = await ny(MinneTjener(start)); l.gjort("a", .anna, d); l.gjort("a", .bjorn, d.pluss(-4)); XCTAssertEqual(o(l, "a")?.sistGjort, d) }
    func test_l10_tur() async { let t = MinneTjener(start), l = await ny(t); l.gjort("a", .anna, d); XCTAssertEqual(o(l, "a")?.tur, .bjorn); _ = await l.synk(); let i = await t.innhold; XCTAssertEqual(i.oppgaver[0].tur, .bjorn) }
    func test_l11_angre_foer_sending() async { let t = MinneTjener(start), l = await ny(t), g = l.gjort("a", .anna, d); l.angre(g.id); XCTAssertEqual(o(l, "a"), start.oppgaver[0]); _ = await l.synk(); let i = await t.innhold; XCTAssertEqual(i, start) }
    func test_l11_angre_etter_sending() async { let t = MinneTjener(start), l = await ny(t), g = l.gjort("a", .anna, d); _ = await l.synk(); l.angre(g.id); _ = await l.synk(); let i = await t.innhold; XCTAssertEqual(i, start) }
    func test_l11_angre_naar_nyere_finnes() async { let l = await ny(MinneTjener(start)), g = l.gjort("b", .anna, d.pluss(-2)); l.gjort("b", .bjorn, d); l.angre(g.id); _ = await l.synk(); XCTAssertEqual(o(l, "b")?.sistGjort, d); l.angre("finnes ikke") }
    func test_l12_nye() async { let t = MinneTjener(start), l = await ny(t), r = l.nyttRom("Gang"); l.nyOppgave(Oppgave(id: "c", romId: r.id, navn: "C", intervallDager: 3)); XCTAssertGreaterThanOrEqual(l.antallIKo, 2); _ = await l.synk(); let i = await t.innhold; XCTAssertTrue(i.rom.contains { $0.navn == "Gang" }); XCTAssertTrue(i.oppgaver.contains { $0.id == "c" }) }
}
