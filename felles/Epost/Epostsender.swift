import Foundation
import SwiftMail

// Felles e-postsending (SMTP, Google XOAUTH2 eller passord) – flyttet ut av Brevs MailService 15.12.2026
// (Tor: «lag A og flytt Brevs sending over til felleskode», plan i ctx plan-kvittering-ettersendes).
// Synkronisert mappe som felles/Regnskap: kompileres rett inn i Brev iOS, Brev Mac, Regnskap iOS og Regnskap Mac,
// som alle har SwiftMail som pakke. Ingen skjermer her – bare tilkobling, innlogging og sending.

enum EpostFeil: LocalizedError {
    case tidsavbrudd
    var errorDescription: String? {
        switch self {
        case .tidsavbrudd: return "E-postserveren svarte ikke. Prøv igjen."
        }
    }
}

/// Gir opp en operasjon som henger (dårlig nett, server som ikke svarer), så resten av appen ikke står
/// og venter på den (Tor 7.12.2026, feiljakt b07-04). Operasjonen kan gå ferdig i bakgrunnen; svaret brukes ikke.
/// `feil` er feilen som kastes når tiden går ut (Brev bruker sin egen MailError.tidsavbrudd).
enum Tidsgrense {
    private final class Engang: @unchecked Sendable {
        private let lås = NSLock()
        private var brukt = false
        func ta() -> Bool { lås.lock(); defer { lås.unlock() }; if brukt { return false }; brukt = true; return true }
    }

    static func kjør<T: Sendable>(_ sekunder: Double, feil: Error = EpostFeil.tidsavbrudd,
                                  _ operasjon: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { (fortsett: CheckedContinuation<T, Error>) in
            let engang = Engang()
            let arbeid = Task {
                do {
                    let verdi = try await operasjon()
                    if engang.ta() { fortsett.resume(returning: verdi) }
                } catch {
                    if engang.ta() { fortsett.resume(throwing: error) }
                }
            }
            Task {
                try? await Task.sleep(for: .seconds(sekunder))
                if engang.ta() {
                    arbeid.cancel()
                    fortsett.resume(throwing: feil)
                }
            }
        }
    }
}

/// Sender e-post fra én konto med SMTP. Brev lager en per konto; Regnskap en for kasserer-kontoen.
struct Epostsender {
    enum Innlogging: Sendable {
        /// Google-konto: tilgangsnøkkel fra GoogleAuth (krever tilgangen https://mail.google.com/)
        case google(epost: String, token: @Sendable () async throws -> String)
        /// Vanlig konto: brukernavn og passord fra nøkkelringen
        case passord(bruker: String, passord: @Sendable () throws -> String)
    }

    let host: String
    let port: Int
    let innlogging: Innlogging
    /// Hvor lenge tilkobling og innlogging får ta (feiljakt b07-04, 12.12.2026)
    var frist: Double = 30
    /// Feilen som kastes når fristen går ut
    var tidsfeil: Error = EpostFeil.tidsavbrudd

    /// Gmail-kontoen for en Google-innlogging (smtp.gmail.com:465, som i Brev)
    static func gmail(epost: String, token: @escaping @Sendable () async throws -> String) -> Epostsender {
        Epostsender(host: "smtp.gmail.com", port: 465, innlogging: .google(epost: epost, token: token))
    }

    /// Tilkobling og innlogging med frist. Går fristen ut eller feiler den, kobles forbindelsen fra, så innloggingen
    /// ikke fortsetter i bakgrunnen (gjennomgang 21.12.2026).
    func koblTil(_ smtp: SMTPServer) async throws {
        let innlogging = innlogging
        do { try await koblTilUtenOpprydding(smtp, innlogging) } catch { try? await smtp.disconnect(); throw error }
    }

    private func koblTilUtenOpprydding(_ smtp: SMTPServer, _ innlogging: Innlogging) async throws {
        try await Tidsgrense.kjør(frist, feil: tidsfeil) {
            try await smtp.connect()
            switch innlogging {
            case .google(let epost, let token):
                try await smtp.authenticateXOAUTH2(email: epost, accessToken: try await token())
            case .passord(let bruker, let passord):
                try await smtp.login(username: bruker, password: try passord())
            }
        }
    }

    /// Kobler til og logger inn uten å sende noe («Test tilkobling»)
    func test() async throws {
        let smtp = SMTPServer(host: host, port: port)
        try await koblTil(smtp)
        try? await smtp.disconnect()
    }

    /// Sender e-posten (uten kopi i Sendt – Gmail lagrer den selv)
    func send(_ email: Email) async throws {
        let smtp = SMTPServer(host: host, port: port)
        try await koblTil(smtp)
        // Selve sendingen får ingen frist: en e-post som går ut etter fristen ville sett ut som feilet og blitt sendt to ganger.
        // Men forbindelsen lukkes alltid, også når sendingen feiler (gjennomgang 21.12.2026).
        do { _ = try await smtp.sendEmail(email) } catch { try? await smtp.disconnect(); throw error }
        try? await smtp.disconnect()
    }

    /// Sender en ferdig bygget e-post (reaksjoner o.l.)
    func sendRaw(_ data: Data, fra avsender: EmailAddress, til mottakere: [EmailAddress]) async throws {
        let smtp = SMTPServer(host: host, port: port)
        try await koblTil(smtp)
        do { _ = try await smtp.sendRawMessage(data, from: avsender, to: mottakere) } catch { try? await smtp.disconnect(); throw error }
        try? await smtp.disconnect()
    }
}
