import XCTest
import SwiftMail
import Felles
@testable import BrevKjerne

// Alle adresser og tekster er oppdiktede.
private func konto(_ epost: String = "meg@test.no", gmail: Bool = false) -> Account {
    Account(displayName: "Test", label: "T", email: epost, username: epost, imapHost: "imap.test.no", smtpHost: "smtp.test.no", kind: gmail ? .gmail : .imap)
}
private func post(til: [String] = ["ola@test.no"], emne: String = "Hei", hoder: [String: String]? = nil, vedlegg: [Attachment]? = nil) -> Email {
    var e = Email(sender: EmailAddress(address: "meg@test.no"), recipients: til.map { EmailAddress(address: $0) }, ccRecipients: [], bccRecipients: [], subject: emne, textBody: "Tekst", attachments: vedlegg)
    e.additionalHeaders = hoder; return e
}

final class EmneTester: XCTestCase {
    func testKjederBlirEnForstavelse() {
        XCTAssertEqual(Emne.svar("Svar: SV: Re[2]: Fwd: Møte: ny tid"), "Sv: Møte: ny tid")
        XCTAssertEqual(Emne.videresend("Re: Møte"), "Vs: Møte")
        XCTAssertEqual(Emne.svar("***SPAM*** Re: [SPAM] Hei"), "Sv: Hei")
        XCTAssertEqual([Emne.svar(""), Emne.ryddet("Resultat: bra"), Emne.ryddet("FW: a"), Emne.rent("Svarfrist: i dag")], ["Sv:", "Resultat: bra", "Vs: a", "Svarfrist: i dag"])
    }

    /// «Neste» midt i emnet ga et mellomrom midt i ordet (2026-12-25-gj-brev-emne-neste-midt-i-ord)
    func testNesteMidtIEmnetGirIkkeMellomrom() {
        XCTAssertEqual(Emne.paaEnLinje("konti\nngent 2027", forrige: "kontingent 2027"), "kontingent 2027")
        XCTAssertEqual(Emne.paaEnLinje("Kontingent 2027\n", forrige: "Kontingent 2027"), "Kontingent 2027")
        XCTAssertEqual(Emne.paaEnLinje("Referat\nfra møtet", forrige: ""), "Referat fra møtet", "innlimt over flere linjer")
        XCTAssertEqual(Emne.paaEnLinje("Hei på deg", forrige: "Hei på de"), "Hei på deg")
    }

    /// Linjeskift i navnet på et filter ble lagret og synket (2026-12-25-gj-brev-filternavn-linjeskift)
    @MainActor func testFilternavnLagresPaaEnLinje() {
        let s = SettingsStore()
        var f = SmartFilter()
        f.name = "Foreningen\n"
        s.upsert(f)
        f.name = "Styret\nog FU"
        s.upsert(f)
        XCTAssertEqual(s.filters.filter { $0.id == f.id }.map(\.name), ["Styret og FU"])
    }
}

