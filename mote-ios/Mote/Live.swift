import Foundation
import SwiftUI

/// Live (Tor 9.12.2026): Supabase Realtime skyver beskjed til appen med en gang en rad i `mote_moter`,
/// `mote_saker`, `mote_dokumenter` eller `referat_sessions` (opptak) endres – fra telefonen, Macen, artefakten eller Claude.
/// Appen henter da bare det ene møtet på nytt med vanlige databaseoppslag. Ingen KI, ingen tolking av dokumenter.
@MainActor
final class Live {
    static let shared = Live()

    private weak var store: Store?
    private var ws: URLSessionWebSocketTask?
    private var ref = 0
    private var aktiv = false
    private var kobler = false
    private var harVaertKoblet = false
    private var forsok = 0
    private var hjerte: Task<Void, Never>?
    private var nyNokkel: Task<Void, Never>?
    private var samle: [String: Task<Void, Never>] = [:]   // flere raske endringer i samme møte gir én henting
    /// Sist noe kom fra Realtime (også svar på hjerteslag). Står det stille, er forbindelsen halvdød (feiljakt gj-36).
    private var sistHort = Date()
    /// ref-en til phx_join, så bare svaret på den (ikke på ny innloggingsnøkkel) gir full henting
    private var joinRef: String?
    private static let topic = "realtime:mote"
    /// Forbindelsen står og har svart det siste minuttet – da skyver Realtime endringene, og ingen trenger å spørre (gk-mote-2-14)
    var erTilkoblet: Bool { aktiv && ws != nil && Date().timeIntervalSince(sistHort) < 60 }

    /// Kobler til (gjør ingenting hvis forbindelsen allerede står)
    func start(_ store: Store) {
        self.store = store
        aktiv = true
        kobleTil()
    }

    /// iPhone i bakgrunnen: steng forbindelsen. Den åpnes igjen, og alt hentes på nytt, når appen blir aktiv.
    func stopp() {
        aktiv = false
        steng()
    }

    private func steng() {
        hjerte?.cancel(); nyNokkel?.cancel()
        ws?.cancel(with: .goingAway, reason: nil)
        ws = nil
    }

