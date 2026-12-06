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
