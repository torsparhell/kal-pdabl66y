import Foundation
import CryptoKit
import SwiftMail

/// Kladder som lagres på telefonen mens du skriver (hvert par sekunder), så ingenting går tapt
/// om appen lukkes, telefonen går tom for strøm eller du er uten nett (fra 0.24).
/// - Drepes appen mens skrivevinduet er åpent, åpnes kladden igjen neste gang Brev starter.
/// - «Lagre kladd» uten nett: kladden blir liggende her og lagres i Kladd på serveren når nettet er tilbake.
struct LocalDraft: Codable, Identifiable, Sendable {
    var id: UUID
    var accountID: UUID?
    var to: String
    var cc: String
    var bcc: String?
    var subject: String
    var body: String
    var inReplyTo: String?
    var references: [String]
    var draft: MailItem?
    var draftRef: DraftRef?
    /// Teksten slik den var i Kladd på serveren (se ComposeContext.kladdTekst)
    var kladdTekst: String?
    var insertedSignature: String?
    var updated: Date
    /// Skal lagres i Kladd på serveren når nettet er tilbake
    var saveToServer: Bool?
    var sitatHode: String?
    var sitat: String?
    var sitatHTML: String?
    /// Vedlegg og bilder i teksten (Tor 6.12.2026: kladder skal ta vare på bildene). Selve filene ligger
    /// i mappa KladdFiler, her står bare navn og type.
    var filer: [KladdFil]?
    var rik: Bool?
    /// Videresending: originalens HTML og bildene i den (Tor 7.12.2026)
    var videresendtHode: String?
    var videresendtTekst: String?
    var videresendtHTML: String?
    var videresendFiler: [KladdFil]?
    /// Valgene i skrivevinduet (feiljakt 7.12.2026: de forsvant når kladden kom tilbake)
    var viktig: Bool?
    var lesekvittering: Bool?
    var completeTaskID: String?
    var utkastGjoremal: UtkastGjoremal?
    var followUp: Date?
    var archiveAfterSend: Bool?
    /// Lagt til side (minimert eller dratt ned), ikke åpent skrivevindu. Slike kladder kommer tilbake som
    /// knapp i søylen ved oppstart, ikke som åpent skrivevindu (Tor 13.12.2026). Autolagringen mens
    /// skrivevinduet står åpent lager kladden uten merket.
    var minimert: Bool?
    /// Se ComposeContext (fe-brev-04 og fe-brev-05): følger med når utkastet legges til side og appen startes på nytt
    var claudeRad: UUID?
    var liveRev: String?
    var liveSignatur: String?
    var apnetInnhold: String?

    init(_ c: ComposeContext) {
        id = c.draftKey
        accountID = c.accountID
        to = c.to; cc = c.cc; bcc = c.bcc; subject = c.subject; body = c.body
        inReplyTo = c.inReplyTo?.description
        references = c.references.map(\.description)
        draft = c.draft
        draftRef = c.draftRef
        kladdTekst = c.kladdTekst
        claudeRad = c.claudeRad; liveRev = c.liveRev; liveSignatur = c.liveSignatur; apnetInnhold = c.apnetInnhold
        insertedSignature = c.insertedSignature
        sitatHode = c.sitatHode; sitat = c.sitat; sitatHTML = c.sitatHTML
        rik = c.richText ? true : nil
        let alle = c.attachments + (c.richText ? c.innlimteBilder : [])
        filer = alle.isEmpty ? nil : alle.map { KladdFil($0, kladd: c.draftKey) }
        videresendtHode = c.videresendtHode; videresendtTekst = c.videresendtTekst; videresendtHTML = c.videresendtHTML
        videresendFiler = c.videresendtBilder.isEmpty ? nil : c.videresendtBilder.map { KladdFil($0, kladd: c.draftKey) }
        viktig = c.viktig ? true : nil
        lesekvittering = c.lesekvittering ? true : nil
        completeTaskID = c.completeTaskID
        utkastGjoremal = c.utkastGjoremal
        followUp = c.followUp
        archiveAfterSend = c.archiveAfterSend ? true : nil
        KladdFil.rydd(kladd: c.draftKey, behold: Set(((filer ?? []) + (videresendFiler ?? [])).map(\.fil)))
        updated = Date()
    }

