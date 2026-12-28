import AuthenticationServices
import CryptoKit
import Felles
import Security
import SpotifyiOS
import SwiftUI
import UIKit

// Spotify-flisa (Tor 28.12.2026): styrer Spotify-appen på den samme skjermen med Spotifys egen SDK (App Remote).
// Sover Spotify, vekker Spill den: skjermen er innom Spotify et øyeblikk, og flisa ser lik ut hele tiden.
// Client ID ligger i raden «spotify» i hjem_innstillinger ({"v": {"klient": "…"}}). Den er ikke hemmelig.
// Spillelistene hentes med en egen innlogging (PKCE) per profil. Appen har ingen client secret og skal aldri ha det.

@MainActor
final class SpotifyStyrer: NSObject, ObservableObject {
    static let shared = SpotifyStyrer()
    static let rad = "spotify"
    /// Må stå helt likt hos Spotify
    nonisolated static let adresse = URL(string: "no.sparhell.hjem.spotify://svar")!

    struct Laat: Codable, Equatable { var uri: String, navn: String, artist: String, lengde: Double }
    struct Spilleliste: Identifiable, Equatable { let id: String, navn: String, uri: String; let bilde: URL?; let antall: Int? }
    enum Lister: Equatable { case loggInn, henter, klar([Spilleliste]), feil(String) }
    private enum Handling { case neste, forrige }

    @Published private(set) var klient = UserDefaults.standard.string(forKey: "spotify.klient")
    /// Den siste låta står på flisa også når Spotify sover
    @Published private(set) var laat = UserDefaults.standard.data(forKey: "spotify.laat").flatMap { try? JSONDecoder().decode(Laat.self, from: $0) }
    @Published private(set) var omslag = UIImage(contentsOfFile: SpotifyStyrer.omslagsfil.path)
    @Published private(set) var spiller = false
    /// Sekunder inn i låta da `målt` ble satt
    @Published private(set) var posisjon = 0.0
    @Published private(set) var målt = Date()
    /// Et trykk er sendt, og Spotify har ikke svart ennå
    @Published private(set) var venter = false
    @Published private(set) var melding: String?
    @Published private(set) var lister = Lister.loggInn

    private var fjern: SPTAppRemote?
    private var kobler = Date.distantPast
    private var etterpå: Handling?
    private var omslagFor: String?
    private var listerFor: String?
    private var spurtKlient = Date.distantPast
    private var ark: ASWebAuthenticationSession?
    /// Korte nøkler til spillelistene, per profil
    private var nøkler: [String: (nøkkel: String, utløper: Date)] = [:]

    static let omslagsfil = URL.cachesDirectory.appending(path: "spotify-omslag.jpg")

    private override init() {
        super.init()
        let n = NotificationCenter.default
        n.addObserver(self, selector: #selector(fram), name: UIApplication.didBecomeActiveNotification, object: nil)
        // Spotify vil at forbindelsen lukkes når appen ikke er framme
        n.addObserver(self, selector: #selector(bort), name: UIApplication.willResignActiveNotification, object: nil)
    }
    @objc private func fram() { Task { await koble() } }
    @objc private func bort() { if fjern?.isConnected == true { fjern?.disconnect() } }

    // MARK: Oppsettet

    /// Raden fra serveren
    func ta(_ raw: Data) {
        struct Rad: Decodable { struct V: Decodable { let klient: String? }; let v: V }
        guard let ny = try? JSONDecoder().decode(Rad.self, from: raw).v.klient?.trimmingCharacters(in: .whitespacesAndNewlines),
              ny != klient, ny.count >= 16, ny.count <= 64, ny.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return }
        klient = ny
        UserDefaults.standard.set(ny, forKey: "spotify.klient")
        fjern?.disconnect()
        fjern = nil
        Task { await koble() }
    }

    private func hentKlient() async {
        guard Date().timeIntervalSince(spurtKlient) > 300, API.shared.isLoggedIn else { return }
        spurtKlient = Date()
        do {
            let rader = try await API.shared.hent([Innstilling].self, "hjem_innstillinger", query: [
                URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "id", value: "eq." + Self.rad)])
            for r in rader { ta(r.data.raw) }
        } catch {
            spurtKlient = .distantPast
            if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.spotify.oppsett", hjemFeilkode(error)) }
        }
    }