    private func kobleTil() {
        guard aktiv, ws == nil, !kobler else { return }
        kobler = true
        Task {
            defer { kobler = false }
            guard let token = try? await API.shared.token(),
                  var c = URLComponents(url: Config.url, resolvingAgainstBaseURL: false) else { nyttForsok(); return }
            c.scheme = "wss"
            c.path = "/realtime/v1/websocket"
            c.queryItems = [URLQueryItem(name: "apikey", value: Config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
            guard aktiv, let url = c.url else { return }
            let t = URLSession.shared.webSocketTask(with: url)
            ws = t
            t.resume()
            lytt(t)
            let tabeller = ["mote_moter", "mote_saker", "mote_dokumenter", "referat_sessions"]
            let config: [String: Any] = ["broadcast": ["self": false], "presence": ["key": ""],
                                         "postgres_changes": tabeller.map { ["event": "*", "schema": "public", "table": $0] }]
            let payload: [String: Any] = ["config": config, "access_token": token]
            joinRef = send(["topic": Self.topic, "event": "phx_join", "payload": payload])
            sistHort = Date()
            hjerte = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(25))
                    guard !Task.isCancelled, let self else { return }
                    // To hjerteslag uten svar: koble til på nytt (henter alt når den er tilbake)
                    if Date().timeIntervalSince(self.sistHort) > 70 { self.brudd(); return }
                    self.send(["topic": "phoenix", "event": "heartbeat", "payload": [String: Any]()])
                }
            }
            // Innloggingsnøkkelen varer en time – gi Realtime en ny før den går ut
            nyNokkel = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(15 * 60))
                    if let tk = try? await API.shared.token() {
                        self?.send(["topic": Self.topic, "event": "access_token", "payload": ["access_token": tk]])
                    }
                }
            }
        }
    }

    @discardableResult
    private func send(_ melding: [String: Any]) -> String? {
        guard let ws else { return nil }
        ref += 1
        let r = String(ref)
        var m = melding
        m["ref"] = r
        if m["topic"] as? String == Self.topic { m["join_ref"] = "1" }
        guard let d = try? JSONSerialization.data(withJSONObject: m), let s = String(data: d, encoding: .utf8) else { return nil }
        // Sendefeil betyr at forbindelsen er borte: koble til på nytt i stedet for å late som ingenting
        ws.send(.string(s)) { [weak self] feil in
            guard feil != nil else { return }
            Task { @MainActor in if let self, self.ws === ws { self.brudd() } }
        }
        return r
    }

    private func lytt(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] r in
            Task { @MainActor in
                guard let self, self.ws === t else { return }
                switch r {
                case .failure:
                    self.brudd()
                case .success(let m):
                    switch m {
                    case .string(let s): self.behandle(s)
                    case .data(let d): self.behandle(String(decoding: d, as: UTF8.self))
                    @unknown default: break
                    }
                    self.lytt(t)
                }
            }
        }
    }

    private func brudd() {
        steng()
        nyttForsok()
    }

    /// Prøver igjen etter 2, 4, 8 … sekunder (høyst 30)
    private func nyttForsok() {
        guard aktiv else { return }
        forsok += 1
        let vent = min(30, 1 << min(forsok, 5))
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(vent))
            self?.kobleTil()
        }
    }

    private func behandle(_ tekst: String) {
        sistHort = Date()
        guard let d = tekst.data(using: .utf8),
              let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let event = o["event"] as? String else { return }
        let payload = o["payload"] as? [String: Any] ?? [:]
        switch event {
        case "phx_reply" where o["topic"] as? String == Self.topic:
            // Svar på ny innloggingsnøkkel o.l.: bare feil betyr noe (feiljakt mote-live-hjerteslag)
            if (o["ref"] as? String) != joinRef {
                if let st = payload["status"] as? String, st != "ok" { brudd() }
                return
            }
            if payload["status"] as? String == "ok" {
                forsok = 0
                // Kom vi tilbake etter et brudd, kan vi ha gått glipp av endringer – hent alt på nytt
                if harVaertKoblet { Task { await store?.oppfriskAlt(); await OpptakStore.shared.hent() } }
                harVaertKoblet = true
            } else {
                brudd()
            }
        case "phx_error", "phx_close":
            brudd()
        case "system" where payload["status"] as? String == "error":
            brudd()
        case "postgres_changes":
            guard let data = payload["data"] as? [String: Any], let tabell = data["table"] as? String else { return }
            let rad = (data["record"] as? [String: Any]).flatMap { $0.isEmpty ? nil : $0 } ?? (data["old_record"] as? [String: Any]) ?? [:]
            if tabell == "referat_sessions" {
                // Opptak (Tor 9.12.2026): hent opptakene på nytt. Opptaket som tas opp på denne enheten nå, lagres
                // hvert par sekunder og kommer tilbake hit – det hopper vi over.
                let opptak = OpptakStore.shared
                if opptak.tarOpp, let id = rad["id"] as? String, id == opptak.aktivt?.id { return }
                opptakEndret()
                return
            }
            let moteId = tabell == "mote_moter" ? rad["id"] as? String : rad["mote_id"] as? String
            // Det denne enheten nettopp skrev selv (autolagring av notat eller standpunkt), kommer tilbake hit som
            // ekko. Da ventes det 8 s og slås sammen, så en hel skriveøkt blir én henting i stedet for én per
            // lagring (feiljakt 2026-12-22-yt-mote-8). Endringer fra andre hentes etter 0,4 s som før.
            let egen = (rad["id"] as? String).map { store?.skrevHer($0) ?? false } ?? false
            endret(moteId: moteId, moteliste: tabell == "mote_moter", egen: egen)
        default:
            break
        }
    }

    private func opptakEndret() {
        samle["opptak"]?.cancel()
        samle["opptak"] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            self?.samle["opptak"] = nil
            await OpptakStore.shared.hent()
        }
    }

    /// Møter der en endring fra andre venter på henting – et eget ekko skal ikke utsette den
    private var venterAndre: Set<String> = []
    private var venterListe: Set<String> = []

    private func endret(moteId: String?, moteliste: Bool, egen: Bool = false) {
        let nokkel = moteId ?? "*"
        if !egen { venterAndre.insert(nokkel) }
        if moteliste { venterListe.insert(nokkel) }
        let vent = venterAndre.contains(nokkel) ? 400 : 8000
        samle[nokkel]?.cancel()
        samle[nokkel] = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(vent))
            guard !Task.isCancelled, let self, let store = self.store else { return }
            self.samle[nokkel] = nil
            self.venterAndre.remove(nokkel)
            let moteliste = self.venterListe.remove(nokkel) != nil
            if let moteId {
                if moteliste { await store.lastMoter(stille: true) }
                await store.oppfrisk(moteId)
            } else {
                await store.oppfriskAlt(tving: true)   // slettet rad uten møte-ID: hent det som er åpent
            }
        }
    }
}

