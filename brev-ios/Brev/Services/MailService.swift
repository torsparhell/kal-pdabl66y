import Foundation
import SwiftMail

enum MailError: LocalizedError {
    case missingPassword
    case tidsavbrudd
    var errorDescription: String? {
        switch self {
        case .missingPassword: return "Passord mangler. Legg det inn under Innstillinger."
        case .tidsavbrudd: return "Serveren svarte ikke. Prøver igjen ved neste oppdatering."
        }
    }
}

// Tidsgrense ligger i felles/Epost/Epostsender.swift (flyttet 15.12.2026). Brev gir den MailError.tidsavbrudd.

/// Snakker med én konto (IMAP for innboks, SMTP for sending).
/// Holder én IMAP-tilkobling åpen og kobler til på nytt hvis den har falt ut.
actor MailService {
    let account: Account
    private var imap: IMAPServer?

    init(account: Account) {
        self.account = account
    }

    // MARK: Tilkobling

    private func password() throws -> String {
        guard let p = Keychain.password(for: account.id), !p.isEmpty else { throw MailError.missingPassword }
        return p
    }

    private func connectedServer() async throws -> IMAPServer {
        if let imap { return imap }
        // Mobilnett og oppvåkning fra bakgrunnen gir ofte et tidsavbrudd første gang – prøv opptil tre ganger
        var server = IMAPServer(host: account.imapHost, port: account.imapPort)
        for attempt in 0..<3 {
            do {
                try await server.connect()
                break
            } catch {
                if attempt == 2 { throw error }
                try? await server.disconnect()
                try await Task.sleep(for: .seconds(attempt == 0 ? 1 : 3))
                server = IMAPServer(host: account.imapHost, port: account.imapPort)
            }
        }
        if account.usesGoogleLogin {
            let id = account.id
            let email = account.email
            let token = try await GoogleAuth.shared.accessToken(for: id)
            try await server.authenticateXOAUTH2(email: email, accessToken: token)
            await server.setXOAUTH2AccessTokenProvider(email: email) {
                try await GoogleAuth.shared.accessToken(for: id)
            }
        } else {
            try await server.login(username: account.username, password: try password())
        }
        _ = try? await server.listSpecialUseMailboxes()
        imap = server
        return server
    }

    /// Kjører en operasjon med INBOX valgt.
    private func inInbox<T>(_ operation: (IMAPServer, Mailbox.Selection) async throws -> T) async throws -> T {
        try await inMailbox("INBOX", operation)
    }

    // Én mappe-operasjon om gangen på tilkoblingen (Tor 2.12.2026). Uten dette kunne søkeindeksen velge
    // «Alle e-poster» midt i en innhenting av innboksen; «de 60 nyeste» ble da hentet fra feil mappe, og
    // innboksen viste gamle e-poster fra 2012/2023 som ikke kunne åpnes («No body structure received»).
    private var opptatt = false
    private var venter: [CheckedContinuation<Void, Never>] = []

    /// `først`: innboksen går foran alt som venter (søkeindeks, forhåndsvisninger), så den aldri står bak
    /// en stor bakgrunnshenting (Tor 7.12.2026: Mac-en var langt bak om morgenen og Oppdater gjorde ingenting).
    private func lås(først: Bool = false) async {
        if !opptatt { opptatt = true; return }
        await withCheckedContinuation { c in
            if først { venter.insert(c, at: 0) } else { venter.append(c) }
        }
    }

    private func låsOpp() {
        if venter.isEmpty { opptatt = false } else { venter.removeFirst().resume() }
    }

    /// Kjører en operasjon med en mappe valgt. Prøver én gang til med ny tilkobling hvis den feiler.
    /// `gjentaEtterStart: false` brukes for APPEND: har operasjonen startet, kan serveren ha tatt imot e-posten
    /// før forbindelsen falt, og et nytt forsøk ga da dobbel kladd eller to kopier i Sendt (feiljakt b07-05).
    private func inMailbox<T>(_ name: String, først: Bool = false, gjentaEtterStart: Bool = true, avbrytbar: Bool = false, frist: TimeInterval = 120, _ operation: (IMAPServer, Mailbox.Selection) async throws -> T) async throws -> T {
        await lås(først: først)
        defer { låsOpp() }
        // Ble jobben avbrutt mens den sto i kø (f.eks. Tor trykket på en annen mappe), kjøres den ikke:
        // før ble hvert trykk liggende i køen og kjørt etter tur, så seks trykk på Sendt ga seks hentinger
        // etter hverandre før noe skjedde (Tor 21.12.2026)
        // Gjelder bare henting (avbrytbar), aldri arkiver/send/flytt.
        if avbrytbar { try Task.checkCancellation() }
        // Frist for selve kommandoen (gk-brev-1-01): svarer serveren aldri, ble låsen holdt for alltid, og arkiver,
        // søk og flytt sto i kø bak den. Etter 120 s kobles forbindelsen fra, så kommandoen feiler og låsen slippes.
        // Fristen gjelder hele kommandoen, så det som bare tar lang tid på tregt nett (store vedlegg opp eller ned,
        // henting av mange e-poster) får lengre frist – før ble det kuttet etter 120 s og startet forfra (fe-brev-06).
        let fristGikk = FristFlagg()
        let vakt = Task { [weak self] in
            try? await Task.sleep(for: .seconds(frist))
            guard !Task.isCancelled else { return }
            fristGikk.gikk = true
            await self?.kobleFraEtterFrist()
        }
        defer { vakt.cancel() }
        var startet = false
        do {
            let server = try await tilkobletMedFrist()
            let selection = try await server.selectMailbox(name)
            startet = true
            return try await operation(server, selection)
        } catch MailError.missingPassword {
            throw MailError.missingPassword
        } catch GoogleAuthError.needsSignIn {
            throw GoogleAuthError.needsSignIn
        } catch {
            await kobleFraEtterFrist()
            // Et nyere søk har tatt over og koblet fra (avbrytSøk): ikke kjør det gamle en gang til
            if avbrytbar, Task.isCancelled { throw CancellationError() }
            if fristGikk.gikk { throw MailError.tidsavbrudd }
            if startet && !gjentaEtterStart { throw error }
            let server = try await tilkobletMedFrist()
            let selection = try await server.selectMailbox(name)
            return try await operation(server, selection)
        }
    }

    private final class FristFlagg: @unchecked Sendable { var gikk = false }

    /// Frist for kommandoer som henter mye (en hel e-post med vedlegg, en hel mappe): 10 minutter
    private static let langFrist: TimeInterval = 600
    /// Frist for å laste opp en e-post (kladd, kopi i Sendt): 120 s + 1 s per 50 kB, høyst 15 minutter
    private static func frist(for email: Email) -> TimeInterval {
        let vedlegg = (email.attachments ?? []).reduce(0) { $0 + $1.data.count }
        let byte = Double(vedlegg) * 1.37 + Double(email.textBody.utf8.count + (email.htmlBody?.utf8.count ?? 0))
        return min(900, 120 + byte / 50_000)
    }

    /// Glemmer forbindelsen før den kobles fra: frakoblingen tar tid, og hadde en ny kommando koblet til imens, ble den nye
    /// forbindelsen glemt og hang igjen på serveren (feiljakt 23.12.2026)
    private func kobleFraEtterFrist() async {
        let gammel = imap
        imap = nil
        try? await gammel?.disconnect()
    }

    /// Tilkobling og innlogging gir opp etter 30 s, så låsen ikke holdes av en forbindelse som henger
    /// (feiljakt b07-04, 12.12.2026). Selve kommandoene har ikke egen frist ennå.
    private func tilkobletMedFrist() async throws -> IMAPServer {
        if let imap { return imap }
        return try await Tidsgrense.kjør(30, feil: MailError.tidsavbrudd) { try await self.connectedServer() }
    }

    /// SMTP-sendingen er felles med Regnskap (felles/Epost, Tor 15.12.2026): samme tilkobling, innlogging og frist som før
    private var sender: Epostsender {
        let id = account.id
        let innlogging: Epostsender.Innlogging
        if account.usesGoogleLogin {
            innlogging = .google(epost: account.email, token: { try await GoogleAuth.shared.accessToken(for: id) })
        } else {
            innlogging = .passord(bruker: account.username, passord: {
                guard let p = Keychain.password(for: id), !p.isEmpty else { throw MailError.missingPassword }
                return p
            })
        }
        var s = Epostsender(host: account.smtpHost, port: account.smtpPort, innlogging: innlogging)
        s.tidsfeil = MailError.tidsavbrudd
        return s
    }

    func disconnect() async {
        try? await imap?.disconnect()
        imap = nil
    }

    /// Brukes av «Test tilkobling» i innstillingene.
    func testConnection() async throws -> Int {
        await disconnect()
        let count = try await inInbox { _, selection in selection.messageCount }
        try await sender.test()
        await disconnect()
        return count
    }

    // MARK: Lese

    /// Gmails tråd-ID (X-GM-THRID) for e-post i innboksen, som tekst. Det er samme tall som står etter
    /// «thread-f:» i Gmail-lenker, og det er slik gjøremål fra den daglige kjøringen peker på e-posten.
    func gmailThreadIDs(uids: [UInt32]) async throws -> [UInt32: String] {
        guard account.kind == .gmail || account.imapHost.lowercased().contains("gmail"), !uids.isEmpty else { return [:] }
        return try await inInbox { server, _ in
            let attrs = try await server.fetchGmailAttributes(for: UIDSet(uids.map { UID($0) }))
            var result: [UInt32: String] = [:]
            for (uid, a) in attrs { result[uid.value] = String(a.threadID) }
            return result
        }
    }

    /// De nyeste i innboksen, pluss e-post med disse UID-ene (utsatt e-post som har sklidd ut av de nyeste,
    /// feiljakt gk-brev-29). UID-er som ikke lenger finnes i innboksen, gir ingenting.
    func fetchInbox(limit: Int = 60, ogsa ekstra: [UInt32] = []) async throws -> [MailItem] {
        let id = account.id
        return try await inMailbox("INBOX", først: true, frist: Self.langFrist) { server, selection in
            guard let latest = selection.latest(limit) else { return [] }
            var infos = try await server.fetchMessageInfosBulk(using: latest)
            let har = Set(infos.compactMap { $0.uid?.value })
            let mangler = Array(Set(ekstra)).filter { !har.contains($0) }
            if !mangler.isEmpty {
                // Feiler tilleggshentingen, vises i det minste de nyeste
                if let flere = try? await server.fetchMessageInfosBulk(using: UIDSet(mangler.map { UID($0) })) {
                    infos += flere
                }
            }
            return infos.compactMap { MailItem(accountID: id, info: $0) }
        }
    }

    /// Én e-post i innboksen (fra et push-varsel)
    func fetchInboxItem(uid: UInt32) async throws -> MailItem? {
        let id = account.id
        return try await inInbox { server, _ in
            let infos = try await server.fetchMessageInfosBulk(using: UIDSet(UID(uid)))
            return infos.first.flatMap { MailItem(accountID: id, info: $0) }
        }
    }

    /// Navnet på en spesialmappe hos denne kontoen (Gmail: «[Gmail]/Sent Mail» osv.)
    private var specialNames: [SpecialFolder: String] = [:]
    private var listedAll = false

    func folderName(_ folder: SpecialFolder) async throws -> String {
        if let known = specialNames[folder] { return known }
        // Samme lås som mappeoperasjonene: ellers kunne søkeindeksen sende LIST midt i innhentingen
        // av innboksen på samme forbindelse (feiljakt b07-03, Tor 7.12.2026)
        await lås()
        defer { låsOpp() }
        if let known = specialNames[folder] { return known }
        let server = try await tilkobletMedFrist()
        if !listedAll {
            _ = try? await server.listMailboxes()
            listedAll = true
        }
        let info: Mailbox.Info
        switch folder {
        case .drafts: info = try await server.draftsFolder
        case .sent: info = try await server.sentFolder
        case .archive: info = try await server.archiveFolder
        case .junk: info = try await server.junkFolder
        case .trash: info = try await server.trashFolder
        }
        specialNames[folder] = info.name
        return info.name
    }

    /// De nyeste e-postene i en spesialmappe
    /// `først`: mappen Tor nettopp trykket på går foran bakgrunnsarbeid (forhåndsvisninger, nedlasting, søkeindeks)
    /// på den ene tilkoblingen – før sto den bak alt dette, og Sendt kunne bruke minutter (Tor 21.12.2026)
    func fetchFolder(_ folder: SpecialFolder, limit: Int = 50, først: Bool = false) async throws -> [MailItem] {
        let id = account.id
        let name = try await folderName(folder)
        return try await inMailbox(name, først: først, avbrytbar: true, frist: Self.langFrist) { server, selection in
            guard let latest = selection.latest(limit) else { return [] }
            let infos = try await server.fetchMessageInfosBulk(using: latest)
            return infos.compactMap { info -> MailItem? in
                var item = MailItem(accountID: id, info: info)
                item?.folder = name
                return item
            }
        }
    }

    /// De nyeste e-postene i en av kontoens egne mapper (fullt IMAP-navn, f.eks. «Foreningen/Styret»)
    func fetchNamed(_ name: String, limit: Int = 50, først: Bool = false) async throws -> [MailItem] {
        let id = account.id
        return try await inMailbox(name, først: først, avbrytbar: true, frist: Self.langFrist) { server, selection in
            guard let latest = selection.latest(limit) else { return [] }
            let infos = try await server.fetchMessageInfosBulk(using: latest)
            return infos.compactMap { info -> MailItem? in
                var item = MailItem(accountID: id, info: info)
                item?.folder = name
                return item
            }
        }
    }

    /// Henter hele e-posten. Bruker BODY.PEEK, så den blir ikke merket som lest av seg selv.
    /// `først`: e-posten Tor åpner går foran bakgrunnshentingen (lagring av de nyeste e-postene, Tor 21.12.2026)
    func fetchMessage(_ item: MailItem, først: Bool = false) async throws -> Message {
        do {
            return try await inMailbox(item.folder, først: først, frist: Self.langFrist) { server, _ in
                do {
                    return try await server.fetchMessage(from: item.info)
                } catch {
                    // Gmail svarer «Some messages could not be FETCHed (Failure)» på enkelte deler av noen
                    // e-poster (f.eks. returmeldinger fra Outlook med vedlagt .eml). Hent da hele e-posten rå og
                    // del den opp på telefonen/Mac-en i stedet (Tor 10.12.2026).
                    guard let uid = item.info.uid else { throw error }
                    let rå = try await server.fetchRawMessage(identifier: uid)
                    guard !rå.isEmpty, let tolket = try? EMLParser.parse(rå) else { throw error }
                    return Message(header: item.info, parts: tolket.parts)
                }
            }
        } catch {
            // «No body structure received»: e-posten har fått ny plass (flyttet, arkivert, eller UID-en i
            // søkeindeksen er gammel). Finn den igjen på Message-ID i mappen, innboksen og arkivet (Tor 2.12.2026).
            guard let mid = item.info.messageId?.description, !mid.isEmpty else { throw error }
            var mapper = [item.folder, "INBOX"]
            if let arkiv = try? await folderName(.archive) { mapper.append(arkiv) }
            if let sendt = try? await folderName(.sent) { mapper.append(sendt) }
            var prøvd = Set<String>()
            for mappe in mapper where prøvd.insert(mappe).inserted {
                let funnet: Message? = try? await inMailbox(mappe, først: først, frist: Self.langFrist) { server, _ in
                    let treff: UIDSet = try await server.search(criteria: [.header("Message-ID", mid)])
                    guard let uid = treff.toArray().last,
                          let info = try await server.fetchMessageInfosBulk(using: UIDSet(uid)).first else { return nil }
                    return try await server.fetchMessage(from: info)
                }
                if let funnet { return funnet }
            }
            throw error
        }
    }

    /// Bare teksten i e-posten, uten vedlegg (Tor 17.12.2026: søk i teksten i e-postene fra de siste 30
    /// dagene). Henter strukturen og så én tekstdel – ren tekst om den finnes, ellers HTML.
    func fetchTekst(_ item: MailItem) async throws -> String? {
        guard let melding = try await fetchTekstMelding(item) else { return nil }
        return melding.textBody ?? melding.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) }
    }

    /// Bare tekstdelen som en `Message` (uten vedlegg) – til forhåndsvisning i mappene, så en mappe ikke
    /// laster ned PDF-er og bilder i 25 e-poster bare for å vise første linje (Tor 21.12.2026: mappene hang)
    func fetchTekstMelding(_ item: MailItem) async throws -> Message? {
        guard let uid = item.info.uid else { return nil }
        return try await inMailbox(item.folder, avbrytbar: true) { server, _ in
            let deler = try await server.fetchStructure(uid)
            let tekstdeler = deler.filter { d in
                d.disposition?.lowercased().hasPrefix("attachment") != true && (d.filename ?? "").isEmpty
            }
            let type = { (d: MessagePart) in d.contentType.lowercased() }
            guard let valgt = tekstdeler.first(where: { type($0).hasPrefix("text/plain") })
                    ?? tekstdeler.first(where: { type($0).hasPrefix("text/html") }) else { return nil }
            var del = valgt
            del.data = try await server.fetchAndDecodeMessagePartData(messageInfo: item.info, part: valgt)
            return Message(header: item.info, parts: [del])
        }
    }

    // MARK: Handlinger

    private func set(_ uid: UInt32) -> UIDSet { UIDSet(UID(uid)) }

    func setSeen(_ uid: UInt32, _ seen: Bool, in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            try await server.store(flags: [.seen], on: self.set(uid), operation: seen ? .add : .remove)
        }
    }

    func setFlagged(_ uid: UInt32, _ flagged: Bool, in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            try await server.store(flags: [.flagged], on: self.set(uid), operation: flagged ? .add : .remove)
        }
    }

    /// Egne nøkkelord på e-posten (flaggfarge, $MDNSent – Tor 6.12.2026)
    func settNøkkelord(_ uid: UInt32, på: [String], av: [String], in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            if !på.isEmpty { try await server.store(flags: på.map { Flag.custom($0) }, on: self.set(uid), operation: .add) }
            if !av.isEmpty { try await server.store(flags: av.map { Flag.custom($0) }, on: self.set(uid), operation: .remove) }
        }
    }

    func archive(_ uid: UInt32, in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            let ids = self.set(uid)
            do {
                try await server.archive(messages: ids)
            } catch is UndefinedFolderError {
                // Serveren har ingen arkivmappe – lag «Archive» og flytt dit
                try? await server.createMailbox("Archive")
                try await server.store(flags: [.seen], on: ids, operation: .add)
                _ = try await server.move(messages: ids, to: "Archive")
            }
        }
    }

    /// Merket på e-post Tor selv har hentet tilbake til innboksen (kontroll 26.12.2026). Egne merker følger e-posten når den
    /// flyttes, og synes ikke i andre e-postprogrammer.
    static let hentetTilbakeMerke = "$BrevTilInnboks"

    /// Tilbake til innboksen fra arkivet. I Gmails «Alle e-poster» er arkiv bare en manglende
    /// innboks-etikett, så der kopieres e-posten til INBOX (gir etiketten tilbake); ellers flyttes den.
    func unarchive(_ uid: UInt32, in mailbox: String) async throws {
        let lower = mailbox.lowercased()
        let gmailAll = lower.contains("all mail") || lower.contains("alle e-poster") || lower.contains("all e-post")
        try await inMailbox(mailbox) { server, _ in
            // Merket følger e-posten til innboksen, så reglene på iPhone og Mac lar den ligge (se `MailStore.erHentetTilbake`).
            // Tar ikke serveren imot egne merker, huskes det bare på enheten som flyttet den.
            try? await server.store(flags: [.custom(Self.hentetTilbakeMerke)], on: self.set(uid), operation: .add)
            if gmailAll {
                _ = try await server.copy(messages: self.set(uid), to: "INBOX")
            } else {
                _ = try await server.move(messages: self.set(uid), to: "INBOX")
            }
        }
    }

    func trash(_ uid: UInt32, in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            try await server.moveToTrash(messages: self.set(uid))
        }
    }

    func move(_ uid: UInt32, to folder: String, in mailbox: String = "INBOX") async throws {
        try await inMailbox(mailbox) { server, _ in
            _ = try await server.move(messages: self.set(uid), to: folder)
        }
    }

    /// Mappene på serveren (for «Flytt til» og regler)
    func folders() async throws -> [String] {
        try await inInbox { server, _ in
            try await server.listMailboxes()
                .filter { $0.isSelectable && $0.name.uppercased() != "INBOX" }
                .map(\.name)
                .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
        }
    }

    /// Mappene Tor har laget selv: ikke Innboks, Arkiv, Sendt, Kladd, Søppelpost og Papirkurv. Hos Gmail er de etiketter, og
    /// alt i dem ligger også i «Alle e-poster»
    func egneMapper() async throws -> [String] {
        guard account.kind != .gmail else { return [] }
        if let kjent = egneKjent, Date().timeIntervalSince(kjent.hentet) < 3600 { return kjent.mapper }
        let alle = try await folders()
        var spesial: [SpecialFolder: String] = [:]
        for f in SpecialFolder.allCases { if let navn = try? await folderName(f) { spesial[f] = navn } }
        let ut = Self.egne(av: alle, spesial: spesial)
        // Uten svar om de faste mappene ville Sendt sett ut som en egen mappe i en time: spør heller på nytt neste gang
        if spesial[.sent] != nil || spesial[.trash] != nil { egneKjent = (Date(), ut) }
        return ut
    }

    static func egne(av alle: [String], spesial: [SpecialFolder: String]) -> [String] {
        let faste = Set(spesial.values)
        // «Alle mapper» er uten Søppelpost og Papirkurv, også når serveren ikke sier hvilke det er, og uten mappene inni dem
        let bort = Set(["trash", "junk", "spam", "junk e-mail", "junk email", "bulk mail", "deleted items", "deleted messages", "papirkurv",
                        "søppelpost", "søppel", "slettede elementer"].map { GmailSok.utf7($0).lowercased() })
        let borteTre = [spesial[.junk], spesial[.trash]].compactMap { $0?.lowercased() }
        return alle.filter { m in
            let lite = m.lowercased()
            guard lite != "inbox", !faste.contains(m), !borteTre.contains(where: { lite.hasPrefix($0 + "/") || lite.hasPrefix($0 + ".") }) else { return false }
            return !m.split(whereSeparator: { $0 == "/" || $0 == "." }).contains { bort.contains($0.lowercased()) }
        }
    }

    /// Kobler til på forhånd, så det første søket eller den første e-posten slipper å vente på innloggingen
    func varm() async { _ = try? await mappeStatus("INBOX") }

    /// Oppretter en mappe på serveren (IMAP CREATE). Hos Gmail blir den en etikett (Tor 12.12.2026).
    func opprettMappe(_ navn: String) async throws {
        try await inInbox { server, _ in
            _ = try await server.createMailbox(navn)
        }
    }

    // MARK: Søk

    /// Søker på serveren i én mappe. Gir de nyeste treffene (maks `limit`).
    /// `since`: bare e-post fra og med denne datoen (søket tar siste måned først, Tor 10.12.2026).
    func search(_ query: MailSearchQuery, in mailbox: String, since: Date? = nil, limit: Int = 60) async throws -> [MailItem] {
        let id = account.id
        var criteria = query.criteria
        if let since { criteria.append(.since(since)) }
        return try await inMailbox(mailbox, frist: Self.langFrist) { server, _ in
            let found: UIDSet = try await server.search(criteria: criteria)
            let newest = Array(found.toArray().suffix(limit))
            guard !newest.isEmpty else { return [] }
            let infos = try await server.fetchMessageInfosBulk(using: UIDSet(newest))
            return infos.compactMap { info -> MailItem? in
                var item = MailItem(accountID: id, info: info)
                item?.folder = mailbox
                return item
            }
        }
    }

    /// Treffteller for regelpakker (Tor 7.12.2026): hvor mange e-poster i hele kontoen passer, og datoen på den nyeste.
    /// Søker i «Alle e-poster» hos Gmail, ellers i innboks, arkiv, sendt og kladd. Henter bare én e-post (den nyeste).
    func tellTreff(_ criteria: [SearchCriteria]) async throws -> (antall: Int, siste: Date?) {
        guard !criteria.isEmpty else { return (0, nil) }
        let id = account.id
        var antall = 0
        var siste: Date?
        for mailbox in await allSearchMailboxes() {
            let (n, dato): (Int, Date?) = try await inMailbox(mailbox) { server, _ in
                let found: UIDSet = try await server.search(criteria: criteria)
                let alle = found.toArray()
                guard let nyeste = alle.last else { return (0, nil) }
                let infos = try await server.fetchMessageInfosBulk(using: UIDSet([nyeste]))
                let dato = infos.compactMap { MailItem(accountID: id, info: $0)?.date }.max()
                return (alle.count, dato)
            }
            antall += n
            if let dato, dato > (siste ?? .distantPast) { siste = dato }
        }
        return (antall, siste)
    }

    // MARK: Søk og søkeindeks (Tor 22.12.2026)
    // Søket og indeksen har hver sin MailService med egen tilkobling (MailStore.søkeTjeneste, Indeksbygger). De står
    // derfor aldri i kø bak en nedlasting, og innboksen står aldri i kø bak dem.

    private var søkNummer = 0
    private var søkPågår: Int?
    private var egneKjent: (hentet: Date, mapper: [String])?

    /// UID-ene til treffene i én mappe (vanlig IMAP SEARCH), eldste først. Avbrytes søket fordi Tor skriver videre, får
    /// kommandoen halvannet sekund på å bli ferdig; ellers kobles forbindelsen fra, så det nye søket ikke venter på det gamle.
    func søkUIDer(_ criteria: [SearchCriteria], in mailbox: String) async throws -> [UInt32] {
        søkNummer += 1
        let nr = søkNummer
        return try await withTaskCancellationHandler {
            try await inMailbox(mailbox, avbrytbar: true) { server, _ in
                self.søkPågår = nr
                defer { self.søkPågår = nil }
                let found: UIDSet = try await server.search(criteria: criteria)
                return found.toArray().map(\.value).sorted()
            }
        } onCancel: {
            Task { await self.avbrytSøk(nr) }
        }
    }

    private func avbrytSøk(_ nr: Int) async {
        guard søkPågår == nr else { return }
        try? await Task.sleep(for: .milliseconds(1500))
        guard søkPågår == nr else { return }
        await kobleFraEtterFrist()
    }

    /// Feltene Brev trenger fra hodet ut over ENVELOPE (tråder, viktig, autosvar, avmelding, falsk avsender, lesekvittering)
    private static let hodefelt = ["References", "Importance", "X-Priority", "Priority", "X-MSMail-Priority", "Auto-Submitted",
                                   "X-Autoreply", "X-Autorespond", "X-Autoreply-From", "Precedence", "X-Auto-Response-Suppress",
                                   "List-Id", "List-Unsubscribe", "List-Unsubscribe-Post", "Disposition-Notification-To",
                                   "Authentication-Results", "ARC-Authentication-Results", "X-Brev-Kladd"]

    /// Overskriftene til disse e-postene. 50 om gangen og uten hele hodet: SwiftMail gir hver kommando ti sekunder, og 200
    /// hele hoder rakk ikke fram på mobilnett – da ble HELE årsindeksen kastet, og søket hadde nesten ingenting lokalt.
    /// `levér` får hver bit med en gang, så et brudd midt i ikke koster det som alt er hentet.
    func hoder(_ uider: [UInt32], in mailbox: String, levér: (@Sendable ([MailItem]) async -> Void)? = nil) async throws -> [MailItem] {
        let id = account.id
        var ut: [MailItem] = []
        let nyesteFørst = uider.sorted(by: >)
        for start in stride(from: 0, to: nyesteFørst.count, by: 50) {
            let bit = nyesteFørst[start..<min(start + 50, nyesteFørst.count)].map { UID($0) }
            let infos = try await inMailbox(mailbox, avbrytbar: true) { server, _ in
                try await server.fetchMessageInfosBulk(using: UIDSet(bit), options: [.envelope, .internalDate, .flags, .bodyStructure],
                                                       headerFields: Self.hodefelt)
            }
            let items = infos.compactMap { info -> MailItem? in
                var item = MailItem(accountID: id, info: info)
                item?.folder = mailbox
                return item
            }
            await levér?(items)
            ut += items
        }
        return ut
    }

    /// Mappas UIDVALIDITY og høyeste mulige UID
    func mappeStatus(_ mailbox: String) async throws -> (gyldighet: UInt32, nesteUID: UInt32, antall: Int) {
        try await inMailbox(mailbox, avbrytbar: true) { _, valg in
            (valg.uidValidity.value, valg.uidNext.value, valg.messageCount)
        }
    }

    /// Hvilke e-poster som finnes mellom to UID-er, med lest og festet (ca. 50 byte per e-post)
    func flagg(in mailbox: String, fra: UInt32, til: UInt32) async throws -> [(uid: UInt32, sett: Bool, festet: Bool)] {
        let id = account.id
        let infos = try await inMailbox(mailbox, avbrytbar: true) { server, _ in
            try await server.fetchMessageInfosBulk(using: UIDSet(UID(max(1, fra))...UID(til)), options: .uidFlagsOnly)
        }
        return infos.compactMap { MailItem(accountID: id, info: $0) }.map { ($0.uid, $0.isSeen, $0.isFlagged) }
    }

    /// Bare teksten (aldri vedlegg) i flere e-poster fra samme mappe, i én omgang. Hentes ferdig valgt fra strukturen i
    /// indeksen, så det er ett svar per e-post i stedet for to. nil = e-posten har ingen tekst. Mangler den i svaret, ble den
    /// ikke hentet nå.
    func tekster(_ items: [MailItem], in mailbox: String) async throws -> [String: String?] {
        var ut: [String: String?] = [:]
        var valgt: [UInt32: (MailItem, MessagePart)] = [:]
        for item in items {
            guard let del = Self.tekstdel(item.info.parts) else { ut[item.id] = .some(nil); continue }
            valgt[item.uid] = (item, del)
        }
        guard !valgt.isEmpty else { return ut }
        let deler = valgt.map { (uid: UID($0.key), section: $0.value.1.section) }
        let svar = try await inMailbox(mailbox, avbrytbar: true) { server, _ in try await server.fetchPartsPipelined(parts: deler) }
        for (uid, treff) in svar {
            guard let (item, valgtDel) = valgt[uid.value], let data = treff.first?.data else { continue }
            var del = valgtDel
            del.data = data.decoded(for: valgtDel)
            let m = Message(header: item.info, parts: [del])
            ut[item.id] = .some(m.textBody ?? m.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) })
        }
        return ut
    }

    /// Ren tekst først, ellers HTML. Deler over 600 kB hoppes over (det er bilder og sporing, ikke tekst).
    static func tekstdel(_ deler: [MessagePart]) -> MessagePart? {
        let tekst = deler.filter { d in
            d.disposition?.lowercased().hasPrefix("attachment") != true && (d.filename ?? "").isEmpty && (d.size ?? 0) < 600_000
        }
        return tekst.first { $0.contentType.lowercased().hasPrefix("text/plain") && $0.size != 0 }
            ?? tekst.first { $0.contentType.lowercased().hasPrefix("text/html") }
    }

    /// E-poster i en samtale som ikke er lastet, f.eks. fordi de er arkivert (Tor 9.12.2026: «Sv:» sto
    /// øverst fordi e-posten den svarte på lå i arkivet). Søker på Message-ID-ene svarene viser til, og på
    /// e-poster som viser til samme første e-post (References), i «Alle e-poster» hos Gmail, ellers i
    /// innboks, sendt, arkiv og kladd. Bare overskriftene hentes, maks 40 per mappe.
    func finnISamtale(messageIDs: [String], rot: String?) async -> [MailItem] {
        var kriterier: [SearchCriteria] = messageIDs.prefix(20).map { .header("Message-ID", $0) }
        if let rot, !rot.isEmpty { kriterier.append(.header("References", rot)) }
        guard var samlet = kriterier.first else { return [] }
        for k in kriterier.dropFirst() { samlet = .or(samlet, k) }
        let id = account.id
        var ut: [MailItem] = []
        for mailbox in await allSearchMailboxes() {
            let funnet: [MailItem]? = try? await inMailbox(mailbox) { server, _ in
                let uids: UIDSet = try await server.search(criteria: [samlet])
                let nyeste = Array(uids.toArray().suffix(40))
                guard !nyeste.isEmpty else { return [] }
                let infos = try await server.fetchMessageInfosBulk(using: UIDSet(nyeste))
                return infos.compactMap { info -> MailItem? in
                    var item = MailItem(accountID: id, info: info)
                    item?.folder = mailbox
                    return item
                }
            }
            ut += funnet ?? []
        }
        return ut
    }

    /// Treff fra e-postkopien på Visning som ikke er i indeksen på enheten: finner e-postene på serveren, 20 om gangen, så de
    /// kan vises og åpnes som alle andre. Det som ikke ligger i de vanlige mappene, letes det etter i mappa kopien fant det i
    /// (ikke Søppelpost og Papirkurv, som i resten av søket).
    func finnTreff(_ treff: [EksterntTreff]) async -> [MailItem] {
        var ut: [MailItem] = [], igjen = treff
        func hentFra(_ mappe: String, etter: [EksterntTreff]) async {
            for start in stride(from: 0, to: etter.count, by: 20) {
                let kriterier = etter[start..<min(start + 20, etter.count)].map { SearchCriteria.header("Message-ID", $0.messageID) }
                guard !Task.isCancelled, let første = kriterier.first else { return }
                let samlet = kriterier.dropFirst().reduce(første) { .or($0, $1) }
                guard let uider = try? await søkUIDer([samlet], in: mappe), !uider.isEmpty else { continue }
                ut += (try? await hoder(uider, in: mappe)) ?? []
            }
        }
        let vanlige = await allSearchMailboxes()
        for mappe in vanlige where !igjen.isEmpty {
            await hentFra(mappe, etter: igjen)
            igjen = EksterntTreff.mangler(igjen, funnet: ut)
        }
        guard !igjen.isEmpty, !Task.isCancelled, account.kind != .gmail, igjen.contains(where: { !$0.mapper.isEmpty }) else { return ut }
        var utenom = Set(vanlige)
        for f in [SpecialFolder.junk, .trash] { if let navn = try? await folderName(f) { utenom.insert(navn) } }
        for mappe in (try? await folders()) ?? [] where !utenom.contains(mappe) {
            // Serveren skriver æøå kodet, kopien skriver dem rett ut
            let her = igjen.filter { $0.mapper.contains { GmailSok.utf7($0) == GmailSok.utf7(mappe) } }
            if !her.isEmpty { await hentFra(mappe, etter: her) }
        }
        return ut
    }

    /// Mappene et søk i «alle mapper» går gjennom (Gmail: «Alle e-poster» dekker alt)
    func allSearchMailboxes() async -> [String] {
        if account.kind == .gmail, let all = try? await folderName(.archive) { return [all] }
        var names = ["INBOX"]
        for folder in [SpecialFolder.sent, .archive, .drafts] {
            if let name = try? await folderName(folder), !names.contains(name) { names.append(name) }
        }
        return names
    }

    // MARK: Kladd

    /// Lagrer en kladd i Kladd-mappen. Returnerer ingenting; gammel kladd slettes av den som kaller.
    func saveDraft(_ email: Email) async throws {
        let name = try await folderName(.drafts)
        // SwiftMail skriver ikke Bcc-linja (riktig ved sending). I en kladd må den med, ellers mister kladden
        // blindkopien når den åpnes fra Kladd (gk-brev-30, 13.12.2026)
        var email = email
        if !email.bccRecipients.isEmpty,
           email.additionalHeaders?.keys.contains(where: { $0.caseInsensitiveCompare("Bcc") == .orderedSame }) != true {
            var headers = email.additionalHeaders ?? [:]
            headers["Bcc"] = email.bccRecipients.map(\.address).joined(separator: ", ")
            email.additionalHeaders = headers
        }
        do {
            try await inMailbox(name, gjentaEtterStart: false, frist: Self.frist(for: email)) { server, _ in
                _ = try await server.append(email: email, to: name, flags: [.draft, .seen])
            }
        } catch {
            // Nytt forsøk bare når vi kan se at kladden ikke kom fram (uten Message-ID: kladden ligger lokalt og prøves senere)
            guard let mid = Self.messageID(email), let finnes = try? await mappeHar(messageID: mid, i: name) else { throw error }
            if finnes { return }   // kladden kom fram selv om svaret ble borte (feiljakt 13.12.2026)
            try await inMailbox(name, gjentaEtterStart: false, frist: Self.frist(for: email)) { server, _ in
                _ = try await server.append(email: email, to: name, flags: [.draft, .seen])
            }
        }
    }

    /// Kladd som synkes mens du skriver (Tor 21.12.2026: «Kladd på iPhone og Mac må synkes UMIDDELBART»).
    /// Hver kladd har en fast nøkkel i X-Brev-Kladd. Den nye lagres først, så slettes de gamle med samme nøkkel –
    /// slik blir det aldri et øyeblikk uten kladd på serveren, og aldri mer enn én igjen etterpå.
    static let liveKladdFelt = "X-Brev-Kladd"

    /// Revisjonen av live-kladden: hver lagring får sin egen, så en enhet kan se om det er dens egen utgave som
    /// ligger på serveren, eller om en annen enhet har tatt over (fe-brev-04)
    static let liveRevFelt = "X-Brev-Kladd-Rev"

    /// Ligger det en live-kladd med nøkkelen i Kladd, og er det utgaven med denne revisjonen?
    func liveKladdStatus(nøkkel: String, rev: String) async throws -> (finnes: Bool, egen: Bool) {
        let name = try await folderName(.drafts)
        return try await inMailbox(name) { server, _ in
            let alle: UIDSet = try await server.search(criteria: [.header(Self.liveKladdFelt, nøkkel)])
            let egne: UIDSet = try await server.search(criteria: [.header(Self.liveRevFelt, rev)])
            return (!alle.toArray().isEmpty, !egne.toArray().isEmpty)
        }
    }

    func erstattLiveKladd(_ email: Email, nøkkel: String, rev: String? = nil) async throws {
        let name = try await folderName(.drafts)
        let gamle: UIDSet = try await inMailbox(name) { server, _ in
            try await server.search(criteria: [.header(Self.liveKladdFelt, nøkkel)])
        }
        var email = email
        var headers = email.additionalHeaders ?? [:]
        headers[Self.liveKladdFelt] = nøkkel
        if let rev { headers[Self.liveRevFelt] = rev }
        email.additionalHeaders = headers
        try await saveDraft(email)
        guard !gamle.toArray().isEmpty else { return }
        try await inMailbox(name) { server, _ in
            try await server.store(flags: [.deleted], on: gamle, operation: .add)
            try await server.expunge(messages: gamle)
        }
    }

    /// Sletter kladdene som ble synket mens du skrev (sendt, lagret for godt eller forkastet)
    func slettLiveKladd(nøkkel: String) async throws {
        let name = try await folderName(.drafts)
        try await inMailbox(name) { server, _ in
            let funnet: UIDSet = try await server.search(criteria: [.header(Self.liveKladdFelt, nøkkel)])
            guard !funnet.toArray().isEmpty else { return }
            try await server.store(flags: [.deleted], on: funnet, operation: .add)
            try await server.expunge(messages: funnet)
        }
    }

    static func messageID(_ email: Email) -> String? {
        email.additionalHeaders?.first(where: { $0.key.caseInsensitiveCompare("Message-ID") == .orderedSame })?.value
    }

    /// Ligger en e-post med denne Message-ID-en i mappa?
    func mappeHar(messageID: String, i mappe: String) async throws -> Bool {
        try await inMailbox(mappe) { server, _ in
            let found: UIDSet = try await server.search(criteria: [.header("Message-ID", messageID)])
            return !found.toArray().isEmpty
        }
    }

    /// Sletter en kladd helt (kladder skal ikke i papirkurven)
    func deleteDraft(_ uid: UInt32, in mailbox: String) async throws {
        try await inMailbox(mailbox) { server, _ in
            let ids = self.set(uid)
            try await server.store(flags: [.deleted], on: ids, operation: .add)
            try await server.expunge(messages: ids)
        }
    }

    // MARK: Sende

    func send(_ email: Email) async throws {
        try await deliver(email)
        if !account.serverSavesSent { try? await saveSentCopy(email) }
    }

    /// Sender e-posten med SMTP (uten kopi i Sendt)
    func deliver(_ email: Email) async throws {
        try await sender.send(email)
    }

    /// Sender en ferdig bygget e-post (reaksjoner, Tor 6.12.2026) og legger en kopi i Sendt der serveren ikke gjør det selv
    func sendRaw(_ rå: String, fra avsender: EmailAddress, til mottakere: [EmailAddress], kopiISendt: Bool = true) async throws {
        try await sender.sendRaw(Data(rå.utf8), fra: avsender, til: mottakere)
        if kopiISendt, !account.serverSavesSent, let sent = try? await folderName(.sent) {
            _ = try? await inInbox { server, _ in
                try await server.append(rawMessage: rå, to: sent, flags: [.seen], internalDate: nil)
            }
        }
    }

    /// Legger en kopi i Sendt, så den vises der i andre e-postprogrammer også (Gmail gjør det selv)
    func saveSentCopy(_ email: Email) async throws {
        if let mid = email.additionalHeaders?.first(where: { $0.key.caseInsensitiveCompare("Message-ID") == .orderedSame })?.value,
           (try? await sentContains(messageID: mid)) == true { return }
        let sent = try await folderName(.sent)
        do {
            try await inMailbox("INBOX", gjentaEtterStart: false, frist: Self.frist(for: email)) { server, _ in
                _ = try await server.append(email: email, to: sent, flags: [.seen])
            }
        } catch {
            guard let mid = Self.messageID(email), let finnes = try? await mappeHar(messageID: mid, i: sent) else { throw error }
            if finnes { return }   // kopien kom fram selv om svaret ble borte (feiljakt 13.12.2026)
            try await inMailbox("INBOX", gjentaEtterStart: false, frist: Self.frist(for: email)) { server, _ in
                _ = try await server.append(email: email, to: sent, flags: [.seen])
            }
        }
    }

    /// E-poster i innboksen med en av disse Message-ID-ene (kopien til deg selv, se EgenKopi)
    func inboxUIDs(messageIDs: [String]) async throws -> [UInt32] {
        guard var criteria = messageIDs.first.map({ SearchCriteria.header("Message-ID", $0) }) else { return [] }
        for mid in messageIDs.dropFirst() { criteria = .or(criteria, .header("Message-ID", mid)) }
        return try await inInbox { server, _ in
            let found: UIDSet = try await server.search(criteria: [criteria])
            return found.toArray().map(\.value)
        }
    }

    /// Hvilke av disse Message-ID-ene finnes i mappen? Spør 20 om gangen og leser svarenes Message-ID.
    func messageIDs(present mids: [String], in mailbox: String) async throws -> Set<String> {
        var found: Set<String> = []
        var start = 0
        while start < mids.count {
            let part = Array(mids[start..<min(start + 20, mids.count)])
            start += 20
            var criteria = SearchCriteria.header("Message-ID", part[0])
            for mid in part.dropFirst() { criteria = .or(criteria, .header("Message-ID", mid)) }
            let ids: [String] = try await inMailbox(mailbox) { server, _ in
                let uids: UIDSet = try await server.search(criteria: [criteria])
                guard !uids.isEmpty else { return [] }
                return try await server.fetchMessageInfosBulk(using: uids).compactMap { $0.messageId?.description }
            }
            found.formUnion(ids)
        }
        return found
    }

    /// Arkiverer flere e-poster på én gang (én IMAP-kommando for hele bunken)
    func archive(uids: [UInt32], in mailbox: String = "INBOX") async throws {
        guard !uids.isEmpty else { return }
        try await inMailbox(mailbox) { server, _ in
            let ids = UIDSet(uids.map { UID($0) })
            do {
                try await server.archive(messages: ids)
            } catch is UndefinedFolderError {
                try? await server.createMailbox("Archive")
                try await server.store(flags: [.seen], on: ids, operation: .add)
                _ = try await server.move(messages: ids, to: "Archive")
            }
        }
    }

    /// Sletter flere e-poster på én gang (regler, Tor 2.12.2026)
    func trash(uids: [UInt32], in mailbox: String = "INBOX") async throws {
        guard !uids.isEmpty else { return }
        try await inMailbox(mailbox) { server, _ in
            try await server.moveToTrash(messages: UIDSet(uids.map { UID($0) }))
        }
    }

    /// Flytter flere e-poster på én gang
    func move(uids: [UInt32], to folder: String, in mailbox: String = "INBOX") async throws {
        guard !uids.isEmpty else { return }
        try await inMailbox(mailbox) { server, _ in
            _ = try await server.move(messages: UIDSet(uids.map { UID($0) }), to: folder)
        }
    }

    /// Merker flere e-poster som lest/ulest på én gang
    func setSeen(uids: [UInt32], _ seen: Bool, in mailbox: String = "INBOX") async throws {
        guard !uids.isEmpty else { return }
        try await inMailbox(mailbox) { server, _ in
            try await server.store(flags: [.seen], on: UIDSet(uids.map { UID($0) }), operation: seen ? .add : .remove)
        }
    }

    /// Ligger en e-post med denne Message-ID-en i Sendt? Brukes før et nytt sendeforsøk.
    func sentContains(messageID: String) async throws -> Bool {
        let sent = try await folderName(.sent)
        return try await inMailbox(sent) { server, _ in
            let found: UIDSet = try await server.search(criteria: [.header("Message-ID", messageID)])
            return !found.toArray().isEmpty
        }
    }
}
