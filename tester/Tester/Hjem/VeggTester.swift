import XCTest
@testable import HjemKjerne

// Regnereglene på veggen (Tor 28.12.2026): utsnittet av bilder, når bildet byttes, og hvor lenge fingeren holder åpent.
final class BildeutsnittTester: XCTestCase {
    /// Den synlige delen av bildet, som andeler
    private func synlig(_ bilde: CGSize, _ flis: CGSize, _ m: Bildemotiv = .ingen) -> CGRect {
        let r = Bildeutsnitt.ramme(bilde: bilde, flis: flis, motiv: m)
        XCTAssertGreaterThanOrEqual(r.width, flis.width - 0.01); XCTAssertGreaterThanOrEqual(r.height, flis.height - 0.01)
        XCTAssertLessThanOrEqual(r.minX, 0.01); XCTAssertLessThanOrEqual(r.minY, 0.01)
        XCTAssertGreaterThanOrEqual(r.maxX, flis.width - 0.01, "aldri en tom stripe"); XCTAssertGreaterThanOrEqual(r.maxY, flis.height - 0.01)
        XCTAssertEqual(r.width / r.height, bilde.width / bilde.height, accuracy: 0.001, "bildet strekkes ikke")
        return CGRect(x: -r.minX / r.width, y: -r.minY / r.height, width: flis.width / r.width, height: flis.height / r.height)
    }
    private let stående = CGSize(width: 3024, height: 4032), liggende = CGSize(width: 4032, height: 3024)
    private let former = [CGSize(width: 350, height: 350), CGSize(width: 350, height: 170), CGSize(width: 350, height: 540), CGSize(width: 710, height: 350), CGSize(width: 710, height: 720), CGSize(width: 1060, height: 720)]

    func testUtenMotivMidtstillesSomFor() {
        let s = synlig(stående, CGSize(width: 300, height: 300))
        XCTAssertEqual(s.midY, 0.5, accuracy: 0.001); XCTAssertEqual(s.height, 0.75, accuracy: 0.001)
    }
    func testHodetErMedIAlleFormer() {
        for hode in [CGRect(x: 0.4, y: 0.02, width: 0.2, height: 0.18), CGRect(x: 0.05, y: 0.75, width: 0.15, height: 0.15), CGRect(x: 0.8, y: 0.3, width: 0.18, height: 0.2)] {
            for bilde in [stående, liggende] {
                for f in former {
                    let s = synlig(bilde, f, Bildemotiv(ruter: [hode], ansikter: true))
                    guard s.height >= hode.height, s.width >= hode.width else { continue }
                    XCTAssertTrue(s.insetBy(dx: -0.001, dy: -0.001).contains(hode), "\(hode) i \(f) av \(bilde): \(s)")
                }
            }
        }
    }
    func testForStortAnsiktBeholderToppen() {
        let s = synlig(stående, CGSize(width: 350, height: 170), Bildemotiv(ruter: [CGRect(x: 0.1, y: 0.2, width: 0.8, height: 0.7)], ansikter: true))
        XCTAssertEqual(s.minY, 0.2, accuracy: 0.001)
    }
    func testFlereHoderFårFlestMed() {
        // To til venstre og ett helt til høyre: flisa rekker bare over de to
        let to = [CGRect(x: 0.05, y: 0.3, width: 0.15, height: 0.2), CGRect(x: 0.3, y: 0.3, width: 0.15, height: 0.2)]
        let s = synlig(liggende, CGSize(width: 350, height: 540), Bildemotiv(ruter: to + [CGRect(x: 0.84, y: 0.3, width: 0.15, height: 0.2)], ansikter: true))
        for r in to { XCTAssertTrue(s.insetBy(dx: -0.001, dy: -0.001).contains(r)) }
    }
    func testHårTasMedMenIkkeUtenforBildet() {
        let r = Bildeutsnitt.medHår(CGRect(x: 0.4, y: 0.05, width: 0.2, height: 0.2))
        XCTAssertEqual(r.minY, 0, accuracy: 0.0001); XCTAssertGreaterThan(r.maxY, 0.25); XCTAssertLessThan(r.minX, 0.4)
    }
    func testTommeMålKrasjerIkke() {
        XCTAssertEqual(Bildeutsnitt.ramme(bilde: .zero, flis: CGSize(width: 10, height: 10)).width, 10)
        XCTAssertEqual(Bildeutsnitt.ramme(bilde: stående, flis: .zero).width, 0)
    }
}

final class BildeVistTester: XCTestCase {
    private let nå = Date(timeIntervalSince1970: 1_800_000_000)

    func testBildetStårHeleTimenOgsåEtterOmstart() throws {
        let lagret = try JSONEncoder().encode(BildeVist(id: "a", byttet: nå))
        let lest = try JSONDecoder().decode(BildeVist.self, from: lagret)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(1200)), 2400, accuracy: 0.01)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(3600)), 0)
        XCTAssertEqual(lest.igjen(sekunder: 3600, nå: nå.addingTimeInterval(90_000)), 0, "borte i et døgn: ett bytte, ikke tjuefem")
    }
    func testKortereTidGjelderMedEnGang() {
        XCTAssertEqual(BildeVist(id: "a", byttet: nå).igjen(sekunder: 20, nå: nå.addingTimeInterval(60)), 0)
    }
    func testKlokkaStiltTilbake() {
        XCTAssertEqual(BildeVist(id: "a", byttet: nå).igjen(sekunder: 3600, nå: nå.addingTimeInterval(-7200)), 0)
    }
    func testNesteErAldriDetSomStår() {
        XCTAssertEqual(BildeVist.neste(["a", "b", "c"], etter: "b", tilfeldig: false), ["c", "a", "b"])
        XCTAssertEqual(BildeVist.neste(["a", "b"], etter: "borte", tilfeldig: false), ["a", "b"])
        XCTAssertEqual(BildeVist.neste(["a"], etter: "a", tilfeldig: true), ["a"])
        for _ in 0..<20 { XCTAssertNotEqual(BildeVist.neste(["a", "b", "c"], etter: "a", tilfeldig: true).first, "a") }
    }
}

final class FingerTidTester: XCTestCase {
    private let nå = Date(timeIntervalSince1970: 1_800_000_000)
    func testStandard() {
        XCTAssertEqual(FingerTid.til(minutter: FingerTid.standard(telefon: true), telefon: true, fra: nå), nå.addingTimeInterval(900))
        XCTAssertEqual(FingerTid.til(minutter: FingerTid.standard(telefon: false), telefon: false, fra: nå), nå.addingTimeInterval(120))
    }
    func testUtenGrenseBarePåTelefonen() {
        XCTAssertEqual(FingerTid.til(minutter: 0, telefon: true, fra: nå), .distantFuture)
        XCTAssertEqual(FingerTid.til(minutter: 0, telefon: false, fra: nå), nå.addingTimeInterval(120), "veggskjermen låser alltid")
        XCTAssertFalse(FingerTid.valg(telefon: false).contains(FingerTid.tilJegLåser))
        XCTAssertTrue(FingerTid.valg(telefon: true).contains(15))
    }
}
