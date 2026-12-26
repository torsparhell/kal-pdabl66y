import Foundation
import CryptoKit
import os
import SwiftMail

/// Hele e-poster lagret på telefonen, så de kan leses og besvares uten nett.
/// Ligger i Application Support (slettes ikke av iOS), utenfor iCloud-sikkerhetskopi.
/// Vedleggene ligger som egne filer ved siden av e-posten (`<hash>-<n>.bin`), ikke inne i JSON-en,
/// så store PDF-er ikke må leses inn på nytt hver gang lista lagres (fra 0.24).
/// E-poster som ikke er åpnet på 60 dager slettes fra telefonen. E-poster der du har åpnet et vedlegg,
/// beholdes i ett år etter at du sist åpnet dem (merket med `<hash>.behold`). De nyeste 1000 per konto
/// berøres én gang i døgnet av `lagreNyesteEposter`, så de blir liggende (Tor 21.12.2026).
/// Peker fra Message-ID (`<hash>.peker`): e-posten finnes igjen når den er flyttet (arkivert fra innboksen
/// får ny mappe og UID, og dermed ny id).
enum BodyDisk {
    private static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var dir = base.appendingPathComponent("brev-eposter", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }()

    private static func hash(_ id: String) -> String {
        SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private static func url(_ id: String) -> URL { folder.appendingPathComponent(hash(id) + ".json") }
    private static func partURL(_ id: String, _ n: Int) -> URL { folder.appendingPathComponent(hash(id) + "-\(n).bin") }
    private static func keepURL(_ id: String) -> URL { folder.appendingPathComponent(hash(id) + ".behold") }
    private static func pekerURL(_ mid: String) -> URL { folder.appendingPathComponent(hash("m:" + mid) + ".peker") }

    static func has(_ id: String) -> Bool { FileManager.default.fileExists(atPath: url(id).path) }

    /// Message-ID-en til e-posten, eller nil
    static func mid(_ item: MailItem) -> String? {
        guard let m = item.info.messageId?.description, !m.isEmpty else { return nil }
        return m
    }

    /// Husker hvilken id e-posten ble lagret under, så den finnes igjen på Message-ID
    static func lagrePeker(_ item: MailItem) {
        guard !item.erKladd, let mid = mid(item) else { return }
        try? Data(item.id.utf8).write(to: pekerURL(mid), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Id-en e-posten er lagret under (samme e-post i en annen mappe), når den fortsatt ligger på telefonen
    /// Aldri for kladder: en kladd som er redigert et annet sted, kan beholde Message-ID-en og få ny UID. Da ble den gamle
    /// teksten vist, og lagret over den nye (kontroll 22.12.2026)
    static func lagretId(_ item: MailItem) -> String? {
        if has(item.id) {
            flyttet.withLock { $0[item.id] = nil }
            return item.id
        }
        guard !item.erKladd, let mid = mid(item), let data = try? Data(contentsOf: pekerURL(mid)),
              let id = String(data: data, encoding: .utf8), has(id) else { return nil }
        flyttet.withLock { $0[item.id] = id }
        return id
    }

    /// Arkivert eller flyttet e-post får ny id, men filene ligger under den gamle. Bildene og den ferdige siden finnes
    /// igjen her, så e-posten åpnes ferdig også etter at den er arkivert (Tor 23.12.2026)
    private static let flyttet = OSAllocatedUnfairLock<[String: String]>(initialState: [:])
    private static func filId(_ id: String) -> String { flyttet.withLock { $0[id] } ?? id }

    /// «Fortsatt aktuell»: utsetter ryddingen (60 dager) uten å lese fila
    static func berør(_ id: String) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url(id).path)
    }

    static func load(_ id: String) -> Message? {
        guard let data = try? Data(contentsOf: url(id)),
              let stored = try? JSONDecoder().decode(Message.self, from: data) else { return nil }
        // «Sist åpnet» = endringsdatoen, så det du leser ikke ryddes bort
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: url(id).path)
        var parts = stored.parts
        for i in parts.indices where parts[i].data == nil {
            if let bin = try? Data(contentsOf: partURL(id, i), options: .mappedIfSafe) { parts[i].data = bin }
        }
        return Message(header: stored.header, parts: parts)
    }