    var context: ComposeContext {
        var c = ComposeContext(accountID: accountID)
        c.draftKey = id
        c.to = to; c.cc = cc; c.bcc = bcc ?? ""; c.subject = subject; c.body = body
        c.inReplyTo = inReplyTo.flatMap { MessageID($0) }
        c.references = references.compactMap { MessageID($0) }
        c.draft = draft
        c.draftRef = draftRef
        c.kladdTekst = kladdTekst
        c.insertedSignature = insertedSignature
        c.sitatHode = sitatHode; c.sitat = sitat; c.sitatHTML = sitatHTML
        c.accountResolved = true
        c.richText = rik == true
        for f in filer ?? [] {
            guard let a = f.vedlegg else { continue }
            if a.isInline { c.innlimteBilder.append(a) } else { c.attachments.append(a) }
        }
        c.videresendtHode = videresendtHode; c.videresendtTekst = videresendtTekst; c.videresendtHTML = videresendtHTML
        c.videresendtBilder = (videresendFiler ?? []).compactMap(\.vedlegg)
        c.viktig = viktig == true
        c.lesekvittering = lesekvittering == true
        c.completeTaskID = completeTaskID
        c.utkastGjoremal = utkastGjoremal
        c.followUp = followUp
        c.archiveAfterSend = archiveAfterSend == true
        c.claudeRad = claudeRad; c.liveRev = liveRev; c.liveSignatur = liveSignatur; c.apnetInnhold = apnetInnhold
        return c
    }

    /// Samme oppbygging som skrivevinduet
    func email(from account: Account) -> Email {
        let split: (String) -> [String] = { text in
            // Uten «<>» rundt adressen (feiljakt 7.12.2026), som ComposeView.addresses
            text.split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }.filter { $0.contains("@") }
        }
        var email = Email(
            sender: EmailAddress(name: account.displayName.isEmpty ? nil : account.displayName, address: account.email),
            recipients: split(to).map { EmailAddress(address: $0) },
            ccRecipients: split(cc).map { EmailAddress(address: $0) },
            bccRecipients: split(bcc ?? "").map { EmailAddress(address: $0) },
            subject: subject,
            textBody: context.fulltekst,
            htmlBody: context.epostHTML,
            attachments: { let alle = context.alleVedlegg + context.videresendVedlegg; return alle.isEmpty ? nil : alle }()
        )
        var headers: [String: String] = [:]
        if let inReplyTo { headers["In-Reply-To"] = inReplyTo }
        if !references.isEmpty { headers["References"] = references.joined(separator: " ") }
        if viktig == true { headers.merge(Viktighet.felt) { a, _ in a } }
        if lesekvittering == true { headers[Lesekvittering.header] = "<\(account.email)>" }
        if !headers.isEmpty { email.additionalHeaders = headers }
        return email
    }
}