/// Sendefeil: varig feil prøves aldri igjen, midlertidig feil gis aldri opp
final class SendefeilTester: XCTestCase {
    func testAdresser() {
        XCTAssertEqual(AdresseSjekk.ugyldige(["a@b.no", "a@b@no", "a@b", "@b.no", "a b@c.no", "a@b..no", "a@b.n1"]), ["a@b@no", "a@b", "@b.no", "a b@c.no", "a@b..no", "a@b.n1"])
        XCTAssertEqual(["a@firma@no", "a@firma,no", "a@firma.no."].map(AdresseSjekk.forslag), ["a@firma.no", "a@firma.no", "a@firma.no"])
        XCTAssertNil(AdresseSjekk.forslag("a@firma.no"))
    }
    func testVarigEllerIkke() {
        for t in ["550 5.1.1 User unknown", "Ugyldig adresse", "552 message too large"] { XCTAssertTrue(SendeFeil.varig(t), t) }
        for t in ["Connection to smtp.test.no:587 timed out", "connect 173.194.221.550", "Socket is not connected (errno: 57) 550", "451 try again", "421 busy"] { XCTAssertFalse(SendeFeil.varig(t), t) }
    }
    func testKopiTilDegSelvBareNaarServerenIkkeLagrer() {
        let meg = konto(), gmail = konto("meg@gmail.test", gmail: true)
        XCTAssertTrue(EgenKopi.skalHa(post(), account: meg, egne: [meg, gmail]))
        XCTAssertFalse(EgenKopi.skalHa(post(), account: gmail, egne: [meg, gmail]))
        XCTAssertFalse(EgenKopi.skalHa(post(til: ["MEG@gmail.test"]), account: meg, egne: [meg, gmail]), "ekte post til deg selv ryddes ikke")
        XCTAssertEqual(EgenKopi.medKopi(post(), account: meg).bccRecipients.map(\.address), ["meg@test.no"])
        XCTAssertEqual(post().bccRecipients.count, 0)
    }
}

/// Utboksen på enheten
final class UtboksTester: XCTestCase {
    override func setUp() { OutboxEntry.saveAll([]) }

    func testFastMessageIDSaaDenIkkeSendesToGanger() throws {
        let e = OutboxEntry(post(), accountID: UUID(), draft: nil)
        let mid = try XCTUnwrap(e.messageID)
        XCTAssertTrue(mid.hasSuffix("@test.no>"))
        XCTAssertEqual(e.email.additionalHeaders?["Message-ID"], mid)
        OutboxEntry.saveAll([e])
        let lest = try XCTUnwrap(OutboxEntry.loadAll().first)
        XCTAssertEqual(lest.email.additionalHeaders?["Message-ID"], mid)
        XCTAssertEqual(OutboxEntry(post(hoder: ["message-id": "<x@y>"]), accountID: UUID(), draft: nil).messageID, "<x@y>")
    }
    func testVedleggOgAngrefristOverleverOmstart() throws {
        let data = Data("innhold".utf8)
        var e = OutboxEntry(post(vedlegg: [Attachment(filename: "a.txt", mimeType: "text/plain", data: data)]), accountID: UUID(), draft: nil)
        e.sendAfter = Date().addingTimeInterval(60)
        XCTAssertFalse(e.isReady)
        OutboxEntry.saveAll([e])
        var lest = try XCTUnwrap(OutboxEntry.loadAll().first)
        XCTAssertFalse(lest.isReady)
        XCTAssertEqual(lest.email.attachments?.map(\.data), [data])
        lest.sendAfter = Date().addingTimeInterval(-1); XCTAssertTrue(lest.isReady)
        lest.removeFiles()
        XCTAssertEqual(lest.email.attachments?.count ?? 0, 0)
    }
    func testEnSkadetPostTarIkkeMedSegResten() throws {
        let e = OutboxEntry(post(emne: "God"), accountID: UUID(), draft: nil)
        OutboxEntry.saveAll([e])
        let fil = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("brev-utboks.json")
        var liste = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fil)) as? [Any])
        liste.insert(["id": "tull"], at: 0)
        try JSONSerialization.data(withJSONObject: liste).write(to: fil)
        XCTAssertEqual(OutboxEntry.loadAll().map(\.subject), ["God"])
    }
    func testBareSvarGirPoeng() {
        func svar(_ emne: String, _ h: [String: String]?) -> Bool { OutboxEntry(post(emne: emne, hoder: h), accountID: UUID(), draft: nil).erSvar }
        XCTAssertEqual([svar("Sv: Hei", ["In-Reply-To": "<a>"]), svar("Hei", nil), svar("Vs: Hei", ["In-Reply-To": "<a>"])], [true, false, false])
    }
}

/// Kladder: ingenting Tor har skrevet skal bli borte
final class KladdTester: XCTestCase {
    override func setUp() { for d in LocalDrafts.all() { LocalDrafts.remove(d.id) } }