    /// Så lenge flisa vises: kobler til når Spotify er i gang, uten å åpne den
    func hold() async {
        while !Task.isCancelled {
            await hentKlient()
            await koble()
            try? await Task.sleep(for: .seconds(30))
        }
    }

    private func fjernkontroll() -> SPTAppRemote? {
        if let fjern { return fjern }
        guard let klient else { return nil }
        let f = SPTAppRemote(configuration: SPTConfiguration(clientID: klient, redirectURL: Self.adresse), logLevel: .none)
        f.delegate = self
        fjern = f
        return f
    }

    private func koble() async {
        guard UIApplication.shared.applicationState == .active, let f = fjernkontroll(), !f.isConnected,
              Date().timeIntervalSince(kobler) > 10 else { return }
        kobler = Date()
        // Nøkkelen fra Spotify-appen varer en time. Etterpå brukes innloggingen til spillelistene, hvis den finnes.
        var nøkkel = Self.lagret("app").flatMap { t -> String? in
            let d = t.split(separator: "|", maxSplits: 1).map(String.init)
            return d.count == 2 && (Double(d[0]) ?? 0) > Date().timeIntervalSince1970 + 30 ? d[1] : nil
        }
        if nøkkel == nil { nøkkel = try? await tilgang(Vegg.shared.profil) }
        guard let nøkkel, !f.isConnected else { kobler = .distantPast; return }
        f.connectionParameters.accessToken = nøkkel
        f.connect()
    }

    // MARK: Knappene

    func spillEllerPause() {
        melding = nil
        if let p = spillerApi {
            let skalSpille = !spiller
            settSpiller(skalSpille)
            if skalSpille { p.resume(svarer("spill")) } else { p.pause(svarer("pause")) }
        } else {
            vekk("")
        }
    }
    func neste() { hopp(.neste) }
    func forrige() { hopp(.forrige) }

    func spill(_ uri: String) {
        melding = nil
        if let p = spillerApi { p.play(uri, callback: svarer("liste")) } else { vekk(uri) }
    }

    private var spillerApi: (any SPTAppRemotePlayerAPI)? { fjern?.isConnected == true ? fjern?.playerAPI : nil }

    private func hopp(_ h: Handling) {
        melding = nil
        guard let p = spillerApi else { etterpå = h; vekk(""); return }
        switch h {
        case .neste: p.skip(toNext: svarer("neste"))
        case .forrige: p.skip(toPrevious: svarer("forrige"))
        }
    }

    /// Åpner Spotify, som starter musikken og sender skjermen tilbake hit
    private func vekk(_ uri: String) {
        guard let f = fjernkontroll() else { return }
        venter = true
        Task { try? await Task.sleep(for: .seconds(12)); venter = false; etterpå = nil }
        f.authorizeAndPlayURI(uri) { [weak self] ok in
            Task { @MainActor in
                guard let self, !ok else { return }
                self.venter = false
                self.etterpå = nil
                self.melding = "Spotify er ikke installert på denne skjermen."
            }
        }
    }

    private func svarer(_ hva: String) -> SPTAppRemoteCallback {
        { [weak self] _, feil in
            guard let feil = feil as NSError? else { return }
            let kode = "\(feil.domain) \(feil.code)"
            Task { @MainActor in self?.meld("Spotify svarte ikke", kode, hva) }
        }
    }

    private func meld(_ tekst: String, _ kode: String, _ sted: String) {
        melding = "\(tekst) (\(kode.split(separator: ".").last.map(String.init) ?? kode))"
        Feillogg.logg("vegg.spotify.\(sted)", "\(tekst): \(kode)")
    }

    /// Spotify har åpnet Hjemme igjen. Adressen inneholder nøkkelen og logges aldri.
    func svar(_ url: URL) {
        guard url.scheme == Self.adresse.scheme, let f = fjernkontroll(), let svar = f.authorizationParameters(from: url) else { return }
        if let nøkkel = svar[SPTAppRemoteAccessTokenKey] {
            Self.lagre("\(Date().timeIntervalSince1970 + 3600)|\(nøkkel)", "app")
            kobler = .distantPast
            Task { await koble() }
        } else {
            venter = false
            etterpå = nil
            meld("Spotify ga ikke tilgang", svar[SPTAppRemoteErrorKey] ?? "uten kode", "svar")
        }
    }

