import AuthenticationServices
import Felles
import Security
import SwiftUI
import UIKit

/// Google Foto som kilde for bildeflisa, med Googles Photos Picker API: Tor velger bildene i Googles egen velger,
/// og de lastes ned til iPaden med en gang (lenkene fra Google slutter å virke etter en time).
/// Google stengte lesing av biblioteket og albumene 31.3.2025, så nye bilder i et album kommer ikke av seg selv.
/// https://developers.google.com/photos/picker
@MainActor
final class GoogleFoto: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = GoogleFoto()

    /// Egen innlogging bare for bildene. «openid email» trengs for å vise hvilken konto som er valgt.
    private static let tilgang = "openid email https://www.googleapis.com/auth/photospicker.mediaitems.readonly"
    private static let api = "https://photospicker.googleapis.com/v1/"
    private static let maks = 500
    private static let kontoNøkkel = "hjem.googlefoto.konto"

    enum Status: Equatable { case klar, loggerInn, velger, henter(Int, Int) }

    @Published private(set) var status = Status.klar
    @Published private(set) var feil: String?
    /// Økes når bildene er byttet ut, så flisene starter på nytt
    @Published private(set) var utgave = 0
    @Published private(set) var konto = UserDefaults.standard.string(forKey: GoogleFoto.kontoNøkkel)

    private var oppgave: Task<Void, Never>?
    private var ark: ASWebAuthenticationSession?
    private var arkLukket = false

    // MARK: Bildene på iPaden

    private static let mappe = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("GoogleFoto", isDirectory: true)

    /// De nedlastede bildene, i den rekkefølgen Google ga dem.
    static func bilder() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// En selfie tatt på veggen vises sammen med utvalget (til neste «Velg på nytt»).
    static func leggTil(_ foto: Data) throws -> URL {
        try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        let fil = mappe.appendingPathComponent("selfie-\(Int(Date().timeIntervalSince1970)).jpg")
        try foto.write(to: fil, options: .atomic)
        return fil
    }

    // MARK: Velge

    /// byttKonto: logg inn på nytt selv om en konto alt er lagret.
    func velg(byttKonto: Bool = false) {
        guard oppgave == nil else { return }
        feil = nil
        oppgave = Task {
            do {
                try await kjør(byttKonto: byttKonto)
            } catch is CancellationError {
            } catch GoogleAuthError.cancelled {
            } catch {
                // Avbrutt midt i et nettkall gir en nettfeil, ikke CancellationError
                if !Task.isCancelled { meld(error) }
            }
            lukkArket()
            status = .klar
            oppgave = nil
        }
    }

    func avbryt() {
        oppgave?.cancel()
        lukkArket()
    }

    private func kjør(byttKonto: Bool) async throws {
        let token = try await tilgangsnøkkel(byttKonto: byttKonto)
        status = .velger
        let økt: Økt = try await kall("POST", "sessions", token: token,
                                     body: try JSONEncoder().encode(NyØkt(pickingConfig: .init(maxItemCount: "\(Self.maks)"))))
        do {
            try await ventPåValget(økt, token: token)
            try await hentBildene(økt.id, token: token)
        } catch {
            await slett(økt.id, token: token)
            throw error
        }
        await slett(økt.id, token: token)
    }

    /// Åpner Googles velger og spør økta til valget er gjort.
    private func ventPåValget(_ økt: Økt, token: String) async throws {
        guard let adresse = økt.pickerUri.flatMap(URL.init(string:)) else {
            throw GoogleFotoFeilmelding(kode: 0, tekst: "Google ga ingen adresse til velgeren.")
        }
        arkLukket = false
        let s = ASWebAuthenticationSession(url: adresse, callback: .customScheme(GoogleAuth.redirectScheme)) { [weak self] _, _ in
            Task { @MainActor in self?.arkLukket = true }
        }
        s.presentationContextProvider = self
        s.prefersEphemeralWebBrowserSession = false
        ark = s
        guard s.start() else { throw GoogleFotoFeilmelding(kode: 0, tekst: "Fikk ikke åpnet Googles velger.") }

        let pause = max(2, Self.sekunder(økt.pollingConfig?.pollInterval) ?? 5)
        let frist = Date().addingTimeInterval(Self.sekunder(økt.pollingConfig?.timeoutIn) ?? 1800)
        var etterLukking = 0
        while Date() < frist {
            try await Task.sleep(for: .seconds(pause))
            let nå: Økt
            do {
                nå = try await kall("GET", "sessions/\(økt.id)", token: token)
            } catch is URLError {
                try Task.checkCancellation()
                continue   // blunk i nettet: spør igjen
            }
            if nå.mediaItemsSet == true { lukkArket(); return }
            // Lukket uten å trykke ferdig: se et par ganger til før vi gir oss
            if arkLukket {
                etterLukking += 1
                if etterLukking >= 3 { throw CancellationError() }
            }
        }
        throw GoogleFotoFeilmelding(kode: 0, tekst: "Valget tok for lang tid. Prøv igjen.")
    }

    private func hentBildene(_ økt: String, token gammelt: String) async throws {
        status = .henter(0, 0)
        // Valget kan ha tatt en halvtime, og nøkkelen varer en time: start med en fersk
        var token = gammelt
        if let lagret = Self.lagretNøkkel(), let fersk = try? await GoogleAuth.forny(lagret) { token = fersk }
        var valgte: [URL] = []
        var side: String?
        repeat {
            var query = [URLQueryItem(name: "sessionId", value: økt), URLQueryItem(name: "pageSize", value: "100")]
            if let side { query.append(URLQueryItem(name: "pageToken", value: side)) }
            let svar: Side = try await kall("GET", "mediaItems", query: query, token: token)
            // Bare bilder; videoer vises ikke i flisa
            valgte += (svar.mediaItems ?? []).filter { $0.type == "PHOTO" }
                .compactMap { $0.mediaFile?.baseUrl }
                .compactMap { URL(string: $0 + "=w2048-h1536") }
            side = svar.nextPageToken
        } while side?.isEmpty == false
        guard !valgte.isEmpty else { throw GoogleFotoFeilmelding(kode: 0, tekst: "Ingen bilder ble valgt (videoer vises ikke).") }

        // Last til en egen mappe først, så de gamle bildene står hvis noe går galt
        let fm = FileManager.default
        let ny = Self.mappe.deletingLastPathComponent().appendingPathComponent("GoogleFoto-ny", isDirectory: true)
        try? fm.removeItem(at: ny)
        try fm.createDirectory(at: ny, withIntermediateDirectories: true)

        var ferdige = 0, feilet = 0, kode = 0
        status = .henter(0, valgte.count)
        // Fire om gangen
        for start in stride(from: 0, to: valgte.count, by: 4) {
            try Task.checkCancellation()
            let nøkkel = token
            await withTaskGroup(of: Int.self) { gruppe in
                for i in start..<min(start + 4, valgte.count) {
                    let url = valgte[i], fil = ny.appendingPathComponent(String(format: "%04d.jpg", i))
                    gruppe.addTask { await GoogleFoto.lastNed(url, token: nøkkel, til: fil) }
                }
                for await svar in gruppe {
                    if svar == 200 { ferdige += 1 } else { feilet += 1; kode = svar }
                    status = .henter(ferdige + feilet, valgte.count)
                }
            }
        }
        try Task.checkCancellation()
        // Kode 0: en nedlasting som feiler, sier ingenting om innloggingen. Den skal ikke slettes (feiljakt 27.12.2026)
        guard ferdige > 0 else { throw GoogleFotoFeilmelding(kode: 0, tekst: "Ingen av bildene kunne lastes ned (\(kode)).") }

        // Byttes i ett, så de gamle bildene står hvis flyttingen feiler
        if fm.fileExists(atPath: Self.mappe.path) {
            _ = try fm.replaceItemAt(Self.mappe, withItemAt: ny)
        } else {
            try fm.moveItem(at: ny, to: Self.mappe)
        }
        var mappe = Self.mappe
        var verdier = URLResourceValues()
        verdier.isExcludedFromBackup = true
        try? mappe.setResourceValues(verdier)
        BildeForrad.siste["google"] = nil
        utgave += 1
        if feilet > 0 {
            feil = "Google Foto: \(feilet) av \(valgte.count) bilder kunne ikke lastes ned (\(kode))."
            Feillogg.logg("vegg.googlefoto", feil ?? "")
        }
    }

    /// Gir HTTP-koden (200 = lagret), eller URLError-koden uten nett. Lenken logges aldri – den gir tilgang til bildet.
    nonisolated private static func lastNed(_ url: URL, token: String, til fil: URL) async -> Int {
        var req = URLRequest(url: url, timeoutInterval: 60)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (data, svar) = try await URLSession.shared.data(for: req)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            guard kode == 200 else { return kode }
            try data.write(to: fil, options: .atomic)
            return 200
        } catch {
            return (error as NSError).code
        }
    }

    private func meld(_ error: Error) {
        let tekst: String
        if let f = error as? GoogleFotoFeilmelding {
            tekst = f.tekst
            // Utløpt eller for lite tilgang: neste forsøk logger inn på nytt
            if f.kode == 401 || f.kode == 403 { lagreNøkkel(nil) }
        } else {
            tekst = "Google Foto (\(hjemFeilkode(error))): \(error.localizedDescription)"
        }
        feil = tekst
        Feillogg.logg("vegg.googlefoto", tekst)
    }

    // MARK: Innlogging

    private func tilgangsnøkkel(byttKonto: Bool) async throws -> String {
        if !byttKonto, let lagret = Self.lagretNøkkel() {
            do {
                return try await GoogleAuth.forny(lagret)
            } catch GoogleAuthError.needsSignIn {
                lagreNøkkel(nil)
            }
        }
        status = .loggerInn
        let r = try await GoogleAuth.signIn(hint: byttKonto ? nil : konto, kreverKonto: false, kunTilgang: Self.tilgang)
        lagreNøkkel(r.refreshToken)
        konto = r.email
        UserDefaults.standard.set(r.email, forKey: Self.kontoNøkkel)
        // Innloggingsvinduet må være helt borte før velgeren kan åpnes
        try await Task.sleep(for: .seconds(1))
        return r.accessToken
    }

    private static var nøkkelringen: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.googlefoto",
         kSecAttrAccount as String: "refresh"]
    }

    private static func lagretNøkkel() -> String? {
        var q = nøkkelringen
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private func lagreNøkkel(_ token: String?) {
        SecItemDelete(Self.nøkkelringen as CFDictionary)
        guard let token else { return }
        var q = Self.nøkkelringen
        q[kSecValueData as String] = Data(token.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(q as CFDictionary, nil)
        if status != errSecSuccess { Feillogg.logg("vegg.googlefoto", "Fikk ikke lagret innloggingen (\(status))") }
    }

    // MARK: Nettverk

    private struct NyØkt: Encodable {
        struct Valg: Encodable { let maxItemCount: String }
        let pickingConfig: Valg
    }
    private struct Økt: Decodable {
        struct Polling: Decodable { let pollInterval: String?; let timeoutIn: String? }
        let id: String
        let pickerUri: String?
        let pollingConfig: Polling?
        let mediaItemsSet: Bool?
    }
    private struct Side: Decodable {
        struct Element: Decodable {
            struct Fil: Decodable { let baseUrl: String? }
            let type: String?
            let mediaFile: Fil?
        }
        let mediaItems: [Element]?
        let nextPageToken: String?
    }
    private struct Feilsvar: Decodable {
        struct Innhold: Decodable { let message: String?; let status: String? }
        let error: Innhold
    }

    /// Googles varigheter er tekst, f.eks. «3.5s»
    private static func sekunder(_ tekst: String?) -> Double? {
        tekst.flatMap { Double($0.replacingOccurrences(of: "s", with: "")) }
    }

    private func kall<T: Decodable>(_ metode: String, _ sti: String, query: [URLQueryItem] = [], token: String, body: Data? = nil) async throws -> T {
        let data = try await send(metode, sti, query: query, token: token, body: body)
        return try JSONDecoder().decode(T.self, from: data)
    }

    @discardableResult
    private func send(_ metode: String, _ sti: String, query: [URLQueryItem] = [], token: String, body: Data? = nil) async throws -> Data {
        var c = URLComponents(string: Self.api + sti)!
        if !query.isEmpty { c.queryItems = query }
        var req = URLRequest(url: c.url!, timeoutInterval: 30)
        req.httpMethod = metode
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else {
            let google = (try? JSONDecoder().decode(Feilsvar.self, from: data))?.error
            let melding = google?.message ?? ""
            let tekst: String
            if kode == 403 && (melding.contains("has not been used") || melding.contains("is disabled")) {
                tekst = "Google Foto er ikke slått på: «Google Photos Picker API» må aktiveres i Google Cloud (403)."
            } else if kode == 403 && melding.localizedCaseInsensitiveContains("scope") {
                tekst = "Hjemme fikk ikke tilgang til bildene (403). Prøv igjen og huk av for Google Foto."
            } else {
                tekst = "Google Foto svarte \(kode) \(google?.status ?? ""): \(melding.prefix(200))"
            }
            throw GoogleFotoFeilmelding(kode: kode, tekst: tekst)
        }
        return data
    }

    /// Rydder bort økta hos Google. Feiler det, går den ut av seg selv.
    private func slett(_ økt: String, token: String) async {
        // Egen oppgave, så økta også slettes når valget er avbrutt
        await Task { _ = try? await self.send("DELETE", "sessions/\(økt)", token: token) }.value
    }

    // MARK: Vinduet

    private func lukkArket() {
        ark?.cancel()
        ark = nil
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scener = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scener.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

private struct GoogleFotoFeilmelding: Error {
    let kode: Int
    let tekst: String
}

/// Banneret øverst i bildeflisas innstillinger: hva som feilet, koden og «Prøv igjen».
struct GoogleFotoFeil: View {
    @ObservedObject private var google = GoogleFoto.shared

    var body: some View {
        if let feil = google.feil {
            Section {
                Label(feil, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button { google.velg() } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                    .disabled(google.status != .klar)
            }
        }
    }
}

struct GoogleFotoValg: View {
    @ObservedObject private var google = GoogleFoto.shared

    var body: some View {
        Section {
            if google.status == .klar {
                let antall = GoogleFoto.bilder().count
                Button { google.velg() } label: {
                    Label(antall == 0 ? "Velg bilder i Google Foto" : "Velg på nytt", systemImage: "photo.on.rectangle.angled")
                }
                if antall > 0 { LabeledContent("Lastet ned", value: antall == 1 ? "1 bilde" : "\(antall) bilder") }
                if let konto = google.konto {
                    LabeledContent("Konto", value: konto)
                    Button { google.velg(byttKonto: true) } label: { Label("Bytt Google-konto", systemImage: "person.crop.circle") }
                }
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text(tekst)
                }
                Button("Avbryt valget", role: .cancel) { google.avbryt() }
            }
        } header: {
            Text("Google Foto")
        } footer: {
            Text("Nye bilder i et album kommer ikke av seg selv. Velg på nytt for å få dem med.")
        }
    }

    private var tekst: String {
        switch google.status {
        case .loggerInn: "Logger inn"
        case .henter(let n, let av): av == 0 ? "Henter lista" : "Laster ned \(n) av \(av)"
        default: "Velg i Google Foto, og trykk ferdig"
        }
    }
}