    func testAltKommerTilbake() throws {
        var c = ComposeContext(accountID: UUID())
        c.to = "Ola <ola@test.no>, kari@test.no"; c.bcc = "b@test.no"; c.subject = "Emne"; c.body = "Hei\n\nMvh"; c.insertedSignature = "Mvh"
        c.attachments = [Attachment(filename: "a.txt", mimeType: "text/plain", data: Data("x".utf8))]
        c.viktig = true; c.archiveAfterSend = true; c.followUp = tid("2027-01-04 08:00")
        XCTAssertTrue(LocalDrafts.save(LocalDraft(c)))
        let ut = try XCTUnwrap(LocalDrafts.all().first).context
        XCTAssertEqual([ut.to, ut.bcc, ut.subject, ut.body], [c.to, c.bcc, c.subject, c.body])
        XCTAssertEqual(ut.attachments.map(\.data), [Data("x".utf8)])
        XCTAssertTrue(ut.viktig && ut.archiveAfterSend); XCTAssertEqual(ut.followUp, c.followUp); XCTAssertEqual(ut.draftKey, c.draftKey)
        let e = LocalDraft(ut).email(from: konto())
        XCTAssertEqual(e.recipients.map(\.address), ["ola@test.no", "kari@test.no"]); XCTAssertEqual(e.bccRecipients.map(\.address), ["b@test.no"])
    }
    func testSisteLagringVinner() {
        var c = ComposeContext(accountID: nil); c.body = "1"
        LocalDrafts.lagreIBakgrunnen(c); c.body = "2"; LocalDrafts.lagreIBakgrunnen(c); c.body = "3"; LocalDrafts.lagreIBakgrunnen(c, minimert: true)
        XCTAssertEqual(LocalDrafts.all().map(\.body), ["3"]); XCTAssertEqual(LocalDrafts.all().first?.minimert, true)
        LocalDrafts.remove(c.draftKey); XCTAssertTrue(LocalDrafts.all().isEmpty)
    }
    func testHvaSomErEgenTekst() {
        func egen(_ f: (inout ComposeContext) -> Void) -> Bool { var c = ComposeContext(accountID: nil); c.insertedSignature = "Mvh Test"; c.body = "\n\nMvh Test"; f(&c); return LocalDraft(c).harEgenTekst }
        XCTAssertFalse(egen { _ in })
        XCTAssertTrue(egen { $0.body = "Hei\n\nMvh Test" })
        XCTAssertTrue(egen { $0.to = "a@test.no" })
        XCTAssertFalse(egen { $0.to = "a@test.no"; $0.subject = "Sv: x"; $0.sitat = "gammelt" }, "Brev fylte ut svaret selv")
        XCTAssertTrue(egen { $0.sitat = "gammelt"; $0.body = "Ja\n\nMvh Test" })
    }
}

/// Det mottakeren ser (HTML-utgaven) skal være teksten som står i skrivevinduet når Send trykkes
final class SendtTekstTester: XCTestCase {
    func testByttetSignaturSendesIkkeMedGammelHTML() {
        var c = ComposeContext(accountID: nil)
        c.richText = true
        c.body = "Hei\n\n-- \nPrivat signatur"
        c.richHTML = "<div><b>Hei</b><br><br>-- <br>Privat signatur</div>"
        XCTAssertEqual(c.epostHTML, c.richHTML, "vanlig: HTML-en skrivefeltet laget av teksten som står der")
        // «Fra» byttes: signaturen byttes i teksten, men skrivefeltet på iPhone lager ikke ny HTML
        c.body = "Hei\n\n-- \nKasserer"
        XCTAssertFalse(c.epostHTML?.contains("Privat signatur") ?? false, "den forrige kontoens signatur sendes ikke")
        XCTAssertTrue(c.fulltekst.contains("Kasserer"))
        c.richHTML = "<div><b>Hei</b><br><br>-- <br>Kasserer</div>"   // skrivefeltet har laget ny
        XCTAssertEqual(c.epostHTML, c.richHTML)
    }
}

