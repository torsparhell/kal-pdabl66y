import Foundation
import SwiftMail

/// Én e-post i innboksen (bare hodet – selve innholdet hentes ved behov).
struct MailItem: Identifiable, Hashable, Sendable {
    let accountID: UUID
    let uid: UInt32
    let info: MessageInfo
    var preview: String?
    var isSeen: Bool
    var isFlagged: Bool
    /// Flaggfargen satt i Brev (Apple Mails $MailFlagBit0–2). nil = slik serveren har den (se Flaggfarge.swift)
    var flaggBiter: Int?
    /// IMAP-mappen e-posten ligger i (INBOX for innboksen)
    var folder: String = "INBOX"

    /// Innboksen beholder den gamle ID-en (varsler og hurtigbuffer bruker den)
    var id: String {
        folder == "INBOX" ? "\(accountID.uuidString)-\(uid)" : "\(accountID.uuidString)-\(folder)-\(uid)"
    }

    /// Mottakerne, til Sendt og Kladd
    var recipientName: String {
        let list = Self.all(info.toAddresses)
        guard let first = list.first else { return "(Ingen mottaker)" }
        let shown = NameBook.display(first)
        return list.count > 1 ? "\(shown) +\(list.count - 1)" : shown
    }

    /// Navnet på raden i et søk. Dine egne viser mottakeren, som i Gmail – før sto det bare ditt eget navn på alle
    /// (Tor 23.12.2026). nil = avsenderen vises som vanlig
    var navnISok: String? {
        if erKladd { return "Kladd: " + recipientName }
        return fraMeg ? "Til: " + recipientName : nil
    }

    init?(accountID: UUID, info: MessageInfo) {
        guard let uid = info.uid else { return nil }
        self.accountID = accountID
        self.uid = uid.value
        self.info = info
        self.isSeen = info.flags.contains { if case .seen = $0 { return true } else { return false } }
        self.isFlagged = info.flags.contains { if case .flagged = $0 { return true } else { return false } }
    }

    var subject: String {
        let s = Emne.ryddet(info.subject ?? "")
        return s.isEmpty ? "(Uten emne)" : s
    }

    var date: Date { info.date ?? info.internalDate ?? .distantPast }

    /// Kladd (\\Draft). Gmails «Alle e-poster» har med kladdene, og de har samme References som samtalen –
    /// da sto en gammel kladd som egen e-post i samtalen, dobbelt med den sendte (Tor 21.12.2026)
    var erKladd: Bool { info.flags.contains { if case .draft = $0 { return true } else { return false } } }

    var sender: EmailAddress? { Self.firstAddress(info.fromAddresses) }

    var senderName: String {
        guard let s = sender else { return Self.describe(info.fromAddresses.first) ?? "Ukjent" }
        // Navnet som gjaldt da e-posten ble sendt (adresser som går på omgang, Tor 10.12.2026)
        if let own = NameBook.name(for: s.address, dato: date) { return own }
        if let n = NameBook.rensetNavn(s.name) { return n }
        return s.address
    }

    var senderAddress: String { sender?.address ?? "" }

    /// Adressen et svar skal gå til (Reply-To hvis den finnes)
    var replyAddress: EmailAddress? {
        Self.firstAddress(info.replyToAddresses) ?? sender
    }

    /// Dine egne adresser (alle kontoene), så «Svar alle» ikke tar med deg selv (Tor 2.12.2026).
    /// Settes av AccountStore når kontolista endres.
    nonisolated(unsafe) static var egneAdresser: Set<String> = []

    /// Du sendte denne e-posten selv (fra en av kontoene dine)
    var fraMeg: Bool { Self.egneAdresser.contains(senderAddress.lowercased()) }

    /// Hvem «Svar» går til. Svarer du på din egen e-post, går svaret til dem du sendte den til
    /// (Til-feltet), ikke til deg selv – som i Mail og Gmail (Tor 9.12.2026).
    var svarTil: [EmailAddress] {
        if fraMeg {
            var sett = Set<String>()
            let til = Self.all(info.toAddresses).filter { a in
                let x = a.address.lowercased()
                guard !Self.egneAdresser.contains(x), !sett.contains(x) else { return false }
                sett.insert(x)
                return true
            }
            if !til.isEmpty { return til }
        }
        return [replyAddress ?? sender].compactMap { $0 }
    }

    /// Navnet på den «Svar» går til, til knappen («Svar Kari»)
    var svarNavn: String {
        let til = svarTil
        guard fraMeg, let første = til.first else { return senderName }
        let navn = NameBook.name(for: første.address) ?? NameBook.rensetNavn(første.name) ?? første.address
        return til.count > 1 ? "\(navn) +\(til.count - 1)" : navn
    }

    /// Andre mottakere enn dem «Svar» går til og deg selv. Tom = «Svar alle» er det samme som «Svar».
    var andreMottakere: [EmailAddress] {
        var sett = Set(svarTil.map { $0.address.lowercased() })
        let kilde = fraMeg ? Self.all(info.ccAddresses) : Self.all(info.toAddresses) + Self.all(info.ccAddresses)
        return kilde.filter { a in
            let x = a.address.lowercased()
            guard !Self.egneAdresser.contains(x), !sett.contains(x) else { return false }
            sett.insert(x)
            return true
        }
    }

    /// Kopi-mottakerne, til overskriften
    var ccLine: String {
        Self.all(info.ccAddresses).map { $0.name ?? $0.address }.joined(separator: ", ")
    }

    var toLine: String {
        Self.all(info.toAddresses).map { $0.name ?? $0.address }.joined(separator: ", ")
    }

    static func firstAddress(_ list: [AddressListEntry]) -> EmailAddress? {
        all(list).first
    }

    static func all(_ list: [AddressListEntry]) -> [EmailAddress] {
        list.flatMap { entry -> [EmailAddress] in
            switch entry {
            case .mailbox(let a): return [a]
            case .group(_, let members): return members
            case .invalid: return []
            }
        }
    }

    private static func describe(_ entry: AddressListEntry?) -> String? {
        switch entry {
        case .mailbox(let a): return a.name ?? a.address
        case .group(let name, _): return name
        case .invalid(let s): return s
        case .none: return nil
        }
    }

    static func == (a: MailItem, b: MailItem) -> Bool {
        a.id == b.id && a.isSeen == b.isSeen && a.isFlagged == b.isFlagged && a.preview == b.preview
            && a.flaggBiter == b.flaggBiter
    }

    func hash(into h: inout Hasher) { h.combine(id) }
}

/// Lagres på disk, så lista vises med en gang neste gang appen åpnes
extension MailItem: Codable {}