    // MARK: Det Spotify melder

    fileprivate func koblet() {
        kobler = .distantPast
        guard let p = fjern?.playerAPI else { return }
        p.delegate = self
        p.subscribe(toPlayerState: svarer("lytt"))
        if let h = etterpå { etterpå = nil; hopp(h) }
        venter = false
    }

    fileprivate func frakoblet() {
        venter = false
        settSpiller(false)
    }

    private func settSpiller(_ på: Bool) {
        guard på != spiller else { return }
        posisjon = nå(Date())
        målt = Date()
        spiller = på
    }

    /// Sekunder inn i låta
    func nå(_ tid: Date) -> Double {
        let p = posisjon + (spiller ? tid.timeIntervalSince(målt) : 0)
        return min(max(0, p), laat?.lengde ?? 0)
    }

    fileprivate func vis(_ ny: Laat, spiller på: Bool, posisjon p: Double, spor: any SPTAppRemoteTrack) {
        if ny != laat {
            laat = ny
            UserDefaults.standard.set(try? JSONEncoder().encode(ny), forKey: "spotify.laat")
        }
        spiller = på
        posisjon = p
        målt = Date()
        // Spotify svarer igjen: feilen fra forrige trykk skal ikke bli stående der artisten er
        if på { melding = nil }
        guard omslagFor != ny.uri else { return }
        omslagFor = ny.uri
        fjern?.imageAPI?.fetchImage(forItem: spor, with: CGSize(width: 600, height: 600)) { [weak self] bilde, _ in
            guard let bilde = bilde as? UIImage else { return }
            Task { @MainActor in
                guard let self, self.omslagFor == ny.uri else { return }
                self.omslag = bilde
                try? bilde.jpegData(compressionQuality: 0.8)?.write(to: Self.omslagsfil, options: .atomic)
            }
        }
    }

    // MARK: Spillelistene (Spotify Web API)

    private struct Feil: Error { let kode: String; let mistet: Bool }
    private struct Nøkkelsvar: Decodable { let access_token: String; let expires_in: Double?; let refresh_token: String? }

    func hentLister() async {
        let profil = Vegg.shared.profil
        guard Self.lagret("lister." + profil) != nil else { lister = .loggInn; return }
        // Den andre profilens lister skal ikke stå mens de nye hentes
        if case .klar = lister, listerFor == profil {} else { lister = .henter }
        listerFor = profil
        do {
            var alle: [Spilleliste] = []
            var fra = 0
            while true {
                let side = try await side(fra, profil)
                alle += side.lister
                fra += 50
                guard side.flere, fra < 500 else { break }
            }
            guard profil == Vegg.shared.profil else { return }
            lister = .klar(alle)
        } catch let f as Feil where f.mistet {
            lister = .loggInn
        } catch {
            guard !erAvbrutt(error) else { return }
            let kode = (error as? Feil)?.kode ?? hjemFeilkode(error)
            lister = .feil("Spotify ga ikke spillelistene (\(kode))")
            Feillogg.logg("vegg.spotify.lister", kode)
        }
    }

