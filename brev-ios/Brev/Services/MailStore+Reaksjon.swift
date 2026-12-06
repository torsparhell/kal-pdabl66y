import Foundation
import SwiftMail

/// Sender en reaksjon (Tor 6.12.2026). Går rett ut, ikke via utboksen – en reaksjon er liten,
/// og feiler den, vises feilen ved knappen så du kan prøve igjen.
extension MailStore {
    func reager(_ emoji: String, på item: MailItem) async throws {
        guard let account = accounts.account(item.accountID) else { throw ReaksjonsFeil.ingenKonto }
        let sending = accounts.sendingAccount(for: account.id) ?? account
        let avsender = EmailAddress(name: sending.displayName.isEmpty ? nil : sending.displayName, address: sending.email)
        guard let epost = Reaksjon.lagEpost(emoji: emoji, til: item, fra: avsender) else { throw ReaksjonsFeil.ingenMottaker }
        try await service(for: sending).sendRaw(epost.rå, fra: avsender, til: epost.mottakere)
    }
}

enum ReaksjonsFeil: LocalizedError {
    case ingenKonto, ingenMottaker
    var errorDescription: String? {
        switch self {
        case .ingenKonto: return "fant ikke kontoen"
        case .ingenMottaker: return "ingen å sende den til"
        }
    }
}

/// Flaggfarge (Tor 6.12.2026): fester e-posten og setter Apple Mails fargenøkkelord på serveren
extension MailStore {
    func settFlaggfarge(_ farge: Flaggfarge, på item: MailItem) async {
        if !item.isFlagged { await toggleFlag(item) }
        update(item.id) { $0.flaggBiter = farge.rawValue }
        let på = Flaggfarge.nøkkelord.enumerated().filter { farge.rawValue & (1 << $0.offset) != 0 }.map(\.element)
        let av = Flaggfarge.nøkkelord.filter { !på.contains($0) }
        guard let konto = accounts.account(item.accountID) else { return }
        do {
            try await service(for: konto).settNøkkelord(item.uid, på: på, av: av, in: item.folder)
        } catch {
            // Serveren tok ikke imot fargen (noen servere tillater ikke egne nøkkelord): fargen vises bare i Brev
        }
    }
}

/// Lesekvittering (Tor 6.12.2026): sendes bare når du trykker «Send kvittering»
extension MailStore {
    func sendKvittering(for item: MailItem) async throws {
        guard let account = accounts.account(item.accountID), let til = item.kvitteringTil else { throw ReaksjonsFeil.ingenMottaker }
        let sending = accounts.sendingAccount(for: account.id) ?? account
        let avsender = EmailAddress(name: sending.displayName.isEmpty ? nil : sending.displayName, address: sending.email)
        let rå = Lesekvittering.lagEpost(for: item, fra: avsender, til: til)
        try await service(for: sending).sendRaw(rå, fra: avsender, til: [til], kopiISendt: false)
        Lesekvittering.merkBesvart(item)
        await merkKvitteringBesvart(item)
    }

    /// $MDNSent på serveren, så verken Brev eller andre programmer spør igjen
    func merkKvitteringBesvart(_ item: MailItem) async {
        guard let konto = accounts.account(item.accountID) else { return }
        try? await service(for: konto).settNøkkelord(item.uid, på: ["$MDNSent"], av: [], in: item.folder)
    }
}

/// Avmelding med e-post (mailto: i List-Unsubscribe, RFC 2369), Tor 6.12.2026
extension MailStore {
    func avmeldViaEpost(_ item: MailItem, _ url: URL) async -> Bool {
        guard let account = accounts.account(item.accountID),
              let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return false }
        let til = parts.path.removingPercentEncoding ?? parts.path
        guard til.contains("@") else { return false }
        let emne = parts.queryItems?.first { $0.name.lowercased() == "subject" }?.value ?? "unsubscribe"
        let tekst = parts.queryItems?.first { $0.name.lowercased() == "body" }?.value ?? "unsubscribe"
        // Sendes fra adressen e-posten kom til (den som skal meldes av)
        let sending = accounts.sendingAccount(for: account.id) ?? account
        let email = Email(sender: EmailAddress(name: nil, address: sending.email),
                          recipients: [EmailAddress(address: til)],
                          subject: emne, textBody: tekst)
        do {
            try await service(for: sending).deliver(email)
            return true
        } catch {
            return false
        }
    }
}
