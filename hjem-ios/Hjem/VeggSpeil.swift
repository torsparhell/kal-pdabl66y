import Combine
import Felles
import SwiftUI

// iPad-veggen på den indre skjermen til iPhone Duo (Tor 28.12.2026): den samme VeggView, tegnet i iPadens mål og krympet.
// Lag aldri en egen iPhone-utgave av veggen. Alt nytt på veggen kommer med her av seg selv.

extension EnvironmentValues {
    /// Hvor mye veggen er krympet. 1 på iPaden.
    @Entry var veggSkala: CGFloat = 1
}

struct VeggSpeil: View {
    var innstillinger: () -> Void
    @ObservedObject private var synk = VeggSynk.shared

    var body: some View {
        GeometryReader { g in
            let mål = synk.skjerm
            let skala = max(0.1, min(g.size.width / mål.width, g.size.height / mål.height))
            VeggValg(innstillinger: innstillinger)
                .environment(\.veggSkala, skala)
                .dynamicTypeSize(.large)
                .frame(width: mål.width, height: mål.height)
                .clipped()
                .scaleEffect(skala)
                .frame(width: g.size.width, height: g.size.height)
        }
        // Sidene holdes unna kamera og statuslinje; oppe og nede trengs hele høyden
        .ignoresSafeArea(.container, edges: .vertical)
        .background { Color(.systemGroupedBackground).ignoresSafeArea() }
        .overlay(alignment: .bottom) { AngreBobler() }
        .statusBarHidden(true)
    }
}

/// Holder veggen lik på iPaden og iPhone Duo: fliser, plass, størrelse og valg i hver flis, for «Nær» og «Borte» og begge
/// profilene, og åpning, besøk og profilenes utseende. Ligger i hjem_innstillinger (id «hjem.vegg.…»), og endringer kommer
/// med sanntid. Hva som er framme akkurat nå (Nær/Borte og profil) er hver skjerm sitt.
/// iPaden er fasit: bare den legger inn første utgave, så telefonen aldri skriver over veggen med standarden.
@MainActor
final class VeggSynk: ObservableObject {
    static let shared = VeggSynk()
    private static let utseendeNøkkel = "hjem.vegg.utseende", skjermNøkkel = "hjem.vegg.skjerm"
    private static var nøkler: [String] { Vegg.alleNøkler + [utseendeNøkkel, skjermNøkkel] }
    private static let utseendeValg = [Apning.nøkkel] + Vegg.profiler.flatMap { p in ["navn", "ikon", "farge"].map { "profil.\(p).\($0)" } }

    private struct Skjerm: Codable, Equatable { var b: Double; var h: Double }
    private struct Pakke<T: Codable>: Codable { var v: T; var fra: String }
    private struct Avsender: Decodable { var fra: String }

    /// iPadens mål i punkter. Til den har meldt fra: iPad 9. generasjon liggende.
    @Published private(set) var skjerm = CGSize(width: 1080, height: 810)

    private let enhet: String = {
        if let e = UserDefaults.standard.string(forKey: "hjem.vegg.enhet") { return e }
        let e = UUID().uuidString
        UserDefaults.standard.set(e, forKey: "hjem.vegg.enhet")
        return e
    }()
    private var venter: Task<Void, Never>?
    private var sender = false
    /// Teller sendinger: en henting som gikk samtidig, kan ha lest det gamle
    private var sendt = 0
    /// Rader fra en nyere versjon som ikke lot seg lese her. De skrives aldri over.
    private var ukjente: Set<String> = []
    private var avvist = false
    private var bruker = false
    private var lytter: AnyCancellable?
    /// Forbindelsen som er i gang, og om serveren har svart på siste livstegn
    private var forbindelse: URLSessionWebSocketTask?
    private var harSvart = true
    /// Endringer kommer av seg selv nå, så det trengs ikke å spørres
    var direkte: Bool { forbindelse != nil }

    private var erVeggskjerm: Bool { UIDevice.current.userInterfaceIdiom == .pad && Store.shared.erFastVegg }