    private func side(_ fra: Int, _ profil: String) async throws -> (lister: [Spilleliste], flere: Bool) {
        struct Svar: Decodable {
            struct Bilde: Decodable { let url: String }
            struct Antall: Decodable { let total: Int? }
            struct Liste: Decodable { let id: String; let name: String; let uri: String; let images: [Bilde]?; let items: Antall?; let tracks: Antall? }
            let items: [Liste?]
            let next: String?
        }
        var req = URLRequest(url: URL(string: "https://api.spotify.com/v1/me/playlists?limit=50&offset=\(fra)")!, timeoutInterval: 20)
        req.setValue("Bearer \(try await tilgang(profil))", forHTTPHeaderField: "Authorization")
        let (d, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        if kode == 401 { nøkler[profil] = nil }
        guard kode == 200 else { throw Feil(kode: "HTTP \(kode)", mistet: false) }
        let s = try JSONDecoder().decode(Svar.self, from: d)
        return (s.items.compactMap { $0 }.map {
            Spilleliste(id: $0.id, navn: $0.name, uri: $0.uri, bilde: $0.images?.last.flatMap { URL(string: $0.url) }, antall: ($0.items ?? $0.tracks)?.total)
        }, s.next != nil)
    }

    /// Resten av Spotify til fliser i React Native: køen, høyttalerne, volumet og søk. Bare spilleren, søket og listene, med
    /// innloggingen til profilen som vises. Er han logget inn fra før 0.8.0, må han logge inn på nytt for køen og høyttalerne.
    func api(_ metode: String, _ sti: String, _ sporring: [String: String], _ kropp: Any?) async throws -> Any {
        guard ["GET", "PUT", "POST"].contains(metode), sti.wholeMatch(of: #/[A-Za-z0-9\/_-]{2,120}/#) != nil,
              ["me/player", "search", "me/playlists", "playlists/", "me/tracks", "tracks/"].contains(where: { sti.hasPrefix($0) }), metode == "GET" || sti.hasPrefix("me/player") else { throw RNHandlinger.Feil("Ikke tillatt") }
        let profil = Vegg.shared.profil
        var c = URLComponents(string: "https://api.spotify.com/v1/" + sti)!
        if !sporring.isEmpty { c.queryItems = sporring.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        for forsøk in 0..<2 {
            var r = URLRequest(url: c.url!, timeoutInterval: 20)
            r.httpMethod = metode
            do { r.setValue("Bearer \(try await tilgang(profil))", forHTTPHeaderField: "Authorization") } catch let f as Feil where f.mistet { throw RNHandlinger.Feil("Logg inn i Spotify") }
            if let kropp, JSONSerialization.isValidJSONObject(kropp) { r.httpBody = try JSONSerialization.data(withJSONObject: kropp); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
            let (d, svar) = try await URLSession.shared.data(for: r)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            if kode == 401, forsøk == 0 { nøkler[profil] = nil; continue }
            guard (200..<300).contains(kode) else { throw RNHandlinger.Feil(kode == 403 ? "Logg inn i Spotify på nytt" : "Spotify svarte ikke (\(kode))") }
            return (try? JSONSerialization.jsonObject(with: d, options: .fragmentsAllowed)) ?? [String: Any]()
        }
        throw RNHandlinger.Feil("Spotify svarte ikke")
    }

    /// Fargene i omslaget, lyse nok til å lyse: fire ruter av bildet
    lazy var fargerFor: [String: [String]] = [:]
    func omslagsfarger() -> [String] {
        guard let l = laat, let b = omslag?.cgImage else { return [] }
        if let f = fargerFor[l.uri] { return f }
        var px = [UInt8](repeating: 0, count: 16)
        guard let ctx = CGContext(data: &px, width: 2, height: 2, bitsPerComponent: 8, bytesPerRow: 8, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        ctx.interpolationQuality = .high
        ctx.draw(b, in: CGRect(x: 0, y: 0, width: 2, height: 2))
        let f = (0..<4).map { i -> String in
            var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 0
            UIColor(red: CGFloat(px[i * 4]) / 255, green: CGFloat(px[i * 4 + 1]) / 255, blue: CGFloat(px[i * 4 + 2]) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &v, alpha: nil)
            var r: CGFloat = 0, g: CGFloat = 0, bl: CGFloat = 0
            UIColor(hue: h, saturation: min(1, s * 1.4), brightness: max(0.75, v), alpha: 1).getRed(&r, green: &g, blue: &bl, alpha: nil)
            return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(bl * 255))
        }
        fargerFor = [l.uri: f]
        return f
    }

    /// Gyldig nøkkel for profilen, fornyet ved behov
    private func tilgang(_ profil: String) async throws -> String {
        if let n = nøkler[profil], n.utløper > Date().addingTimeInterval(60) { return n.nøkkel }
        guard let klient, let fornyer = Self.lagret("lister." + profil) else { throw Feil(kode: "ikke innlogget", mistet: true) }
        do {
            return try await bytt(["grant_type": "refresh_token", "refresh_token": fornyer, "client_id": klient], profil)
        } catch let f as Feil where f.mistet {
            // Innloggingen varer i 180 dager og kan trekkes tilbake: da må han logge inn på nytt
            Self.lagre(nil, "lister." + profil)
            throw f
        }
    }

    private func bytt(_ felt: [String: String], _ profil: String) async throws -> String {
        var c = URLComponents()
        c.queryItems = felt.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!, timeoutInterval: 20)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data((c.percentEncodedQuery ?? "").replacingOccurrences(of: "+", with: "%2B").utf8)
        let (d, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 200 else {
            struct S: Decodable { let error: String? }
            let e = (try? JSONDecoder().decode(S.self, from: d))?.error ?? ""
            throw Feil(kode: "HTTP \(kode) \(e)", mistet: e == "invalid_grant")
        }
        let s = try JSONDecoder().decode(Nøkkelsvar.self, from: d)
        nøkler[profil] = (s.access_token, Date().addingTimeInterval(s.expires_in ?? 3600))
        // Spotify kan bytte ut den gamle: da slutter den å virke
        if let ny = s.refresh_token { Self.lagre(ny, "lister." + profil) }
        return s.access_token
    }

    func loggInn() async {
        guard let klient, ark == nil else { return }
        let profil = Vegg.shared.profil
        let hemmelig = Self.tilfeldig(64), merke = Self.tilfeldig(24)
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            URLQueryItem(name: "client_id", value: klient), URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: Self.adresse.absoluteString), URLQueryItem(name: "state", value: merke),
            URLQueryItem(name: "scope", value: "playlist-read-private playlist-read-collaborative app-remote-control user-read-playback-state user-modify-playback-state user-read-currently-playing user-library-read"),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: Self.base64(Data(SHA256.hash(data: Data(hemmelig.utf8))))),
        ]
        guard let adresse = c.url else { return }
        do {
            let svar: URL = try await withCheckedThrowingContinuation { k in
                // Egen økt uten informasjonskapsler, så Elisabeth ikke havner på Tors konto
                let s = ASWebAuthenticationSession(url: adresse, callback: .customScheme(Self.adresse.scheme!)) { url, feil in
                    if let url { k.resume(returning: url) } else { k.resume(throwing: feil ?? CancellationError()) }
                }
                s.presentationContextProvider = self
                s.prefersEphemeralWebBrowserSession = true
                ark = s
                // Åpner den ikke, svarer den selv med en feil: ikke svar to ganger
                s.start()
            }
            ark = nil
            let felt = URLComponents(url: svar, resolvingAgainstBaseURL: false)?.queryItems ?? []
            func verdi(_ n: String) -> String? { felt.first { $0.name == n }?.value }
            guard verdi("state") == merke, let kode = verdi("code") else {
                throw Feil(kode: verdi("error") ?? "ukjent svar", mistet: false)
            }
            lister = .henter
            _ = try await bytt(["grant_type": "authorization_code", "code": kode, "redirect_uri": Self.adresse.absoluteString,
                                "client_id": klient, "code_verifier": hemmelig], profil)
            await hentLister()
        } catch {
            ark = nil
            if (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin || erAvbrutt(error) { lister = .loggInn; return }
            let kode = (error as? Feil)?.kode ?? hjemFeilkode(error)
            lister = .feil("Innloggingen hos Spotify feilet (\(kode))")
            Feillogg.logg("vegg.spotify.innlogging", kode)
        }
    }

    /// Bare spillelistene for profilen som vises
    func loggUtLister() {
        let profil = Vegg.shared.profil
        nøkler[profil] = nil
        Self.lagre(nil, "lister." + profil)
        lister = .loggInn
    }

    /// Når Hjemme logges ut
    func loggUt() {
        fjern?.disconnect()
        nøkler = [:]
        for k in ["app"] + Vegg.profiler.map({ "lister." + $0 }) { Self.lagre(nil, k) }
        UserDefaults.standard.removeObject(forKey: "spotify.laat")
        try? FileManager.default.removeItem(at: Self.omslagsfil)
        laat = nil; omslag = nil; omslagFor = nil; lister = .loggInn; melding = nil
    }

    private static func tilfeldig(_ n: Int) -> String {
        let tegn = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789")
        var g = SystemRandomNumberGenerator()
        return String((0..<n).map { _ in tegn.randomElement(using: &g)! })
    }
    private static func base64(_ d: Data) -> String {
        d.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    // MARK: Nøkkelringen

    private static func plass(_ navn: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.hjem.spotify", kSecAttrAccount as String: navn]
    }
    private static func lagret(_ navn: String) -> String? {
        var q = plass(navn)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let d = ut as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    private static func lagre(_ verdi: String?, _ navn: String) {
        SecItemDelete(plass(navn) as CFDictionary)
        guard let verdi else { return }
        var q = plass(navn)
        q[kSecValueData as String] = Data(verdi.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(q as CFDictionary, nil)
        if status != errSecSuccess { Feillogg.logg("vegg.spotify.nokkel", "Fikk ikke lagret innloggingen (\(status))") }
    }
}

extension SpotifyStyrer: SPTAppRemoteDelegate, SPTAppRemotePlayerStateDelegate, ASWebAuthenticationPresentationContextProviding {
    nonisolated func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) { Task { @MainActor in koblet() } }
    // Mislykket forsøk betyr som regel at Spotify sover. Det er ikke en feil: Spill vekker den.
    nonisolated func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: (any Error)?) { Task { @MainActor in frakoblet() } }
    nonisolated func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: (any Error)?) { Task { @MainActor in frakoblet() } }

    nonisolated func playerStateDidChange(_ t: any SPTAppRemotePlayerState) {
        let ny = Laat(uri: t.track.uri, navn: t.track.name, artist: t.track.artist.name, lengde: Double(t.track.duration) / 1000)
        let på = !t.isPaused, p = Double(t.playbackPosition) / 1000
        nonisolated(unsafe) let spor = t.track
        Task { @MainActor in vis(ny, spiller: på, posisjon: p, spor: spor) }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scener = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scener.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}

// MARK: Flisa

struct SpotifyFlis: View {
    let flis: VeggFlis
    @ObservedObject private var spotify = SpotifyStyrer.shared
    @State private var visLister = false
    private var blekk: Color { flis.tradisjonell ? .primary : .white }
    private var motsatt: Color { flis.tradisjonell ? Color(.systemBackground) : .black }

    private var lav: Bool { flis.h == 1 }

    var body: some View {
        Flis(tittel: nil, ikon: nil, farger: VeggFarge.spotify) {
            let tittel = FlisTittel(flis)
            if tittel.vis {
                HStack {
                    Label((tittel.tekst ?? "Spotify").uppercased(), systemImage: tittel.ikon ?? "music.note")
                        .font(.footnote.weight(.bold)).foregroundStyle(tittel.farge ?? .secondary)
                    Spacer(minLength: 0)
                    listeknapp
                }
            } else {
                // Uten tittel ligger knappen oppå, i samme hjørne
                Color.clear.frame(maxWidth: .infinity).frame(height: 0).overlay(alignment: .topTrailing) { listeknapp.padding(.trailing, 2) }
                    .padding(.bottom, -8).zIndex(1)
            }
            if spotify.klient == nil {
                Text("Koblingen til Spotify er ikke satt opp ennå.").font(.title3).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if lav {
                HStack(spacing: 12) {
                    omslag.frame(maxWidth: 110)
                    VStack(alignment: .leading, spacing: 4) {
                        tekst.frame(maxHeight: .infinity, alignment: .leading)
                        knapper
                    }
                }
            } else {
                omslag.frame(maxWidth: .infinity, minHeight: 50, maxHeight: .infinity)
                tekst.frame(maxWidth: .infinity, alignment: .leading)
                framdrift
                knapper
            }
        }
        .dynamicTypeSize(.large)
        .task { await spotify.hold() }
        .sheet(isPresented: $visLister) { SpotifyLister() }
    }

    @ViewBuilder private var listeknapp: some View {
        if spotify.klient != nil, !(lav && flis.b == 1) {
            Button { visLister = true } label: {
                Image(systemName: "music.note.list").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(blekk)
            .accessibilityLabel("Spillelister")
            .padding(-12)
        }
    }

    private var omslag: some View {
        Group {
            if let bilde = spotify.omslag, spotify.laat != nil {
                Image(uiImage: bilde).resizable()
            } else {
                Rectangle().fill(blekk.opacity(0.12))
                    .overlay { Image(systemName: "music.note").font(.largeTitle).foregroundStyle(blekk.opacity(0.5)) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 10))
        .accessibilityHidden(true)
    }

    /// Lange titler får mindre skrift i stedet for å kuttes
    private var tekst: some View {
        let navn = spotify.laat?.navn ?? "Trykk på Spill", under = spotify.melding ?? spotify.laat?.artist ?? ""
        let grå = spotify.melding == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange)
        return ViewThatFits(in: .vertical) {
            ForEach(lav ? [Font.headline, .subheadline, .footnote, .caption2] : [Font.title2, .title3, .headline, .footnote], id: \.self) { f in
                VStack(alignment: .leading, spacing: 0) {
                    Text(navn).font(f.weight(.bold))
                    if !under.isEmpty { Text(under).font(lav ? .footnote : .subheadline).foregroundStyle(grå) }
                }
            }
        }
        .frame(maxHeight: lav ? .infinity : 76)
        .foregroundStyle(blekk)
        .accessibilityElement(children: .combine)
    }

    private var framdrift: some View {
        TimelineView(.periodic(from: .now, by: spotify.spiller ? 1 : 3600)) { tid in
            let lengde = spotify.laat?.lengde ?? 0
            Capsule().fill(blekk.opacity(0.25))
                .overlay(alignment: .leading) {
                    GeometryReader { g in Capsule().fill(blekk).frame(width: lengde > 0 ? g.size.width * spotify.nå(tid.date) / lengde : 0) }
                }
        }
        .frame(height: 5)
        .accessibilityHidden(true)
    }

    private var knapper: some View {
        HStack(spacing: lav ? 6 : 18) {
            knapp("backward.fill", "Forrige") { spotify.forrige() }
            Button { spotify.spillEllerPause() } label: {
                ZStack {
                    Circle().fill(blekk)
                    if spotify.venter {
                        ProgressView().tint(motsatt)
                    } else {
                        Image(systemName: spotify.spiller ? "pause.fill" : "play.fill").font(lav ? .title3 : .title2)
                            .foregroundStyle(motsatt)
                    }
                }
                .frame(width: lav ? 46 : 58, height: lav ? 46 : 58)
                .contentShape(.circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spotify.spiller ? "Pause" : "Spill")
            knapp("forward.fill", "Neste") { spotify.neste() }
        }
        .frame(maxWidth: .infinity, alignment: lav ? .leading : .center)
        .disabled(spotify.venter)
    }

    private func knapp(_ symbol: String, _ navn: String, _ gjør: @escaping () -> Void) -> some View {
        Button(action: gjør) { Image(systemName: symbol).font(.title3).frame(width: 46, height: 46).contentShape(.rect) }
            .buttonStyle(.plain)
            .foregroundStyle(blekk)
            .accessibilityLabel(navn)
    }
}

/// Spillelistene til profilen som vises. Trykk spiller lista.
struct SpotifyLister: View {
    @ObservedObject private var spotify = SpotifyStyrer.shared
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            List {
                switch spotify.lister {
                case .loggInn:
                    Section {
                        Button { Task { await spotify.loggInn() } } label: { KnappEtikett(tekst: "Logg inn", symbol: "person.crop.circle", fyll: true) }
                            .buttonStyle(.borderedProminent)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets())
                    } footer: {
                        Text("Logg inn hos Spotify for å se spillelistene til \(ProfilUtseende.navn(Vegg.shared.profil)).")
                    }
                case .henter:
                    HStack { ProgressView(); Text("Henter spillelistene").foregroundStyle(.secondary) }
                case .feil(let f):
                    Label(f, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await spotify.hentLister() } }
                case .klar(let alle):
                    Section {
                        if alle.isEmpty { Text("Ingen spillelister ennå.").foregroundStyle(.secondary) }
                        ForEach(alle) { l in
                            Button { spotify.spill(l.uri); lukk() } label: { rad(l) }.buttonStyle(.plain)
                        }
                    }
                    Section { Button("Logg ut av Spotify", systemImage: "rectangle.portrait.and.arrow.right") { spotify.loggUtLister() } }
                }
            }
            .refreshable { await spotify.hentLister() }
            .navigationTitle("Spillelister")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
            .task { await spotify.hentLister() }
        }
    }

    private func rad(_ l: SpotifyStyrer.Spilleliste) -> some View {
        HStack(spacing: 12) {
            AsyncImage(url: l.bilde) { $0.resizable().aspectRatio(contentMode: .fit) } placeholder: { Color.secondary.opacity(0.2) }
                .frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(l.navn)
                if let n = l.antall { Text(n == 1 ? "1 låt" : "\(n) låter").font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            Image(systemName: "play.fill").foregroundStyle(.tint).accessibilityHidden(true)
        }
        .contentShape(.rect)
    }
}