enum LocalDrafts {
    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("brev-kladder-lokal.json")
    }

    /// All lesing og skriving av kladdefila går gjennom én kø, i rekkefølge. Da kan autolagringen gå i
    /// bakgrunnen uten at en eldre utgave skriver over en nyere, eller en sendt kladd kommer tilbake
    /// (gj-b07-07, 12.12.2026).
    private static let ko = DispatchQueue(label: "no.sparhell.brev.kladder", qos: .utility)

    static func all() -> [LocalDraft] { ko.sync { lesAlle() } }

    /// Som `all()`, men den som spør (hovedtråden) venter ikke på disken
    static func hentAlle() async -> [LocalDraft] {
        await withCheckedContinuation { c in ko.async { c.resume(returning: lesAlle()) } }
    }

    private static func lesAlle() -> [LocalDraft] {
        let url = fileURL
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try JSONDecoder().decode([LocalDraft].self, from: data)
        } catch {
            // Uleselig fil: flytt den til side før den kan skrives over med bare én kladd (feiljakt b07-06).
            // De kladdene som fortsatt kan leses hver for seg, beholdes.
            let reserve = url.appendingPathExtension("bak")
            if !FileManager.default.fileExists(atPath: reserve.path) {
                try? FileManager.default.moveItem(at: url, to: reserve)
            }
            let enkeltvis = (try? JSONSerialization.jsonObject(with: data) as? [Any]) ?? []
            return enkeltvis.compactMap { post in
                guard let bit = try? JSONSerialization.data(withJSONObject: post) else { return nil }
                return try? JSONDecoder().decode(LocalDraft.self, from: bit)
            }
        }
    }

    @discardableResult
    private static func write(_ list: [LocalDraft]) -> Bool {
        do {
            let data = try JSONEncoder().encode(list)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            return true
        } catch {
            // Full disk o.l.: beskjed i feilbanneret, ikke stille (gk-brev-1-19)
            NotificationCenter.default.post(name: .brevLagringFeilet,
                                            object: "Kladden ble ikke lagret på enheten: " + error.localizedDescription)
            return false
        }
    }

    /// Svarer false når kladden ikke kunne skrives (for eksempel full disk)
    @discardableResult
    static func save(_ d: LocalDraft) -> Bool { ko.sync { lagre(d) } }

    private static func lagre(_ d: LocalDraft) -> Bool {
        var list = lesAlle().filter { $0.id != d.id }
        list.append(d)
        return write(list)
    }

    /// Autolagringen mens du skriver (gj-b07-07, 12.12.2026): kladden bygges og skrives i bakgrunnen, så
    /// kontrollsummen av vedleggene og skrivingen av fila ikke får skrivevinduet til å hakke. Vedleggsfilene
    /// skrives bare når de er nye (navnet har innholdets kontrollsum). Svaret kommer på hovedtråden.
    /// Også når skrivevinduet minimeres, dras ned eller forlates (yt-brev-10/26): køen er seriell, og alt som
    /// leser eller endrer kladdene går gjennom den samme køen, så den som leser etterpå alltid får med denne
    /// lagringen – kladden kan ikke bli borte selv om skrivingen skjer litt senere.
    static func lagreIBakgrunnen(_ c: ComposeContext, minimert: Bool = false, svar: (@MainActor (Bool) -> Void)? = nil) {
        ko.async {
            var d = LocalDraft(c)
            if minimert { d.minimert = true }
            let ok = lagre(d)
            guard let svar else { return }
            Task { @MainActor in svar(ok) }
        }
    }

    /// Venter til alt som er lagt i køen er skrevet (før Brev avsluttes)
    static func ventTilSkrevet() { ko.sync {} }

    /// Kladd som ikke lenger står åpen: med egen tekst legges den i Kladd på serveren (via køen),
    /// ellers fjernes den (Tor 7.12.2026 – gamle tomme svar sto åpne ved hver oppstart på Mac)
    @MainActor
    @discardableResult
    static func tilKladdEllerFjern(_ id: UUID, mail: MailStore, send: Bool = true) -> Bool {
        guard var d = all().first(where: { $0.id == id }), d.saveToServer != true else { return false }
        if d.harEgenTekst {
            d.saveToServer = true
            save(d)
            if send { Task { await mail.flushOutbox() } }
            return true
        }
        remove(id)
        return false
    }

    static func remove(_ id: UUID) {
        ko.sync {
            KladdFil.rydd(kladd: id, behold: [])
            let list = lesAlle()
            guard list.contains(where: { $0.id == id }) else { return }
            _ = write(list.filter { $0.id != id })
        }
    }

    /// Fjerner kladden bare hvis den ikke er skrevet videre på. Sjekken og fjerningen er ett steg i køen: hver for seg kunne en
    /// autolagring komme imellom og bli slettet (kontroll 25.12.2026). Svarer false når den er endret eller borte.
    static func fjern(_ id: UUID, hvisUendretSiden: Date) async -> Bool {
        await withCheckedContinuation { c in
            ko.async {
                let list = lesAlle()
                guard list.first(where: { $0.id == id })?.updated == hvisUendretSiden else { c.resume(returning: false); return }
                KladdFil.rydd(kladd: id, behold: [])
                _ = write(list.filter { $0.id != id })
                c.resume(returning: true)
            }
        }
    }

    static func markForServer(_ id: UUID) {
        ko.sync {
            var list = lesAlle()
            guard let i = list.firstIndex(where: { $0.id == id }) else { return }
            list[i].saveToServer = true
            _ = write(list)
        }
    }
}