    private init() {
        if let d = UserDefaults.standard.data(forKey: Self.skjermNøkkel), let s = try? JSONDecoder().decode(Skjerm.self, from: d) {
            skjerm = CGSize(width: s.b, height: s.h)
        }
        // Åpning og profilenes navn, ikon og farge lagres rett i UserDefaults fra flere skjermer
        lytter = NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self, !self.bruker, let sist = self.sist(Self.utseendeNøkkel), sist != self.lokal(Self.utseendeNøkkel) else { return }
                    self.endret()
                }
            }
    }

    // MARK: Det som ligger her

    private static func tekst(_ v: some Encodable) -> String? {
        let k = JSONEncoder()
        k.outputFormatting = .sortedKeys
        return (try? k.encode(v)).flatMap { String(data: $0, encoding: .utf8) }
    }

    private func delt(_ fliser: [VeggFlis]) -> [VeggFlis] {
        fliser.map { f in
            guard f.type == .bilder, let a = f.album else { return f }
            var ny = f
            ny.album = Album.delt(a)
            return ny
        }
    }

    private func utseende() -> [String: String] {
        var ut: [String: String] = ["besok": Naerhet.shared.besøk ? "1" : "0"]
        for n in Self.utseendeValg { ut[n] = UserDefaults.standard.string(forKey: n) }
        return ut
    }

    /// Verdien som tekst med fast rekkefølge, så to utgaver kan sammenlignes
    private func lokal(_ n: String) -> String? {
        switch n {
        case Self.utseendeNøkkel: Self.tekst(utseende())
        case Self.skjermNøkkel: Self.tekst(Skjerm(b: skjerm.width, h: skjerm.height))
        default: Self.tekst(delt(Vegg.shared.fliser(for: n)))
        }
    }

    /// Det begge skjermene sist var enige om. Er det som ligger her noe annet, er det en endring som skal sendes.
    private func sist(_ n: String) -> String? { UserDefaults.standard.string(forKey: "synk." + n) }
    private func settSist(_ n: String, _ t: String?) {
        if sist(n) != t { UserDefaults.standard.set(t, forKey: "synk." + n) }
    }

    // MARK: Ut

    /// iPaden melder målet sitt når det endrer seg
    func meldSkjerm(_ s: CGSize) {
        guard erVeggskjerm, s.width > 300, s.height > 300, s != skjerm else { return }
        skjerm = s
        lagreSkjerm()
        endret()
    }

    private func lagreSkjerm() {
        UserDefaults.standard.set(try? JSONEncoder().encode(Skjerm(b: skjerm.width, h: skjerm.height)), forKey: Self.skjermNøkkel)
    }

    /// Noe på veggen er endret her. Flere endringer på rappen sendes samlet.
    func endret() {
        guard !bruker else { return }
        venter?.cancel()
        venter = Task {
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            // Egen oppgave: en ny endring skal ikke avbryte en sending som er i gang
            Task { await send() }
        }
    }

    /// Sender det som er endret her. Feiler det, blir det liggende og sendes ved neste henting.
    private func send(første: Set<String> = []) async {
        guard !sender, !avvist, API.shared.isLoggedIn else { return }
        sender = true
        defer { sender = false }
        var nye = første
        while let n = Self.nøkler.first(where: { n in
            !ukjente.contains(n) && (nye.contains(n) || (sist(n) != nil && sist(n) != lokal(n)))
        }) {
            nye.remove(n)
            guard let t = lokal(n), let v = try? JSONSerialization.jsonObject(with: Data(t.utf8)) else { return }
            do {
                let body = try JSONSerialization.data(withJSONObject: ["id": n, "data": ["v": v, "fra": enhet], "updated_at": Dato.iso()])
                sendt += 1
                try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                          body: body, prefer: "resolution=merge-duplicates,return=minimal")
                sendt += 1
                settSist(n, t)
            } catch {
                meld(error, "sending")
                return
            }
        }
    }

    private func meld(_ error: Error, _ hvor: String) {
        guard !erAvbrutt(error), !(error is URLError) else { return }
        if case APIError.http(let kode, _) = error, kode == 401 || kode == 403 { avvist = true }   // en annen konto enn Tors
        Feillogg.logg("vegg.synk.\(hvor)", "\(error)")
    }

    // MARK: Inn

    /// Den faste runden: med direkte forbindelse sendes bare det som eventuelt ligger igjen
    func oppdater() async {
        if direkte { await send(); await RNBro.shared.send() } else { await hent() }
    }

    private func hent() async {
        guard !avvist, API.shared.isLoggedIn else { return }
        await ProveData.shared.hent()
        let nr = sendt
        do {
            let rader = try await API.shared.hent([Innstilling].self, "hjem_innstillinger", query: [
                URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "id", value: "like.hjem.vegg.*"),
            ])
            guard nr == sendt else { return }
            for r in rader { ta(r.id, r.data.raw) }
            let finnes = Set(rader.map(\.id))
            await send(første: erVeggskjerm ? Set(Self.nøkler).subtracting(finnes) : [])
        } catch {
            meld(error, "henting")
        }
    }

    // MARK: Sanntid

    /// Hører på endringer så lenge veggen vises, og kobler til på nytt når forbindelsen ryker. Egen forbindelse og ikke
    /// FeiringLive i felles/: en endring der bygger alle appene.
    func lytt() async {
        var vent = 2.0
        while !Task.isCancelled {
            let varKoblet = await lyttEnGang()
            vent = varKoblet ? 2 : min(vent * 2, 60)
            try? await Task.sleep(for: .seconds(vent))
        }
    }

    private func lyttEnGang() async -> Bool {
        guard !avvist, let nøkkel = try? await API.shared.token(),
              var c = URLComponents(url: Config.url, resolvingAgainstBaseURL: false) else { return false }
        c.scheme = "wss"
        c.path = "/realtime/v1/websocket"
        c.queryItems = [URLQueryItem(name: "apikey", value: Config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let url = c.url else { return false }
        let ws = URLSession.shared.webSocketTask(with: url)
        ws.resume()
        let emne = "realtime:vegg"
        let config: [String: Any] = ["broadcast": ["self": false], "presence": ["key": ""],
                                     "postgres_changes": [["event": "*", "schema": "public", "table": "hjem_innstillinger"]]]
        Self.sendTil(ws, ["topic": emne, "event": "phx_join", "payload": ["config": config, "access_token": nøkkel], "ref": "1"])
        harSvart = true
        let hjerte = Task {
            // Innloggingen varer en time: etter 45 minutter kobles det til på nytt med en fersk
            for runde in 1...108 {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled else { return }
                // Ikke noe svar på forrige livstegn: forbindelsen er død selv om den ser åpen ut
                guard harSvart else { break }
                harSvart = false
                Self.sendTil(ws, ["topic": "phoenix", "event": "heartbeat", "payload": [String: Any](), "ref": "h\(runde)"])
            }
            ws.cancel(with: .goingAway, reason: nil)
        }
        defer {
            hjerte.cancel()
            ws.cancel(with: .goingAway, reason: nil)
            if forbindelse === ws { forbindelse = nil }
        }
        var koblet = false
        return await withTaskCancellationHandler {
            while !Task.isCancelled, let m = try? await ws.receive() {
                guard case .string(let s) = m,
                      let o = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any],
                      let tema = o["topic"] as? String, let hva = o["event"] as? String else { continue }
                harSvart = true
                guard tema == emne else { continue }
                let payload = o["payload"] as? [String: Any] ?? [:]
                switch hva {
                case "phx_reply":
                    guard payload["status"] as? String == "ok" else { avvistSanntid(payload); return koblet }
                    koblet = true
                case "phx_error", "phx_close": return koblet
                case "system":
                    // Først nå er tabellen med
                    guard payload["status"] as? String == "ok" else { avvistSanntid(payload); return false }
                    sanntidFeil = nil
                    if forbindelse !== ws {
                        forbindelse = ws
                        Task { await hent() }   // det som skjedde mens vi ikke hørte
                    }
                case "postgres_changes":
                    let data = payload["data"] as? [String: Any]
                    // En slettet rad har bare id-en, i «old_record»
                    if data?["type"] as? String == "DELETE" {
                        if let id = (data?["old_record"] as? [String: Any])?["id"] as? String { RNBro.shared.slettet(id) }
                        continue
                    }
                    guard let rad = data?["record"] as? [String: Any] else { continue }
                    motta(rad: rad)
                default: break
                }
            }
            return koblet
        } onCancel: {
            ws.cancel(with: .goingAway, reason: nil)
        }
    }

    /// Serveren sa nei til direkte forbindelse: endringer kommer da bare ved den faste hentingen. Logges én gang per svar.
    private var sanntidFeil: String?
    private func avvistSanntid(_ p: [String: Any]) {
        let svar = p["response"] as? [String: Any]
        let tekst = String((p["message"] as? String ?? svar?["reason"] as? String ?? "uten forklaring").prefix(200))
        guard tekst != sanntidFeil else { return }
        sanntidFeil = tekst
        Feillogg.logg("vegg.sanntid", "Direkte forbindelse avvist: \(tekst)")
    }

    private nonisolated static func sendTil(_ ws: URLSessionWebSocketTask, _ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o) else { return }
        ws.send(.string(String(decoding: d, as: UTF8.self))) { feil in if feil != nil { ws.cancel(with: .goingAway, reason: nil) } }
    }

    /// En rad fra sanntid
    private func motta(rad: [String: Any]) {
        if rad["id"] as? String == SpotifyStyrer.rad, let data = rad["data"],
           let raw = try? JSONSerialization.data(withJSONObject: data) { SpotifyStyrer.shared.ta(raw); return }
        if let id = rad["id"] as? String, id.hasPrefix("hjem.prove"), let data = rad["data"],
           let raw = try? JSONSerialization.data(withJSONObject: data) { ProveData.shared.ta(id, raw, tid: rad["updated_at"] as? String); return }
        guard let id = rad["id"] as? String, id.hasPrefix("hjem.vegg."), let data = rad["data"],
              let raw = try? JSONSerialization.data(withJSONObject: data),
              (try? JSONDecoder().decode(Avsender.self, from: raw))?.fra != enhet else { return }
        ta(id, raw)
    }

    private func ta(_ n: String, _ raw: Data) {
        guard Self.nøkler.contains(n) else { return }
        // Endret her og ikke sendt ennå: den endringen er nyest og går ut
        let her = lokal(n)
        if let s = sist(n), s != her { return }
        bruker = true
        defer { bruker = false }
        func pakke<T: Codable>(_ t: T.Type) -> T? {
            let p = try? JSONDecoder().decode(Pakke<T>.self, from: raw)
            if p == nil { ukjente.insert(n) } else { ukjente.remove(n) }
            return p?.v
        }
        switch n {
        case Self.utseendeNøkkel:
            guard let nytt = pakke([String: String].self) else { return }
            if Self.tekst(nytt) != her {
                for k in Self.utseendeValg where UserDefaults.standard.string(forKey: k) != nytt[k] {
                    UserDefaults.standard.set(nytt[k], forKey: k)
                }
                let besøk = nytt["besok"] == "1"
                if Naerhet.shared.besøk != besøk { Naerhet.shared.besøk = besøk }
                objectWillChange.send()
            }
        case Self.skjermNøkkel:
            guard let s = pakke(Skjerm.self) else { return }
            // Bare iPaden vet målet sitt
            if !erVeggskjerm, s.b > 300, s.h > 300 { skjerm = CGSize(width: s.b, height: s.h); lagreSkjerm() }
        default:
            guard var nye = pakke([VeggFlis].self) else { return }
            if Self.tekst(nye) != her {
                // Samme album som før: behold denne enhetens egen id
                if let i = nye.firstIndex(where: { $0.type == .bilder }), let a = nye[i].album,
                   let gammelt = Vegg.shared.fliser(for: n).first(where: { $0.type == .bilder })?.album, Album.delt(gammelt) == a {
                    nye[i].album = gammelt
                }
                Vegg.shared.bruk(nye, for: n)
            }
        }
        settSist(n, lokal(n))
    }
}