/// «Send senere» som ligger på serveren: Send nå og Rediger i Utboks
@MainActor
final class PlanlagtIUtboksTester: XCTestCase {
    override func setUp() async throws {
        OutboxEntry.saveAll([])
        GjorelisteInnlogging.lagret.lagre(SupabaseOkt(access_token: "a", refresh_token: "r", expires_at: 4e9, email: "test@test.no"))
    }
    override func tearDown() async throws { OutboxEntry.saveAll([]); GjorelisteInnlogging.loggUt(); FalsktNett.utenNett() }

    /// En planlagt e-post i Utboks, lastet opp til serveren. `rad`: det serveren svarer om raden (nil = finnes ikke).
    private func lager(rad: String?) -> (MailStore, OutboxEntry) {
        var e = OutboxEntry(post(), accountID: UUID(), draft: nil)
        e.sendAfter = Date().addingTimeInterval(3600); e.scheduled = true; e.startet = true; e.serverID = UUID()
        OutboxEntry.saveAll([e])
        let id = e.serverID!.uuidString.lowercased()
        FalsktNett.sett { k in
            if k.sti.hasSuffix("/rpc/brev_planlagt_avbryt") { return (200, "false") }
            if k.sti.hasSuffix("/rpc/brev_planlagt_status") { return (200, rad.map { "[{\"id\":\"\(id)\",\"status\":\"\($0)\",\"feil\":null}]" } ?? "[]") }
            throw URLError(.notConnectedToInternet)
        }
        return (MailStore(accounts: AccountStore(), settings: SettingsStore()), e)
    }

    func testTattBortMenSvaretForsvantErIkkeSendt() async {
        // Første «Send nå» tok raden bort på serveren, men svaret kom aldri fram. Nå er raden borte.
        let (s, e) = lager(rad: nil)
        s.retryOutbox(e.id)
        await vent("svar fra serveren") { s.actionError != nil || s.outbox.first?.scheduled == nil }
        XCTAssertNil(s.actionError, "ingen «allerede sendt» om en e-post som ikke er sendt")
        XCTAssertNil(s.outbox.first?.serverID, "telefonen sender den selv – serveren gjør det aldri")
    }

    func testSendesAvServerenNaaErFortsattAlleredeSendt() async {
        let (s, e) = lager(rad: "sender")
        s.retryOutbox(e.id)
        await vent("svar fra serveren") { s.actionError != nil || s.outbox.first?.scheduled == nil }
        XCTAssertEqual(s.actionError, "E-posten er allerede sendt (eller sendes akkurat nå).")
        XCTAssertEqual(s.outbox.first?.serverID, e.serverID)
    }

    func testRedigerFortsetterPaaSammeSynkedeKladd() async {
        FalsktNett.utenNett()
        let nokkel = UUID()
        var e = OutboxEntry(post(), accountID: UUID(), draft: nil)
        e.liveKladd = nokkel.uuidString
        e.sendAfter = Date().addingTimeInterval(3600)
        OutboxEntry.saveAll([e])
        let s = MailStore(accounts: AccountStore(), settings: SettingsStore())
        s.reopenCompose = nil
        s.editOutbox(e.id)
        await vent("skrivevinduet") { s.reopenCompose != nil }
        XCTAssertEqual(s.reopenCompose?.draftKey, nokkel, "ellers blir den gamle utgaven liggende i Kladd etter sending")
        XCTAssertTrue(s.outbox.isEmpty)
    }
}

/// «Send senere» i Utboks på begge enhetene (Tor 26.12.2026): e-posten ligger på serveren, og denne enheten sender den aldri selv
@MainActor
final class PlanlagtAndreTester: XCTestCase {
    private let rad = UUID()
    private var kontoer: AccountStore!
    private var k: Account!