    static func save(_ message: Message, id: String) {
        let target = url(id)
        Task.detached(priority: .utility) {
            var parts = message.parts
            for i in parts.indices {
                guard let d = parts[i].data, d.count > 32_000 else { continue }
                if (try? d.write(to: partURL(id, i), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil {
                    parts[i].data = nil
                }
            }
            if let data = try? JSONEncoder().encode(Message(header: message.header, parts: parts)) {
                try? data.write(to: target, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }

    // MARK: E-posten med bildene lagret inni (Tor 1.12.2026: «den bør aldri se sånn ut»)
    private static func htmlURL(_ id: String) -> URL { folder.appendingPathComponent(hash(filId(id)) + "-bilder.html") }

    /// HTML-en med bildene lagt inn (data:), så e-posten ser riktig ut uten dekning
    static func inlinedHTML(_ id: String) -> String? {
        try? String(contentsOf: htmlURL(id), encoding: .utf8)
    }

    static func hasInlinedHTML(_ id: String) -> Bool { FileManager.default.fileExists(atPath: htmlURL(id).path) }

    static func saveInlinedHTML(_ html: String, id: String) {
        try? Data(html.utf8).write(to: htmlURL(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: E-posten ferdig satt opp til leseren (Tor 23.12.2026, se Ferdigstiller)
    // Første linje er en merkelapp: versjon|størrelsen på HTML-en|størrelsen på det under|har historikk. Stemmer den
    // ikke med det leseren skal vise, brukes fila ikke. Tom etter merkelappen = kan ikke klargjøres (vises som før).
    private static func ferdigURL(_ id: String, _ skjul: Bool) -> URL {
        folder.appendingPathComponent(hash(filId(id)) + (skjul ? "-ferdig-s.html" : "-ferdig-v.html"))
    }

    static func lagreFerdig(_ html: String, id: String, skjul: Bool, versjon: String, bytes: Int, slutt: Int, historikk: Bool,
                            høyde: Double = 0, bredde: Double = 0) {
        let merke = "<!--brev \(versjon)|\(bytes)|\(slutt)|\(historikk ? 1 : 0)-->\n"
        let tekst = merke + (html.isEmpty ? "" : "<!--h \(høyde)|\(bredde)-->\n<!doctype html>" + html)
        try? Data(tekst.utf8).write(to: ferdigURL(id, skjul), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Den ferdige siden, eller nil når den ikke finnes eller ikke gjelder det som skal vises
    static func lesFerdig(_ id: String, skjul: Bool, versjon: String, bytes: Int, slutt: Int, mørk: Bool) -> Data? {
        func les(_ s: Bool, _ historikk: [Int]) -> Data? {
            guard let data = try? Data(contentsOf: ferdigURL(id, s), options: .mappedIfSafe) else { return nil }
            for h in historikk {
                let merke = Data("<!--brev \(versjon)|\(bytes)|\(slutt)|\(h)-->\n".utf8)
                if data.starts(with: merke) { return data.count > merke.count ? data : nil }
            }
            return nil
        }
        // Uten historikk er det ingenting å skjule: da er det bare én utgave
        guard var side = skjul ? (les(true, [1]) ?? les(false, [0])) : les(false, [0, 1]) else { return nil }
        if mørk {
            let start = side.startIndex..<min(side.endIndex, side.startIndex + 300)
            guard let r = side.range(of: Data("<html class=\"\"".utf8), in: start) else { return nil }
            side.replaceSubrange(r, with: Data("<html class=\"brev-dark\"".utf8))
        }
        return side
    }

    /// Høyden e-posten ble målt til da den ble gjort ferdig, når den ble målt i samme bredde. Står i fila, ikke i
    /// UserDefaults: der ville tusenvis av høyder blitt skrevet om igjen for hver e-post
    static func ferdigHøyde(_ id: String, skjul: Bool, versjon: String, bredde: Double) -> Double? {
        func les(_ s: Bool, _ slutt: String) -> Double? {
            guard let fil = try? FileHandle(forReadingFrom: ferdigURL(id, s)) else { return nil }
            defer { try? fil.close() }
            guard let data = try? fil.read(upToCount: 160) else { return nil }
            let linjer = String(decoding: data, as: UTF8.self).components(separatedBy: "\n")
            guard linjer.count > 2, linjer[0].hasPrefix("<!--brev \(versjon)|"), linjer[0].hasSuffix(slutt),
                  linjer[1].hasPrefix("<!--h "), linjer[1].hasSuffix("-->") else { return nil }
            let tall = linjer[1].dropFirst(6).dropLast(3).split(separator: "|").compactMap { Double($0) }
            guard tall.count == 2, tall[0] > 0, abs(tall[1] - bredde) < 1 else { return nil }
            return tall[0]
        }
        return skjul ? (les(true, "-->") ?? les(false, "|0-->")) : les(false, "-->")
    }

    /// Er e-posten lagret, men ikke gjort ferdig – eller har den fått bildene, eller Brev nye ryddeskript, siden sist?
    static func trengerFerdig(_ id: String, versjon: String) -> Bool {
        guard has(filId(id)) else { return false }
        let fil = ferdigURL(id, false)
        guard let lest = try? FileHandle(forReadingFrom: fil) else { return true }
        defer { try? lest.close() }
        let merke = Data("<!--brev \(versjon)|".utf8)
        guard let start = try? lest.read(upToCount: merke.count), start == merke else { return true }
        func endret(_ u: URL) -> Date? {
            (try? FileManager.default.attributesOfItem(atPath: u.path))?[.modificationDate] as? Date
        }
        guard let bilder = endret(htmlURL(id)), let ferdig = endret(fil) else { return false }
        return bilder > ferdig
    }

    /// Du har åpnet et vedlegg: behold e-posten (og vedleggene) på telefonen i ett år.
    static func keep(_ id: String) {
        FileManager.default.createFile(atPath: keepURL(id).path, contents: Data(),
                                       attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: keepURL(id).path)
    }

    /// Plass e-postene og vedleggene tar på telefonen (vises i Innstillinger)
    static func usedBytes() -> Int64 {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) }
    }

    /// Sletter e-poster som ikke er åpnet eller hentet på 60 dager (ett år hvis du har åpnet et vedlegg i dem)
    static func prune() {
        Task.detached(priority: .background) {
            let fm = FileManager.default
            let now = Date()
            let files = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            func modified(_ u: URL) -> Date? { (try? u.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate }
            for json in files where json.pathExtension == "json" {
                let base = json.deletingPathExtension().lastPathComponent
                let keep = folder.appendingPathComponent(base + ".behold")
                let kept = fm.fileExists(atPath: keep.path)
                let last = max(modified(json) ?? .distantPast, kept ? (modified(keep) ?? .distantPast) : .distantPast)
                let limit: TimeInterval = (kept ? 365 : 60) * 86400
                guard now.timeIntervalSince(last) > limit else { continue }
                for f in files where f.lastPathComponent.hasPrefix(base) { try? fm.removeItem(at: f) }
            }
            // Pekere til e-poster som er ryddet bort
            for peker in files where peker.pathExtension == "peker" {
                guard let data = try? Data(contentsOf: peker), let id = String(data: data, encoding: .utf8),
                      !fm.fileExists(atPath: url(id).path) else { continue }
                try? fm.removeItem(at: peker)
            }
        }
    }
}

/// «Send nå» på en planlagt e-post spør først, på iPhone og Mac (Tor 13.12.2026, skisse gj-b11-08)
extension OutboxEntry {
    /// Planlagt til et senere tidspunkt («Send senere»), ikke bare angre-tiden etter «Send»
    var erPlanlagt: Bool {
        delivered != true && scheduled == true && (sendAfter ?? .distantPast) > Date()
    }

    /// Tittelen på spørsmålet: mottaker · emne
    var sendNaaTittel: String {
        let all = recipients + cc + bcc
        let who = all.first.map { NameBook.display($0) } ?? "(ingen mottaker)"
        return "\(who) · \(subject.isEmpty ? "(uten emne)" : subject)"
    }
}

/// «Send senere» på tvers av enhetene (Tor 26.12.2026)
extension OutboxEntry {
    /// E-posten slik den legges ved raden på serveren, med vedleggene inni, så den andre enheten kan rette den.
    /// Det som bare gjelder sendingen fra denne enheten, er ikke med.
    var planlagtPakke: String? {
        var kopi = self
        kopi.attachments = email.attachments
        kopi.attachmentFiles = nil
        kopi.serverID = nil; kopi.lastError = nil; kopi.startet = nil; kopi.usikker = nil
        kopi.attempts = 0; kopi.holdt = nil; kopi.delivered = nil; kopi.arkiverEtter = nil
        guard let data = try? JSONEncoder().encode(kopi) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Pakken fra serveren blir en vanlig e-post i utboksen på denne enheten: ny id, og vedleggene skrevet som filer her.
    /// Message-ID, kladden den kom fra og gjøremålet følger med.
    static func fraPakke(_ pakke: String) -> OutboxEntry? {
        guard let p = try? JSONDecoder().decode(OutboxEntry.self, from: Data(pakke.utf8)) else { return nil }
        var e = OutboxEntry(p.email, accountID: p.accountID, draft: nil)
        e.draftUID = p.draftUID; e.draftFolder = p.draftFolder
        e.completesTaskID = p.completesTaskID
        e.fraClaude = p.fraClaude
        e.liveKladd = p.liveKladd
        e.created = p.created
        return e
    }

    /// En e-post som er planlagt på en annen enhet og bare ligger på serveren: vises i Utboks, men innholdet er ikke her.
    /// Ligger aldri i `MailStore.outbox`, så ingenting på denne enheten kan sende den.
    init(planlagt r: PlanlagtAPI.Rad, konto: UUID, tid: Date) {
        accountID = konto
        sender = EmailAddress(address: r.fra ?? "")
        recipients = (r.mottakere ?? []).map { EmailAddress(address: $0) }
        cc = []; bcc = []
        subject = r.emne ?? ""
        textBody = ""
        id = r.id
        messageID = r.message_id
        serverID = r.id
        sendAfter = tid
        scheduled = true
        startet = true
        if let o = PlanlagtAPI.dato(r.opprettet) { created = o }
    }
}

/// En e-post i utboksen: lagret på telefonen til den er sendt (overlever at appen lukkes).
struct OutboxEntry: Codable, Identifiable, Sendable {
    var id = UUID()
    var accountID: UUID
    var sender: EmailAddress
    var recipients: [EmailAddress]
    var cc: [EmailAddress]
    var bcc: [EmailAddress]
    var subject: String
    var textBody: String
    var htmlBody: String?
    /// Vedleggene ligger som egne filer (`brev-utboks-vedlegg/`), ikke inne i utboks-fila (fra 0.24)
    var attachmentFiles: [StoredAttachment]?
    /// Eldre utbokser hadde vedleggene her
    var attachments: [Attachment]?
    var headers: [String: String]?
    /// Fast Message-ID, satt når e-posten legges i utboksen. Brukes til å se om den allerede er sendt
    /// før et nytt forsøk, så den ikke sendes to ganger (fra 0.24).
    var messageID: String?
    /// SMTP-serveren har tatt imot e-posten. Det som eventuelt gjenstår, er kopien i Sendt.
    var delivered: Bool?
    /// Kladden som skal slettes når e-posten er sendt
    var draftUID: UInt32?
    var draftFolder: String?
    /// Gjøremål som hukes av når e-posten er levert (svar på en e-post med gjøremål)
    var completesTaskID: String?
    /// Sendt fra et utkast Claude laget («Fra Claude»): gir poeng som et svar (Tor 18.12.2026)
    var fraClaude: Bool?
    /// Et svar på en e-post (ikke ny e-post eller videresending): gir poeng
    var erSvar: Bool {
        guard let h = headers, h.keys.contains(where: { $0.lowercased() == "in-reply-to" }) else { return false }
        let s = subject.lowercased()
        return !(s.hasPrefix("fwd:") || s.hasPrefix("vs:") || s.hasPrefix("fw:"))
    }
    var created = Date()
    /// Angre-fasen: sendes ikke før dette tidspunktet (lagret, så den sendes også om appen drepes)
    var sendAfter: Date?
    /// «Send senere»: sendAfter er tidspunktet du valgte, ikke angrefristen (Tor 1.12.2026)
    var scheduled: Bool?
    /// Lastet opp til serveren (brev_planlagt): serveren sender, ikke telefonen (Tor 2.12.2026)
    var serverID: UUID?
    var lastError: String?
    /// Et sendeforsøk er påbegynt (lagres før sendingen): fryses appen midt i, sjekkes Sendt før nytt forsøk
    /// (gjennomgang 12.12.2026)
    var startet: Bool?
    /// Serveren kan ha tatt imot e-posten selv om svaret aldri kom (forbindelsen falt etter at alt var sendt, eller
    /// appen ble drept midt i). Settes før sendingen og tas bort når det er bevist at den ikke gikk. «Rediger»
    /// sjekker da Sendt først, ellers gikk både originalen og den rettede (kontroll 22.12.2026)
    var usikker: Bool?
    /// «Send og arkiver»: e-postene i innboksen som arkiveres når e-posten er levert – ikke når Send trykkes,
    /// så Angre, Rediger og feil ikke etterlater en arkivert samtale (gj-b08-05)
    var arkiverEtter: [String]?
    /// Nøkkelen til kladden som ble synket mens du skrev (X-Brev-Kladd) – slettes når e-posten er levert
    var liveKladd: String?
    var attempts = 0
    /// Stoppet av en feil som ikke går over av seg selv (ugyldig adresse, avvist av serveren). Prøves ikke
    /// igjen før du retter den eller trykker «Send nå» (Tor 2.12.2026).
    var holdt: Bool?

    var isReady: Bool { (sendAfter ?? .distantPast) <= Date() }

    init(_ email: Email, accountID: UUID, draft: MailItem?) {
        self.accountID = accountID
        sender = email.sender
        recipients = email.recipients
        cc = email.ccRecipients
        bcc = email.bccRecipients
        subject = email.subject
        textBody = email.textBody
        htmlBody = email.htmlBody
        var h = email.additionalHeaders ?? [:]
        let existing = h.first { $0.key.caseInsensitiveCompare("Message-ID") == .orderedSame }?.value
        let domain = email.sender.address.split(separator: "@").last.map(String.init) ?? "brev.local"
        let mid = existing ?? "<\(UUID().uuidString.lowercased())@\(domain)>"
        if existing == nil { h["Message-ID"] = mid }
        headers = h
        messageID = mid
        draftUID = draft?.uid
        draftFolder = draft?.folder
        let stored = email.attachments?.enumerated().map { n, a in StoredAttachment(a, entry: id, index: n) }
        if let stored, stored.allSatisfy({ FileManager.default.fileExists(atPath: $0.url.path) }) {
            attachmentFiles = stored
        } else {
            attachments = email.attachments   // kunne ikke skrive filene: behold vedleggene i utboks-fila
        }
    }

    var email: Email {
        let files = attachmentFiles?.compactMap(\.attachment)
        var e = Email(sender: sender, recipients: recipients, ccRecipients: cc, bccRecipients: bcc,
                      subject: subject, textBody: textBody, htmlBody: htmlBody, attachments: files ?? attachments)
        e.additionalHeaders = headers
        return e
    }

    /// Sletter vedleggsfilene (når e-posten er sendt eller slettet fra utboksen)
    func removeFiles() {
        attachmentFiles?.forEach { try? FileManager.default.removeItem(at: $0.url) }
    }

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("brev-utboks.json")
    }

    static func loadAll() -> [OutboxEntry] { TryggListe.les(fileURL) }

    static func saveAll(_ list: [OutboxEntry]) {
        // Feiler skrivingen (full disk), får Tor beskjed i feilbanneret i stedet for at e-posten ser lagret ut (gk-brev-1-19)
        do {
            let data = try JSONEncoder().encode(list)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            fileURL.utenforSikkerhetskopi()
        } catch {
            NotificationCenter.default.post(name: .brevLagringFeilet,
                                            object: "Utboksen ble ikke lagret på enheten: " + error.localizedDescription)
        }
    }
}

/// En planlagt sending («Send senere») som skal stoppes på serveren fordi e-posten er slettet fra Utboks.
/// Lagres på enheten FØR e-posten tas ut av utboksen og blir liggende til serveren har svart, så en app som
/// legges ned rett etter «Slett» fullfører avbrytingen ved neste start (fe-brev-01, 22.12.2026).
struct UtboksAvbryting: Codable, Sendable {
    /// Utbokspostens id
    var id: UUID
    /// Raden i brev_planlagt, når telefonen fikk svaret på opplastingen
    var serverID: UUID?
    /// Brukes til å finne raden når svaret på opplastingen forsvant
    var messageID: String?
    var emne: String
    var sendes: Date?
    var opprettet = Date()
    /// Tor har fått beskjed i banneret om at serveren ikke svarte (sies én gang, ikke ved hvert forsøk)
    var varslet: Bool?

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("brev-utboks-avbrytes.json")
    }

    static func loadAll() -> [UtboksAvbryting] { TryggListe.les(fileURL) }

    static func saveAll(_ list: [UtboksAvbryting]) {
        do {
            let data = try JSONEncoder().encode(list)
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            fileURL.utenforSikkerhetskopi()
        } catch {
            NotificationCenter.default.post(name: .brevLagringFeilet,
                                            object: "Utboksen ble ikke lagret på enheten: " + error.localizedDescription)
        }
    }
}

extension Notification.Name {
    /// Noe Brev skulle lagre på enheten (utboks, kladd) ble ikke skrevet; objektet er meldingen til feilbanneret
    static let brevLagringFeilet = Notification.Name("brevLagringFeilet")
}


/// Arkiver/slett/flytt som ikke kom fram til serveren (uten nett). Lagret på telefonen og
/// utført når nettet er tilbake. E-posten er borte fra lista med en gang.
struct PendingAction: Codable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case archive, trash, move }
    var id = UUID()
    var itemID: String
    var accountID: UUID
    var uid: UInt32
    var folder: String
    var kind: Kind
    var target: String?
    var created = Date()
    var attempts = 0
    /// Angre-fristen: utføres ikke før dette (lagret, så den utføres selv om appen drepes)
    var notBefore: Date?
    /// Message-ID, så samme e-post kan arkiveres i de andre kontoene også
    var messageID: String?
    /// Lagt i køen av en regel: hvilken, så e-posten kan vises igjen med forklaring hvis køen gir opp (gk-brev-23)
    var regel: UUID?
    var regelNavn: String?
    var regelMappe: String?

    var isReady: Bool { (notBefore ?? .distantPast) <= Date() }

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("brev-handlinger.json")
    }

    static func loadAll() -> [PendingAction] { TryggListe.les(fileURL) }

    static func saveAll(_ list: [PendingAction]) {
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}


/// Et vedlegg i utboksen, lagret som egen fil.
struct StoredAttachment: Codable, Sendable {
    var filename: String
    var mimeType: String
    var contentID: String?
    var isInline: Bool
    var file: String

    static let folder: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("brev-utboks-vedlegg", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        dir.utenforSikkerhetskopi()   // hele e-poster og vedlegg skal ikke i iCloud-sikkerhetskopien (feiljakt b09-11)
        return dir
    }()

    var url: URL { Self.folder.appendingPathComponent(file) }

    init(_ a: Attachment, entry: UUID, index: Int) {
        filename = a.filename; mimeType = a.mimeType; contentID = a.contentID; isInline = a.isInline
        file = "\(entry.uuidString)-\(index)"
        try? a.data.write(to: Self.folder.appendingPathComponent(file),
                          options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    var attachment: Attachment? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        return Attachment(filename: filename, mimeType: mimeType, data: data, contentID: contentID, isInline: isInline)
    }
}


/// E-post som kom med et varsel: overskriften lagres når varselet kommer, så trykk på varselet
/// åpner e-posten med en gang, også etter at iOS har avsluttet Brev (Tor 4.12.2026).
/// Bare de siste 30 beholdes.
enum VarselDisk {
    private static let folder: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("brev-varsler", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static func url(_ id: String) -> URL {
        folder.appendingPathComponent(SHA256.hash(data: Data(id.utf8)).map { String(format: "%02x", $0) }.joined() + ".json")
    }

    private struct Lagret: Codable { let accountID: UUID; let info: MessageInfo }

    static func lagre(_ item: MailItem) {
        guard let data = try? JSONEncoder().encode(Lagret(accountID: item.accountID, info: item.info)) else { return }
        try? data.write(to: url(item.id), options: .atomic)
        rydd()
    }

    static func hent(_ id: String) -> MailItem? {
        guard let data = try? Data(contentsOf: url(id)),
              let lagret = try? JSONDecoder().decode(Lagret.self, from: data),
              let item = MailItem(accountID: lagret.accountID, info: lagret.info), item.id == id else { return nil }
        return item
    }

    private static func rydd() {
        let fm = FileManager.default
        guard let filer = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey]),
              filer.count > 30 else { return }
        let sortert = filer.sorted {
            let a = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            let b = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            return a > b
        }
        for gammel in sortert.dropFirst(30) { try? fm.removeItem(at: gammel) }
    }
}

/// Leser en JSON-liste trygt (feiljakt b09-10, 12.12.2026): kan ikke hele fila leses, flyttes den til
/// `<navn>.feil` før noe kan skrive over den, og postene som fortsatt kan leses hver for seg, beholdes.
enum TryggListe {
    static func les<T: Decodable>(_ url: URL) -> [T] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        do {
            return try JSONDecoder().decode([T].self, from: data)
        } catch {
            let reserve = url.appendingPathExtension("feil")
            if !FileManager.default.fileExists(atPath: reserve.path) {
                try? FileManager.default.copyItem(at: url, to: reserve)
            }
            let poster = (try? JSONSerialization.jsonObject(with: data) as? [Any]) ?? []
            return poster.compactMap { post in
                guard let bit = try? JSONSerialization.data(withJSONObject: post) else { return nil }
                return try? JSONDecoder().decode(T.self, from: bit)
            }
        }
    }
}

extension URL {
    /// Holder fila eller mappa utenfor iCloud-sikkerhetskopien (må settes på nytt etter atomisk skriving)
    func utenforSikkerhetskopi() {
        var url = self
        var verdier = URLResourceValues()
        verdier.isExcludedFromBackup = true
        try? url.setResourceValues(verdier)
    }
}
