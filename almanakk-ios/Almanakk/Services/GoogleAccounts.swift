import Foundation

/// Legge til en Google-konto (velkomstskjermen og Innstillinger, iPhone og Mac). Lå før som to like kopier i
/// AlmanakkApp.swift og AlmanakkMacApp.swift (gjennomgang 21.12.2026).
enum GoogleAccounts {
    /// Returnerer en feilmelding, eller nil når det gikk bra (eller ble avbrutt).
    @MainActor
    static func add(accounts: AccountStore, calendar: CalendarStore) async -> String? {
        do {
            let result = try await GoogleAuth.signIn(hint: nil)
            var account = accounts.accounts.first { $0.email.lowercased() == result.email.lowercased() }
                ?? Account(displayName: "", label: result.email, email: result.email, kind: .gmail,
                           colorIndex: accounts.accounts.count)
            account.kind = .gmail
            // Sjekkes: før ble kontoen lagt til uten innloggingsnøkkel når nøkkelringen sa nei, og Tor så det først
            // senere som «innloggingen har gått ut» (gjennomgang 21.12.2026)
            guard Keychain.setPassword(result.refreshToken, for: account.id) else {
                return "Innloggingen kunne ikke lagres i nøkkelringen. Prøv å logge inn igjen."
            }
            await GoogleAuth.shared.remember(result, for: account.id)
            accounts.upsert(account)
            await calendar.reload(around: calendar.vistMaaned ?? Date())
            // Kontoen kan gjøre at sett fra den andre enheten nå kan oversettes
            await AlmanakkSynk.shared.hentFraServer()
            return nil
        } catch GoogleAuthError.cancelled {
            return nil
        } catch {
            return ErrorText.describe(error)
        }
    }
}