    override func setUp() async throws {
        OutboxEntry.saveAll([])
        UserDefaults.standard.removeObject(forKey: "brev.planlagt.tatt")
        GjorelisteInnlogging.lagret.lagre(SupabaseOkt(access_token: "a", refresh_token: "r", expires_at: 4e9, email: "test@test.no"))
        kontoer = AccountStore()
        k = konto()
        kontoer.upsert(k)
    }
    override func tearDown() async throws {
        kontoer.delete(k); OutboxEntry.saveAll([]); GjorelisteInnlogging.loggUt(); FalsktNett.utenNett()
        UserDefaults.standard.removeObject(forKey: "brev.planlagt.tatt")
    }

    private func lager() -> MailStore { MailStore(accounts: kontoer, settings: SettingsStore()) }

    /// Serveren: lista med én rad, og svarene på de fire kallene
    private func nett(status: String = "venter", tattAv: String? = nil, mid: String = "<annen@test.no>", sendNaa: String = "ok", stopp: String = "ok",
                      angre: String = "ok", ta: String = "{\"tatt\":false,\"status\":\"sender\"}", utenNettFor: String? = nil) {
        let id = rad.uuidString.lowercased(), kontoId = k.id.uuidString.lowercased()
        FalsktNett.sett { kall in
            if let u = utenNettFor, kall.sti.hasSuffix(u) { throw URLError(.notConnectedToInternet) }
            if kall.sti.hasSuffix("/brev_planlagt"), kall.metode == "GET", kall.sporsmal("select")?.contains("tatt_av") == true {
                let tatt = tattAv.map { "\"\($0)\"" } ?? "null"
                return (200, "[{\"id\":\"\(id)\",\"konto_id\":\"\(kontoId)\",\"send_at\":\"2099-01-01T08:00:00+00:00\",\"fra\":\"meg@test.no\",\"mottakere\":[\"kari@test.no\"],\"emne\":\"Planlagt fra telefonen\",\"message_id\":\"\(mid)\",\"status\":\"\(status)\",\"feil\":null,\"tatt_av\":\(tatt),\"tatt\":\"2026-01-01T08:00:00+00:00\",\"opprettet\":\"2026-01-01T07:00:00+00:00\"}]")
            }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_send_na") { return (200, "\"\(sendNaa)\"") }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_stopp") { return (200, "\"\(stopp)\"") }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_stopp_angre") { return (200, "\"\(angre)\"") }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_ta") { return (200, ta) }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_status") { return (200, "[{\"id\":\"\(id)\",\"status\":\"\(status)\",\"feil\":null}]") }
            if kall.sti.hasSuffix("/rpc/brev_planlagt_avbryt") { return (200, "false") }
            throw URLError(.notConnectedToInternet)
        }
    }
    private func kalt(_ navn: String) -> Int { FalsktNett.kall.filter { $0.sti.hasSuffix(navn) }.count }

    func testPlanlagtPaaDenAndreEnhetenVisesMenLiggerAldriIUtboksenHer() async {
        nett()
        let s = lager()
        await s.syncPlanlagtAndre()
        XCTAssertEqual(s.utboksliste.map(\.subject), ["Planlagt fra telefonen"])
        XCTAssertTrue(s.utboksliste.first?.erPlanlagt == true)
        XCTAssertTrue(s.outbox.isEmpty, "det som ligger i outbox, kan bli sendt herfra")
        await s.flushOutbox()
        XCTAssertTrue(s.outbox.isEmpty)
        XCTAssertEqual(kalt("/rpc/brev_planlagt_ta") + kalt("/rpc/brev_planlagt_send_na"), 0, "ingenting skjer uten at Tor trykker")
    }

    func testMinEgenPlanlagteVisesIkkeToGanger() async {
        var e = OutboxEntry(post(), accountID: k.id, draft: nil)
        e.sendAfter = Date().addingTimeInterval(86400); e.scheduled = true; e.startet = true
        OutboxEntry.saveAll([e])
        nett(mid: e.messageID ?? "")   // opplastingen kom fram, men svaret forsvant: raden har samme Message-ID
        let s = lager()
        await s.syncPlanlagtAndre()
        XCTAssertEqual(s.utboksliste.count, 1)
    }

    func testSendNaaBerServerenSendeOgSenderAldriSelv() async {
        nett()
        let s = lager()
        await s.syncPlanlagtAndre()
        s.retryOutbox(rad)
        await vent("svar fra serveren") { self.kalt("/rpc/brev_planlagt_send_na") == 1 && s.utboksliste.first?.erPlanlagt == false }
        s.retryOutbox(rad); s.retryOutbox(rad)   // utålmodige trykk
        XCTAssertTrue(s.outbox.isEmpty, "serveren sender – lå den i outbox her, gikk den to ganger")
        XCTAssertNil(s.actionError)
    }

    func testSendNaaNaarServerenAltSenderSierFra() async {
        nett(sendNaa: "sender")
        let s = lager()
        await s.syncPlanlagtAndre()
        s.retryOutbox(rad)
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError, "«Planlagt fra telefonen» er allerede sendt (eller sendes akkurat nå).")
        XCTAssertTrue(s.outbox.isEmpty)
    }

    func testRedigerNaarServerenTokDenForstAapnerIngenting() async {
        nett()   // «ta» svarer at serveren sender den
        let s = lager()
        s.reopenCompose = nil
        await s.syncPlanlagtAndre()
        s.editOutbox(rad)
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError, "«Planlagt fra telefonen» er allerede sendt (eller sendes akkurat nå).")
        XCTAssertNil(s.reopenCompose, "ellers kunne Tor rette og sende en e-post serveren alt har sendt")
        XCTAssertTrue(s.outbox.isEmpty)
    }

    func testRedigerFaarEpostenMedVedleggOgSammeKladd() async throws {
        let vedlegg = Attachment(filename: "regning.pdf", mimeType: "application/pdf", data: Data(repeating: 7, count: 40_000))
        var original = OutboxEntry(post(emne: "Planlagt fra telefonen", hoder: ["In-Reply-To": "<spm@test.no>"], vedlegg: [vedlegg]), accountID: k.id, draft: nil)
        original.liveKladd = UUID().uuidString
        original.completesTaskID = "oppgave-1"
        let pakke = try XCTUnwrap(original.planlagtPakke)
        original.removeFiles()   // på den andre enheten finnes ikke filene
        let svar = String(data: try JSONSerialization.data(withJSONObject: ["tatt": true, "pakke": pakke]), encoding: .utf8)!
        nett(ta: svar)
        let s = lager()
        s.reopenCompose = nil
        await s.syncPlanlagtAndre()
        s.editOutbox(rad); s.editOutbox(rad)   // dobbelttrykk
        await vent("skrivevinduet") { s.reopenCompose != nil }
        let c = try XCTUnwrap(s.reopenCompose)
        XCTAssertEqual(c.subject, "Planlagt fra telefonen")
        XCTAssertEqual(c.to, "ola@test.no")
        XCTAssertEqual(c.attachments.map(\.filename), ["regning.pdf"])
        XCTAssertEqual(c.attachments.first?.data.count, 40_000, "vedlegget følger med")
        XCTAssertEqual(c.draftKey.uuidString, original.liveKladd)
        XCTAssertNotNil(c.inReplyTo)
        XCTAssertEqual(c.completeTaskID, "oppgave-1")
        XCTAssertEqual(kalt("/rpc/brev_planlagt_ta"), 1)
        XCTAssertTrue(s.utboksliste.isEmpty, "åpnet i skrivevinduet: står ikke i Utboks i tillegg")
    }

    func testRedigerUtenSvarLaterIkkeSomOgTattHalvveisStaarIUtboks() async {
        nett(utenNettFor: "/rpc/brev_planlagt_ta")
        let s = lager()
        s.reopenCompose = nil
        await s.syncPlanlagtAndre()
        s.editOutbox(rad)
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError?.hasPrefix("Fikk ikke svar fra serveren, så e-posten er ikke åpnet."), true)
        XCTAssertNil(s.reopenCompose)
        XCTAssertEqual(s.utboksliste.count, 1, "den står der fortsatt")
        // Kallet kom likevel fram: raden er tatt av denne enheten. Da skal den stå i Utboks som ikke sendt, ikke forsvinne.
        nett(status: "tatt", tattAv: BrevEnhet.id)
        await s.syncPlanlagtAndre()
        XCTAssertEqual(s.utboksliste.count, 1)
        XCTAssertNotNil(s.utboksliste.first?.lastError)
        XCTAssertFalse(s.utboksliste.first?.erPlanlagt ?? true)
    }

    func testSlettStopperPaaServerenOgAngreSetterDenTilbake() async {
        nett()
        let s = lager()
        await s.syncPlanlagtAndre()
        let angre = s.slettFraUtboksMedAngre(rad)
        XCTAssertNotNil(angre)
        XCTAssertTrue(s.utboksliste.isEmpty)
        await vent("stoppet") { self.kalt("/rpc/brev_planlagt_stopp") == 1 }
        angre?.tilbake?()
        await vent("angret") { self.kalt("/rpc/brev_planlagt_stopp_angre") == 1 && s.utboksliste.count == 1 }
        XCTAssertNil(s.actionError)
        XCTAssertTrue(s.outbox.isEmpty)
    }

    func testSlettUtenNettLaterIkkeSomDenErStoppet() async {
        nett(utenNettFor: "/rpc/brev_planlagt_stopp")
        let s = lager()
        await s.syncPlanlagtAndre()
        _ = s.slettFraUtboksMedAngre(rad)
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError?.contains("ikke stoppet og sendes som planlagt"), true)
        XCTAssertEqual(s.utboksliste.count, 1, "den står i Utboks igjen")
    }

    func testSlettNaarServerenAltSenderSierFra() async {
        nett(stopp: "sender")
        let s = lager()
        await s.syncPlanlagtAndre()
        _ = s.slettFraUtboksMedAngre(rad)
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError, "«Planlagt fra telefonen» er allerede sendt (eller sendes akkurat nå).")
    }

    /// Enheten som planla den: den andre har åpnet den for retting. Den gamle utgaven skal aldri sendes herfra.
    func testTattPaaDenAndreEnhetenGaarUtAvUtboksUtenAaSendes() async {
        var e = OutboxEntry(post(), accountID: k.id, draft: nil)
        e.sendAfter = Date().addingTimeInterval(-60); e.scheduled = true; e.startet = true; e.serverID = rad
        OutboxEntry.saveAll([e])
        nett(status: "tatt", tattAv: "den-andre-enheten", mid: e.messageID ?? "")
        let s = lager()
        s.retryOutbox(e.id)   // «Send nå» her mens den er tatt der
        await vent("beskjed") { s.actionError != nil }
        XCTAssertEqual(s.actionError, "«Hei» er åpnet for retting på en annen enhet, og blir ikke sendt før den sendes derfra.")
        XCTAssertTrue(s.outbox.isEmpty)
        // Og uten trykk: lista fra serveren rydder den bort
        OutboxEntry.saveAll([e])
        let s2 = lager()
        await s2.syncPlanlagtAndre()
        XCTAssertTrue(s2.utboksliste.isEmpty)
    }
}