/// Et vedlegg eller bilde i en kladd på telefonen. Fila skrives bare én gang (navnet har innholdets
/// kontrollsum), så kladden kan lagres hvert par sekunder uten å skrive store bilder på nytt.
struct KladdFil: Codable, Sendable {
    var filnavn: String
    var type: String
    var cid: String?
    var inni: Bool
    var fil: String

    static var mappe: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("KladdFiler", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    init(_ a: Attachment, kladd: UUID) {
        filnavn = a.filename; type = a.mimeType; cid = a.contentID; inni = a.isInline
        fil = "\(kladd.uuidString)-\(SHA256.hash(data: a.data).prefix(12).map { String(format: "%02x", $0) }.joined())"
        let url = Self.mappe.appendingPathComponent(fil)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? a.data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    var vedlegg: Attachment? {
        guard let data = try? Data(contentsOf: Self.mappe.appendingPathComponent(fil)) else { return nil }
        return Attachment(filename: filnavn, mimeType: type, data: data, contentID: cid, isInline: inni)
    }

    /// Sletter filer for kladden som ikke lenger er i bruk (fjernet vedlegg, sendt eller slettet kladd)
    static func rydd(kladd: UUID, behold: Set<String>) {
        let prefiks = kladd.uuidString + "-"
        guard let navn = try? FileManager.default.contentsOfDirectory(atPath: mappe.path) else { return }
        for n in navn where n.hasPrefix(prefiks) && !behold.contains(n) {
            try? FileManager.default.removeItem(at: mappe.appendingPathComponent(n))
        }
    }
}

extension LocalDraft {
    /// Har kladden noe du selv har skrevet (ikke bare signaturen), eller vedlegg?
    /// Har du skrevet noe selv? Mottaker og emne i en ny e-post teller også (før ble en ny e-post med bare
    /// mottaker og emne fjernet), mens det Brev fyller ut i svar og videresendinger ikke teller (gj-26)
    var harEgenTekst: Bool {
        var egen = body.replacingOccurrences(of: insertedSignature ?? "", with: "")
        let erVideresending = videresendtTekst != nil
        if let v = videresendtTekst { egen = egen.replacingOccurrences(of: v, with: "") }
        if !egen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        // Vedlegg du har lagt ved (i en videresending følger originalens vedlegg med av seg selv)
        if !erVideresending, !(filer ?? []).isEmpty { return true }
        let mottakere = (to + cc + (bcc ?? "")).trimmingCharacters(in: .whitespacesAndNewlines)
        // Svar: mottaker og emne er fylt ut av Brev og teller ikke
        let erSvar = inReplyTo != nil || !references.isEmpty || sitat != nil
        if erSvar { return false }
        // Videresending: emnet er fylt ut, men mottakeren har du skrevet selv
        if erVideresending { return !mottakere.isEmpty }
        // Ny e-post: mottaker eller emne er noe du har skrevet
        return !mottakere.isEmpty || !subject.trimmingCharacters(in: .whitespaces).isEmpty
    }
}
