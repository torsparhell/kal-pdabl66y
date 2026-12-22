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
    /// Bryteren glir: flere e-poster gir alltid mindre luft, uten hopp, og verdier utenfor grensene rettes
    func testLuftenGlirMedAntallet() {
        let luft = stride(from: 4.5, through: 7.5, by: 0.1).map { ListeLuft($0).rad }
        for (a, b) in zip(luft, luft.dropFirst()) {
            XCTAssertGreaterThan(a, b)
            XCTAssertLessThan(a - b, 1.5)
        }
        XCTAssertEqual(ListeLuft(99).antall, 7.5)
        XCTAssertGreaterThan(ListeLuft(ListeLuft.standard).rad, 4, "mer luft enn i 0.241")
    }
    func testStandardErFemOgEnHalv() async {
        let valg = await MainActor.run { SettingsStore().eposterPaSkjermen }
        XCTAssertEqual(valg, 5.5)
    }
}

// Utkast fra Claude som ligger i databasen til Brev legger dem i Kladd (22.12.2026)
final class ClaudeUtkastRadTester: XCTestCase {
    private func rad(_ ekstra: String = "") throws -> ClaudeUtkastStore.Rad {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","konto":"meg@test.no","til":"kari@test.no, ola@test.no","emne":"Spørsmål","grunn":null,"laget":"2026-12-22T14:00:00+00:00""# + ekstra + "}"
        return try JSONDecoder().decode(ClaudeUtkastStore.Rad.self, from: Data(json.utf8))
    }
    private func item(_ emne: String, til: String, nøkkel: String? = nil) throws -> MailItem {
        var info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(7), subject: emne, from: "Meg <meg@test.no>", to: [til],
                               date: Date(timeIntervalSince1970: 1000), messageId: MessageID("<k@test.no>"), flags: [.draft])
        if let nøkkel { info.additionalFields = ["x-brev-kladd": nøkkel] }
        return try XCTUnwrap(MailItem(accountID: UUID(), info: info))
    }
    func testBareRaderMedTekstUtenSynkLeggesIKladd() throws {
        XCTAssertFalse(try rad().skalSynkes, "gammel rad: kladden er laget av Gmail-koblingen")
        XCTAssertTrue(try rad(#","tekst":"Hei!""#).skalSynkes)
        XCTAssertFalse(try rad(#","tekst":"Hei!","synket":"2026-12-22T14:01:00+00:00""#).skalSynkes)
    }
    func testFinnerKladden() throws {
        let r = try rad()
        XCTAssertTrue(r.passer(try item("spørsmål", til: "ola@test.no")), "én av flere mottakere holder")
        XCTAssertFalse(r.passer(try item("Spørsmål", til: "per@test.no")))
        XCTAssertTrue(r.passer(try item("Nytt emne", til: "per@test.no", nøkkel: r.id.uuidString)), "nøkkelen holder når alt er endret")
    }
    func testKladdenFårAvsenderTekstOgNøkkel() throws {
        let r = try rad(#","tekst":"Hei!\n\nMvh Meg","kopi":"per@test.no""#), konto = UUID()
        let c = r.kontekst(konto: konto)
        XCTAssertEqual(c.accountID, konto); XCTAssertEqual(c.draftKey, r.id)
        XCTAssertEqual(c.body, "Hei!\n\nMvh Meg"); XCTAssertEqual(c.cc, "per@test.no"); XCTAssertEqual(c.subject, "Spørsmål")
    }
}
