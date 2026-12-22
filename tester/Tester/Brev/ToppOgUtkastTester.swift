import XCTest
import SwiftMail
@testable import BrevKjerne

// Utkast lagt til side, og toppen av åpen e-post (22.12.2026). Alt er oppdiktet.
private func kladd(_ tekst: String = "Hei Kari", _ emne: String = "Betaling for festen", rad: UUID? = nil, åpnet: Bool = true) -> ComposeContext {
    let info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(7), subject: emne, from: "Meg <meg@test.no>", to: ["kari@test.no"],
                           date: Date(timeIntervalSince1970: 1000), messageId: MessageID("<k@test.no>"), flags: [.draft])
    var c = ComposeContext(accountID: UUID())
    c.draft = MailItem(accountID: UUID(), info: info)
    c.to = "kari@test.no"; c.subject = emne; c.body = tekst; c.kladdTekst = tekst; c.claudeRad = rad
    if åpnet { c.apnetInnhold = c.heltInnhold }
    return c
}

final class LagtTilSideTester: XCTestCase {
    // 1: sendt et annet sted
    func testFerdigClaudeUtkast() {
        let rad = UUID()
        XCTAssertTrue(LagtTilSide.claudeFerdig(rad, apne: []))
        XCTAssertFalse(LagtTilSide.claudeFerdig(rad, apne: [rad]), "ligger fortsatt i «Fra Claude»")
        XCTAssertFalse(LagtTilSide.claudeFerdig(rad, apne: nil), "uten svar fra serveren ryddes ingenting")
        XCTAssertFalse(LagtTilSide.claudeFerdig(nil, apne: []))
    }
    func testSendtEtterSisteEndring() {
        let endret = Date(timeIntervalSince1970: 5000)
        XCTAssertTrue(LagtTilSide.sendtEtter(Date(timeIntervalSince1970: 6000), emne: "Sv: Betaling for festen", utkast: "Betaling for festen", endret: endret))
        XCTAssertFalse(LagtTilSide.sendtEtter(Date(timeIntervalSince1970: 4000), emne: "Betaling for festen", utkast: "Betaling for festen", endret: endret))
        XCTAssertFalse(LagtTilSide.sendtEtter(Date(timeIntervalSince1970: 6000), emne: "Noe annet", utkast: "Betaling for festen", endret: endret))
    }
    func testEgneEndringerOppdages() {
        var c = kladd()
        XCTAssertTrue(LagtTilSide.utenEgneEndringer(c))
        c.body += " og hilsen"; XCTAssertFalse(LagtTilSide.utenEgneEndringer(c))
        c = kladd(); c.to = "ola@test.no"; XCTAssertFalse(LagtTilSide.utenEgneEndringer(c), "ny mottaker er også en endring")
        c = kladd(); c.attachments = [Attachment(filename: "a.txt", mimeType: "text/plain", data: Data("x".utf8))]
        XCTAssertFalse(LagtTilSide.utenEgneEndringer(c))
        // Lagt til side av en eldre versjon
        c = kladd(åpnet: false); XCTAssertTrue(LagtTilSide.utenEgneEndringer(c))
        c.body = "Omskrevet"; XCTAssertFalse(LagtTilSide.utenEgneEndringer(c))
        c = ComposeContext(accountID: UUID()); c.body = "Helt ny"; XCTAssertFalse(LagtTilSide.utenEgneEndringer(c))
    }
    func testOverleverOmstart() {
        let c = LocalDraft(kladd()).context
        XCTAssertTrue(LagtTilSide.utenEgneEndringer(c)); XCTAssertNotNil(c.apnetInnhold)
    }

    // 2: eldre enn ett døgn til Kladd
    func testEtterEttDøgn() {
        let nå = Date()
        XCTAssertFalse(LagtTilSide.skalTilKladd(endret: nå.addingTimeInterval(-23 * 3600), nå: nå))
        XCTAssertTrue(LagtTilSide.skalTilKladd(endret: nå.addingTimeInterval(-25 * 3600), nå: nå))
    }
    @MainActor func testSlippesBareNårServerenHarDet() async {
        var påServer = false, lagringer = 0, sluppet = 0
        // Lagret, men serveren viser den ikke: kopien på enheten blir
        var ok = await LagtTilSide.flytt(lagre: { lagringer += 1; return true }, ligger: { false }, uendret: { true }, slipp: { sluppet += 1 })
        XCTAssertFalse(ok); XCTAssertEqual(sluppet, 0)
        // Uten nett
        ok = await LagtTilSide.flytt(lagre: { false }, ligger: { false }, uendret: { true }, slipp: { sluppet += 1 })
        XCTAssertFalse(ok); XCTAssertEqual(sluppet, 0)
        // Tor åpnet det imens
        ok = await LagtTilSide.flytt(lagre: { true }, ligger: { true }, uendret: { false }, slipp: { sluppet += 1 })
        XCTAssertFalse(ok); XCTAssertEqual(sluppet, 0)
        ok = await LagtTilSide.flytt(lagre: { lagringer += 1; påServer = true; return true }, ligger: { påServer }, uendret: { true }, slipp: { sluppet += 1 })
        XCTAssertTrue(ok); XCTAssertEqual(sluppet, 1)
        // Ligger der alt: lastes ikke opp en gang til
        let før = lagringer
        ok = await LagtTilSide.flytt(lagre: { lagringer += 1; return true }, ligger: { true }, uendret: { true }, slipp: { sluppet += 1 })
        XCTAssertTrue(ok); XCTAssertEqual(lagringer, før)
    }

    // 3: dratt ned uten endringer
    func testIngenKnappUtenEndringer() {
        XCTAssertFalse(LagtTilSide.trengerKnapp(kladd()))
        var c = kladd(); c.body += "!"; XCTAssertTrue(LagtTilSide.trengerKnapp(c))
        c = ComposeContext(accountID: UUID()); c.body = "Ny e-post"; XCTAssertTrue(LagtTilSide.trengerKnapp(c))
        c = kladd(åpnet: false); XCTAssertTrue(LagtTilSide.trengerKnapp(c), "vet ikke sikkert: behold knappen")
    }
}

final class ToppTester: XCTestCase {
    func testBokstaverIAvataren() {
        XCTAssertEqual(["Kari Nordmann", "(Post) Eksempel AS", "\"Ola\" Test", "ærlig@test.no", "1881", "(-)"].map(Avatar.bokstaver), ["KN", "PE", "OT", "ÆT", "1", "?"])
    }
    func testDatoen() {
        let nå = tid("2026-12-22 14:00")
        XCTAssertEqual(DateText.topp(tid("2026-12-22 12:53"), nå: nå), "i dag 12:53")
        XCTAssertEqual(DateText.topp(tid("2026-12-21 09:10"), nå: nå), "i går 09:10")
        XCTAssertEqual(DateText.topp(tid("2026-12-03 09:10"), nå: nå), "3. des. 09:10")
        XCTAssertEqual(DateText.topp(tid("2025-12-03 09:10"), nå: nå), "3. des. 2025 09:10")
    }
    func testAngreIkkeFaktura() {
        let i = kladd().draft!
        Fiken.dismiss(i); XCTAssertTrue(Fiken.isDismissed(i))
        Fiken.angreDismiss(i); XCTAssertFalse(Fiken.isDismissed(i))
    }
    func testFikenIListaErAvFraStart() async {
        let av = await MainActor.run { SettingsStore().fikenILista }
        XCTAssertFalse(av)
    }
}