final class UtsettTester: XCTestCase {
    func valg(_ naa: String) -> [String] { SnoozeOption.options(now: tid(naa)).map { "\($0.title) \(tekst($0.date))" } }
    func testOverAarsskiftet() {
        XCTAssertEqual(valg("2026-12-31 21:00"), ["I morgen 2027-01-01 08:00", "Denne helgen 2027-01-02 09:00", "Neste uke 2027-01-04 08:00"])
        XCTAssertEqual(valg("2026-12-31 10:00").first, "Senere i dag 2026-12-31 13:00")
    }
    func testMandagOgSommertid() {
        XCTAssertTrue(valg("2026-12-28 10:00").contains("Neste uke 2027-01-04 08:00"), "mandag: neste mandag, ikke i dag")
        XCTAssertTrue(valg("2027-03-27 21:00").contains("I morgen 2027-03-28 08:00"))
        XCTAssertFalse(valg("2027-03-27 21:00").contains { $0.hasPrefix("Denne helgen") })
    }
}

/// «Prøv igjen» i feilbanneret gjør det som faktisk feilet (25.12.2026)
@MainActor
final class FeilbannerProvTester: XCTestCase {
    private func lager() -> MailStore { MailStore(accounts: AccountStore(), settings: SettingsStore()) }

    func testVedleggsfeilUtenHandlingHarIngenKnapp() {
        let m = lager()
        m.actionError = "Vedlegget «a.pdf» lot seg ikke åpne."
        XCTAssertFalse(m.kanProveIgjen)
        m.actionError = "Fikk ikke kontakt med serveren."
        XCTAssertTrue(m.kanProveIgjen)
    }

