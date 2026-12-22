import Felles
import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

/// Spotify-knapper i appen og på låseskjermen (Spotifys Web API, innlogging med PKCE – ingen hemmelig nøkkel).
/// Krever Spotify Premium og at Spotify spiller på en enhet. Klient-ID-en ligger i profilen (loft_tor_profil),
/// så den kan settes uten ny app-versjon.
@MainActor
final class Spotify: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let delt = Spotify()

    @Published var tilkoblet = false
    @Published var sang: String?
    @Published var spiller = false
    @Published var melding: String?

    var klientId: String?
    private let retur = "loft://spotify"
    private var fornyes: Task<Void, Never>?
    private var okt: ASWebAuthenticationSession?

    private struct Nokler: Codable { var tilgang: String; var fornying: String; var utloper: Date }

    override init() {
        super.init()
        tilkoblet = les() != nil
    }

    // MARK: Innlogging

    func kobleTil() {
        guard let klientId, !klientId.isEmpty else {
            melding = "Spotify er ikke satt opp ennå (mangler klient-ID)."
            return
        }
        let verifier = Self.tilfeldig(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        var u = URLComponents(string: "https://accounts.spotify.com/authorize")!
        u.queryItems = [
            .init(name: "client_id", value: klientId), .init(name: "response_type", value: "code"),
            .init(name: "redirect_uri", value: retur), .init(name: "code_challenge_method", value: "S256"),
            .init(name: "code_challenge", value: challenge),
            .init(name: "scope", value: "user-read-playback-state user-modify-playback-state user-read-currently-playing"),
        ]
        let s = ASWebAuthenticationSession(url: u.url!, callbackURLScheme: "loft") { [weak self] url, feil in
            Task { @MainActor in
                guard let self else { return }
                guard let url, let kode = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else {
                    if feil != nil { self.melding = "Innloggingen til Spotify ble avbrutt." }
                    return
                }
                await self.byttKode(kode, verifier: verifier)
            }
        }
        s.presentationContextProvider = self
        okt = s
        s.start()
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
        }
    }

    func kobleFra() { lagre(nil); tilkoblet = false; sang = nil }

    private func byttKode(_ kode: String, verifier: String) async {
        await token(["grant_type": "authorization_code", "code": kode, "redirect_uri": retur,
                     "client_id": klientId ?? "", "code_verifier": verifier])
        if tilkoblet { await oppdater() }
    }

    private func token(_ felt: [String: String]) async {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = felt.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }
            .joined(separator: "&").data(using: .utf8)
        do {
            let (d, svar) = try await URLSession.shared.data(for: req)
            guard (svar as? HTTPURLResponse)?.statusCode == 200,
                  let o = try JSONSerialization.jsonObject(with: d) as? [String: Any],
                  let tilgang = o["access_token"] as? String else {
                let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
                Feillogg.logg("spotify-token", String(data: d, encoding: .utf8) ?? "")
                // Er Spotify nede eller vil ha færre kall (429/5xx), beholdes koblingen. Bare et klart nei kobler fra (ko-loft-14).
                if felt["grant_type"] == "refresh_token", kode != 400, kode != 401 { melding = "Fikk ikke kontakt med Spotify."; return }
                melding = "Spotify sa nei til innloggingen (\(kode))."
                if felt["grant_type"] == "refresh_token" { kobleFra() }
                return
            }
            let fornying = (o["refresh_token"] as? String) ?? les()?.fornying ?? ""
            let sek = (o["expires_in"] as? Double) ?? 3600
            lagre(Nokler(tilgang: tilgang, fornying: fornying, utloper: Date().addingTimeInterval(sek - 60)))
            tilkoblet = true
            melding = nil
        } catch {
            melding = "Fikk ikke kontakt med Spotify."
        }
    }

    private func gyldigNokkel() async -> String? {
        guard let n = les() else { return nil }
        if n.utloper > Date() { return n.tilgang }
        guard let klientId, !klientId.isEmpty else { return nil }
        // Én fornying om gangen: Spotify bytter fornyingsnøkkelen hver gang, så to samtidige ga nei til den ene og koblet fra
        if let f = fornyes { await f.value } else {
            let f = Task { await token(["grant_type": "refresh_token", "refresh_token": n.fornying, "client_id": klientId]) }
            fornyes = f
            await f.value
            fornyes = nil
        }
        return les().flatMap { $0.utloper > Date() ? $0.tilgang : nil }
    }

    // MARK: Styring

    func veksle() async { await kall("PUT", spiller ? "pause" : "play") }
    func neste() async { await kall("POST", "next") }
    func forrige() async { await kall("POST", "previous") }
    func pause() async { await kall("PUT", "pause"); spiller = false }
    func spill() async { await kall("PUT", "play"); spiller = true }

    func handling(_ h: String) {
        Task {
            switch h {
            case "neste": await neste()
            case "forrige": await forrige()
            case "pause": await veksle()
            default: break
            }
        }
    }

    private func kall(_ metode: String, _ sti: String) async {
        guard let n = await gyldigNokkel() else { if les() == nil { melding = "Koble til Spotify først." }; return }
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/" + sti)!)
        req.httpMethod = metode
        req.setValue("Bearer \(n)", forHTTPHeaderField: "Authorization")
        do {
            let (d, svar) = try await URLSession.shared.data(for: req)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 404 { melding = "Start Spotify på telefonen først, så kan knappene styre den." }
            else if kode == 403 { melding = "Spotify krever Premium for å styres fra andre apper." }
            else if !(200..<300).contains(kode) { Feillogg.logg("spotify", "\(kode) \(String(data: d, encoding: .utf8) ?? "")") }
            else { melding = nil }
            try? await Task.sleep(for: .milliseconds(400))
            await oppdater()
        } catch { melding = "Fikk ikke kontakt med Spotify." }
    }

    /// Henter sangen som spiller nå.
    func oppdater() async {
        guard tilkoblet, let n = await gyldigNokkel() else { return }
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/player/currently-playing")!)
        req.setValue("Bearer \(n)", forHTTPHeaderField: "Authorization")
        guard let (d, svar) = try? await URLSession.shared.data(for: req) else { return }
        guard (svar as? HTTPURLResponse)?.statusCode == 200,
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let item = o["item"] as? [String: Any] else { sang = nil; spiller = false; return }
        let artist = ((item["artists"] as? [[String: Any]])?.first?["name"] as? String).map { " – " + $0 } ?? ""
        sang = ((item["name"] as? String) ?? "") + artist
        spiller = o["is_playing"] as? Bool ?? false
    }

    // MARK: Nøkkelring

    private var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.loft.spotify", kSecAttrAccount as String: "spotify"]
    }

    private func les() -> Nokler? {
        var q = sok
        q[kSecReturnData as String] = true
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return try? JSONDecoder().decode(Nokler.self, from: d)
    }

    private func lagre(_ n: Nokler?) {
        SecItemDelete(sok as CFDictionary)
        guard let n, let d = try? JSONEncoder().encode(n) else { return }
        var q = sok
        q[kSecValueData as String] = d
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(q as CFDictionary, nil)
    }

    private static func tilfeldig(_ n: Int) -> String {
        let tegn = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return String((0..<n).map { _ in tegn.randomElement()! })
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
}
