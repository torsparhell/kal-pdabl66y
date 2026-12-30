import Felles
import SwiftUI

/// Innloggingen i Handle, felles for iPhone og Mac (Mac-prosjektet peker på denne fila). Skjermene er hver sin.
@MainActor
enum HandleKonto {
    /// Appens egen oppføring i nøkkelringen. Samme konto som i Gjøreliste og Hjem.
    nonisolated static let innlogging = LagretInnlogging(tjeneste: "no.sparhell.handle", konto: "supabase")

    /// Kobler den felles lista til innloggingen. Kalles én gang når appen starter.
    static func koble() {
        Krasjrapport.start(app: "handle")
        Feillogg.tilgang = { await HandleKonto.innlogging.tilgang() }
        HandleOppsett.tilgang = { await HandleKonto.innlogging.tilgang() }
        HandleOppsett.etterAvslag = { await HandleKonto.innlogging.etterAvslag($0) }
        HandleOppsett.loggUt = {
            HandleKonto.innlogging.loggUt()
            HandleLager.felles.tomAlt()
            HandleLager.felles.utlogget = true
        }
        HandleLager.felles.utlogget = innlogging.les() == nil
    }
}

/// Feltene i innloggingen og det som skjer når han trykker «Logg inn».
@MainActor
final class HandleInnloggingsskjema: ObservableObject {
    @Published var epost = UserDefaults.standard.string(forKey: "handle.epost") ?? ""
    @Published var passord = ""
    @Published private(set) var jobber = false
    @Published private(set) var feil: String?
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @Published var halv = HandleKonto.innlogging.ventende

    var klar: Bool { !epost.isEmpty && !passord.isEmpty && !jobber }

    func loggInn() async {
        guard klar else { return }
        jobber = true
        defer { jobber = false }
        do {
            halv = try await HandleKonto.innlogging.loggInn(epost: epost, passord: passord)
            UserDefaults.standard.set(epost.trimmingCharacters(in: .whitespaces).lowercased(), forKey: "handle.epost")
            passord = ""
            feil = nil
            if halv == nil { await inne() }
        } catch {
            feil = error.localizedDescription
            Feillogg.logg("innlogging", "Innloggingen feilet: \(error.localizedDescription)", feil: error)
        }
    }

    /// Godtatt kode eller passkey: først nå lagres økta, og køen sendes
    func taInn(_ okt: SupabaseOkt) async {
        HandleKonto.innlogging.lagre(okt)
        UserDefaults.standard.set(okt.email, forKey: "handle.epost")
        halv = nil; passord = ""; feil = nil
        await inne()
    }

    private func inne() async {
        HandleLager.felles.utlogget = false
        await HandleLager.felles.last()
    }
}