/// Notatfeltene følger med når teksten endres et annet sted (Live, Tor 9.12.2026).
/// Har du skrevet noe som ikke er lagret ennå, beholdes det du skrev.
private struct FolgServer: ViewModifier {
    let server: String
    @Binding var tekst: String
    var nokkel: String? = nil
    @State private var sist: String?

    func body(content: Content) -> some View {
        content
            .onAppear { if sist == nil { sist = server } }
            .onChange(of: server) { gammel, ny in
                let forrige = sist ?? gammel
                if tekst == forrige {
                    tekst = ny
                    if let nokkel { Flettegrunnlag.glem(nokkel) }
                } else if tekst != ny, let nokkel {
                    // Han skriver, og teksten kom endret fra serveren imens: det han har i feltet bygger fortsatt på
                    // den forrige teksten. Lagringen fletter mot den, så det nye fra den andre enheten ikke blir slettet.
                    Flettegrunnlag.husk(nokkel, byggerPa: forrige, serverNa: ny)
                }
                sist = ny
            }
    }
}

extension View {
    /// `nokkel` er «tabell:id:felt» for felt som flettes på serveren (Store.fletteNokkel)
    func folgServer(_ server: String, tekst: Binding<String>, nokkel: String? = nil) -> some View {
        modifier(FolgServer(server: server, tekst: tekst, nokkel: nokkel))
    }
}

/// Fletting av notater (Tor 26.12.2026: «Ny tekst skal begge legges til, sletting eller endring av tekst skal synke»).
/// Hver lagring sender teksten den bygde på (basis) sammen med den nye, og databasen fletter (mote_flett_tekst).
/// Vanligvis er basis det som sto i appen rett før endringen. Unntaket huskes her: et felt han skriver i mens
/// teksten endres fra serveren, bygger på den forrige teksten til det er lagret.
@MainActor
enum Flettegrunnlag {
    private static var apne: [String: (byggerPa: String, serverNa: String)] = [:]

    static func husk(_ nokkel: String, byggerPa: String, serverNa: String) {
        apne[nokkel] = (apne[nokkel]?.byggerPa ?? byggerPa, serverNa)
    }
    static func glem(_ nokkel: String) { apne[nokkel] = nil }
    /// Teksten feltet bygger på – bare når appen fortsatt har den teksten feltet lot være å ta imot
    static func ta(_ nokkel: String, appenHar: String) -> String? {
        guard let g = apne.removeValue(forKey: nokkel), g.serverNa == appenHar else { return nil }
        return g.byggerPa
    }

    /// Hvor markøren skal stå når teksten i et felt byttes ut: samme sted i det han ser. Er det kommet tekst foran
    /// markøren, flytter den seg like langt, så den ikke hopper inn i en annen linje (lengder i UTF-16, som feltene).
    nonisolated static func markor(_ plass: Int, gammel: String, ny: String) -> Int {
        let g = Array(gammel.utf16), n = Array(ny.utf16)
        let plass = max(0, min(plass, g.count))
        var foran = 0
        while foran < g.count, foran < n.count, g[foran] == n[foran] { foran += 1 }
        if plass <= foran { return min(plass, n.count) }
        var bak = 0
        while bak < g.count - foran, bak < n.count - foran, g[g.count - 1 - bak] == n[n.count - 1 - bak] { bak += 1 }
        if plass >= g.count - bak { return n.count - (g.count - plass) }
        return min(plass, n.count)
    }
}