    func testEgenHandlingKjoresOgGlemmesVedNesteFeil() async {
        final class Teller { var antall = 0 }
        let teller = Teller(), m = lager()
        m.meldFeil("Fikk ikke lagt ved 1 av 2 filer.") { teller.antall += 1 }
        XCTAssertTrue(m.kanProveIgjen)
        await m.provIgjenEtterFeil()
        XCTAssertEqual(teller.antall, 1)
        XCTAssertNil(m.actionError)
        m.meldFeil("Kladden ble ikke lagret på telefonen.")
        XCTAssertFalse(m.kanProveIgjen)
    }

    /// Kladd, utkast fra Claude, Svar og Videresend fra lista (og alt på Mac): «Prøv igjen» hentet bare innboksen, og
    /// skrivevinduet kom aldri (2026-12-25-gj-brev-prov-igjen-kladd-og-mac)
    func testProvIgjenHenterOgAapnerSkrivevinduet() async throws {
        let info = MessageInfo(sequenceNumber: SequenceNumber(1), uid: UID(4711), subject: "Hei", from: "Kari <kari@test.no>", to: ["meg@test.no"],
                               date: Date(timeIntervalSince1970: 1_000_000), messageId: MessageID("<prov-igjen@test.no>"), flags: [], parts: [])
        let item = try XCTUnwrap(MailItem(accountID: UUID(), info: info))
        final class Svar { var apnet: [Message] = [] }
        let svar = Svar(), m = lager()
        // Ikke lagret på enheten, og kontoen kan ikke nås: hentingen feiler
        await m.hentOgSkriv(item, feiltekst: "Fikk ikke hentet kladden") { svar.apnet.append($0) }
        XCTAssertTrue(svar.apnet.isEmpty)
        XCTAssertEqual(m.actionError?.hasPrefix("Fikk ikke hentet kladden"), true)
        XCTAssertTrue(m.kanProveIgjen)
        // Nå lar den seg hente
        BodyDisk.save(Message(header: info, parts: []), id: item.id)
        await vent("lagret e-post") { BodyDisk.load(item.id) != nil }
        await m.provIgjenEtterFeil()
        XCTAssertEqual(svar.apnet.count, 1, "«Prøv igjen» skal åpne skrivevinduet, ikke bare hente innboksen")
        XCTAssertNil(m.actionError)
        // Feilen over huskes som «siste feil» i to sekunder (feilKilde): vent, så neste test ikke arver tjenesten
        try? await Task.sleep(for: .seconds(2.1))
    }
}
