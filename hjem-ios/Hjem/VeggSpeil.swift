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
        // Tastaturet legger seg over veggen: ellers ble hele veggen krympet til halv størrelse når han skrev (Tor 28.12.2026)
        .ignoresSafeArea(.keyboard)
        .background { Color(.systemGroupedBackground).ignoresSafeArea() }
        .overlay(alignment: .bottom) { AngreBobler() }
        .statusBarHidden(true)
    }
}

/// Holder veggen lik på iPaden og iPhone Duo: fliser, plass, størrelse og valg i hver flis, for «Nær» og «Borte» og begge
/// profilene, og åpning, besøk og profilenes utseende. Ligger i hjem_innstillinger (id «hjem.vegg.…»), og endringer kommer
/// med sanntid. Hva som er framme akkurat nå (Nær/Borte og profil) er hver skjerm sitt.
/// Hver iPad har sin egen vegg (Vegger.swift); her synkes den som vises. iPaden er fasit: bare den legger inn første utgave,
/// så telefonen aldri skriver over veggen med standarden.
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
    /// Endret på en vegg telefonen har gått bort fra, og ikke sendt ennå: rad → verdien. Overlever at appen lukkes.
    private var parkert: [String: String] = UserDefaults.standard.dictionary(forKey: "hjem.vegger.parkert") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(parkert, forKey: "hjem.vegger.parkert") }
    }
    /// Rader fra en nyere versjon som ikke lot seg lese her. De skrives aldri over.
    private var ukjente: Set<String> = []
    private var avvist = false
    /// Radene iPaden skal legge inn for første gang. Står til de er skrevet.
    private var mangler: Set<String> = []
    private var bruker = false
    private var lytter: AnyCancellable?
    /// Forbindelsen som er i gang, og om serveren har svart på siste livstegn
    private var forbindelse: URLSessionWebSocketTask?
    private var harSvart = true
    /// Endringer kommer av seg selv nå, så det trengs ikke å spørres
    var direkte: Bool { forbindelse != nil }

    private var erVeggskjerm: Bool { UIDevice.current.userInterfaceIdiom == .pad && Store.shared.erFastVegg }

    private init() {
        if let d = UserDefaults.standard.data(forKey: Vegger.lokal(Self.skjermNøkkel)), let s = try? JSONDecoder().decode(Skjerm.self, from: d) {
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

    /// Raden på serveren. Utseendet er felles for alle veggene.
    private func rad(_ n: String) -> String { n == Self.utseendeNøkkel ? n : Vegger.shared.serverRad(n) }

    /// Det begge skjermene sist var enige om. Er det som ligger her noe annet, er det en endring som skal sendes.
    private func sist(_ n: String) -> String? { UserDefaults.standard.string(forKey: "synk." + rad(n)) }
    private func settSist(_ n: String, _ t: String?) {
        if sist(n) != t { UserDefaults.standard.set(t, forKey: "synk." + rad(n)) }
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
        UserDefaults.standard.set(try? JSONEncoder().encode(Skjerm(b: skjerm.width, h: skjerm.height)), forKey: Vegger.lokal(Self.skjermNøkkel))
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
        guard await sendParkert() else { return }
        mangler.formUnion(første)
        // En iPad som ikke er registrert ennå, har ingen egne rader å skrive i
        let nøkler = erVeggskjerm && Vegger.shared.vist == nil ? [Self.utseendeNøkkel] : Self.nøkler
        while let n = nøkler.first(where: { n in
            !ukjente.contains(rad(n)) && (mangler.contains(n) || (sist(n) != nil && sist(n) != lokal(n)))
        }) {
            guard let t = lokal(n) else { return }
            let id = rad(n)
            do {
                try await skriv(id, t)
                // Veggen kan være byttet imens: noter på raden som ble skrevet
                UserDefaults.standard.set(t, forKey: "synk." + id)
                mangler.remove(n)
            } catch {
                meld(error, "sending")
                return
            }
        }
    }

    private func skriv(_ id: String, _ t: String) async throws {
        let v = try JSONSerialization.jsonObject(with: Data(t.utf8), options: .fragmentsAllowed)
        let data = try JSONSerialization.data(withJSONObject: ["v": v, "fra": enhet])
        let body = try JSONSerialization.data(withJSONObject: ["id": id, "data": ["v": v, "fra": enhet], "updated_at": Dato.iso()])
        sendt += 1
        try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                  body: body, prefer: "resolution=merge-duplicates,return=minimal")
        sendt += 1
        Vegger.shared.ta(id, data)
    }

    // MARK: Flere vegger

    private func sendParkert() async -> Bool {
        while let (id, t) = parkert.first {
            // Veggen er slettet: da er det ingenting å endre
            if let v = VeggNokkel.tolk(id)?.vegg, Vegger.shared.alle[v] == nil { parkert[id] = nil; continue }
            do {
                try await skriv(id, t)
                if parkert[id] == t { parkert[id] = nil }
            } catch {
                meld(error, "sending")
                return false
            }
        }
        return true
    }

    static func fliser(_ raw: Data) -> [VeggFlis]? { try? JSONDecoder().decode(Pakke<[VeggFlis]>.self, from: raw).v }

    /// iPhone: vis en annen vegg. Det som er endret og ikke sendt på den forrige, sendes likevel.
    func bytt(til id: String) {
        guard !Vegger.erPad, Vegger.shared.alle[id] != nil, id != Vegger.shared.vist else { return }
        venter?.cancel()
        for n in Self.nøkler where n != Self.utseendeNøkkel {
            if let s = sist(n), let t = lokal(n), s != t { parkert[rad(n)] = t; settSist(n, t) }
        }
        bruker = true
        defer { bruker = false }
        Vegger.shared.sett(vist: id)
        Vegg.shared.lesPåNytt()
        skjerm = CGSize(width: 1080, height: 810)
        if let d = UserDefaults.standard.data(forKey: Vegger.lokal(Self.skjermNøkkel)), let s = try? JSONDecoder().decode(Skjerm.self, from: d) {
            skjerm = CGSize(width: s.b, height: s.h)
        }
        // Det serveren sist hadde, legges inn med en gang
        for n in Self.nøkler where n != Self.utseendeNøkkel { if parkert[rad(n)] == nil, let raw = Vegger.shared.rader[rad(n)] { bruk(n, raw) } }
        ProveData.shared.byttetVegg()
        RNBro.shared.meldTilstand()
        Task { await send() }
    }

    /// iPaden får sin egen vegg første gang den har nett. Den som fantes fra før, blir «Gang» og beholder alt.
    private func registrer() async {
        guard erVeggskjerm, RNBro.shared.lest else { return }
        let v = Vegger.shared
        if let id = v.vist {
            // Raden er slettet mens iPaden fortsatt henger her: legg den inn igjen
            if v.alle[id] == nil { v.registrert(id, .init(navn: UserDefaults.standard.string(forKey: "hjem.vegger.navn") ?? "iPad", laget: Dato.iso(), enhet: enhet)); sendInfo() }
            return
        }
        for _ in 0..<3 {
            let (id, info) = v.forslag(enhet: enhet)
            do {
                let verdi = try JSONSerialization.jsonObject(with: JSONEncoder().encode(info))
                let body = try JSONSerialization.data(withJSONObject: ["id": VeggNokkel.info(id), "data": ["v": verdi, "fra": enhet], "updated_at": Dato.iso()])
                let svar = try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id"), URLQueryItem(name: "select", value: "id")],
                                                     body: body, prefer: "resolution=ignore-duplicates,return=representation")
                // Tomt svar: en annen iPad tok den samme id-en akkurat nå. Er det ikke denne iPaden selv, prøves en ny.
                if (try JSONSerialization.jsonObject(with: svar) as? [Any])?.isEmpty != false, v.alle[id]?.enhet != enhet {
                    v.ta(VeggNokkel.info(id), try JSONSerialization.data(withJSONObject: ["v": ["navn": info.navn, "laget": info.laget, "enhet": "annen"]]))
                    continue
                }
                v.registrert(id, info)
                UserDefaults.standard.set(info.navn, forKey: "hjem.vegger.navn")
                // Endret på telefonen etter at iPaden sist var framme: det nyeste på de gamle radene følger med over
                if v.hadde {
                    for n in Self.nøkler where n != Self.utseendeNøkkel {
                        if let raw = v.rader[n], let før = UserDefaults.standard.string(forKey: "synk." + n), før == lokal(n) { bruk(n, raw) }
                    }
                }
                // Hadde iPaden en vegg fra før, beholder den alt. De gamle radene står urørt.
                if v.hadde { RNBro.shared.kopier(fra: nil, til: id, bareNye: true) }
                try await skriv(VeggNokkel.rad(ProveData.valgNøkkel, id), Self.tekst(v.hadde ? ProveData.shared.ipad : "vanlig") ?? "\"vanlig\"")
                ProveData.shared.byttetVegg()
                RNBro.shared.meldTilstand()
                return
            } catch {
                meld(error, "registrering")
                return
            }
        }
    }

    /// Navnet på veggen er endret
    func sendInfo() {
        guard let id = Vegger.shared.vist, let info = Vegger.shared.alle[id], let t = Self.tekst(info) else { return }
        UserDefaults.standard.set(info.navn, forKey: "hjem.vegger.navn")
        parkert[VeggNokkel.info(id)] = t
        Task { await send() }
    }

    /// Oppsettet på denne skjermen, til Angre
    struct Kopi { var fliser: [String: [VeggFlis]]; var rn: [String: Any]; var viser: String }
    func kopi() -> Kopi {
        Kopi(fliser: Dictionary(uniqueKeysWithValues: Vegg.alleNøkler.map { ($0, Vegg.shared.fliser(for: $0)) }),
             rn: RNBro.shared.oppsett(Vegger.shared.rnId), viser: ProveData.shared.ipad)
    }
    func legg(_ k: Kopi) {
        for (n, f) in k.fliser { Vegg.shared.bruk(f, for: n) }
        RNBro.shared.legg(k.rn, på: Vegger.shared.rnId)
        ProveData.shared.settIpad(k.viser)
        endret()
    }
    /// nil: tom vegg
    func startMed(_ id: String?) {
        let v = Vegger.shared
        var k = Kopi(fliser: [:], rn: [:], viser: id.map(v.viser) ?? ProveData.shared.ipad)
        let gammel = id.map { v.alle[$0]?.gammel == true } ?? false
        for n in Vegg.alleNøkler {
            guard let id else { k.fliser[n] = []; continue }
            k.fliser[n] = v.rader[gammel ? n : VeggNokkel.rad(n, id)].flatMap(Self.fliser)
        }
        k.rn = id == nil ? RNBro.shared.tomt() : RNBro.shared.oppsett(gammel ? nil : id)
        legg(k)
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
                URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "id", value: "like.hjem.vegg*"),
            ])
            guard nr == sendt else { return }
            Vegger.shared.hentet(Dictionary(rader.map { ($0.id, $0.data.raw) }, uniquingKeysWith: { a, _ in a }))
            await registrer()
            for r in rader { ta(r.id, r.data.raw) }
            let finnes = Set(rader.map(\.id))
            await send(første: erVeggskjerm ? Set(Self.nøkler.filter { !finnes.contains(rad($0)) }) : [])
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
        // Nøkkelen skal vare minst ti minutter, og forbindelsen fornyes før den går ut. Ellers avviste serveren den midt i
        // («Token has expired», app_feil 28.–29.12.2026)
        guard !avvist, let nøkkel = try? await API.shared.token(minst: 600),
              var c = URLComponents(url: Config.url, resolvingAgainstBaseURL: false) else { return false }
        c.scheme = "wss"
        c.path = "/realtime/v1/websocket"
        c.queryItems = [URLQueryItem(name: "apikey", value: Config.key), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let url = c.url else { return false }
        let ws = URLSession.shared.webSocketTask(with: url)
        ws.resume()
        let emne = "realtime:vegg"
        let config: [String: Any] = ["broadcast": ["self": false], "presence": ["key": ""],
                                     "postgres_changes": [["event": "*", "schema": "public", "table": "hjem_innstillinger"],
                                                          // Bare når noe skjedde i en innboks, aldri noe om e-posten (Brev-lytteren skriver den)
                                                          ["event": "UPDATE", "schema": "public", "table": "brev_innboks_signal"]]]
        Self.sendTil(ws, ["topic": emne, "event": "phx_join", "payload": ["config": config, "access_token": nøkkel], "ref": "1"])
        harSvart = true
        // Innloggingen varer en time: etter høyst 45 minutter, og alltid ett minutt før nøkkelen går ut, kobles det til på nytt med en fersk
        let igjen = (API.shared.utløper ?? 0) - Date().timeIntervalSince1970 - 60
        let runder = max(1, min(108, Int(igjen / 25)))
        let hjerte = Task {
            for runde in 1...runder {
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
                        Task { await hent(); if VeggBrev.shared.hentet { VeggBrev.shared.signalert() } }   // det som skjedde mens vi ikke hørte
                    }
                case "postgres_changes":
                    let data = payload["data"] as? [String: Any]
                    // En slettet rad har bare id-en, i «old_record»
                    if data?["type"] as? String == "DELETE" {
                        if let id = (data?["old_record"] as? [String: Any])?["id"] as? String { RNBro.shared.slettet(id); veggSlettet(id) }
                        continue
                    }
                    guard let rad = data?["record"] as? [String: Any] else { continue }
                    if data?["table"] as? String == "brev_innboks_signal" { VeggBrev.shared.signalert(); continue }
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
        if let id = rad["id"] as? String, id.hasPrefix("hjem.prove") || id.hasPrefix(RNBro.valg) || id == RNTillatt.rad, let data = rad["data"],
           let raw = try? JSONSerialization.data(withJSONObject: data) { ProveData.shared.ta(id, raw, tid: rad["updated_at"] as? String); return }
        if rad["id"] as? String == Skjermstatus.bildeRad, let data = rad["data"], let raw = try? JSONSerialization.data(withJSONObject: data) { Task { await Skjermstatus.bilde(raw) }; return }
        guard let id = rad["id"] as? String, id.hasPrefix("hjem.vegg"), let data = rad["data"],
              let raw = try? JSONSerialization.data(withJSONObject: data) else { return }
        Vegger.shared.ta(id, raw)
        guard (try? JSONDecoder().decode(Avsender.self, from: raw))?.fra != enhet else { return }
        ta(id, raw)
    }

    private func veggSlettet(_ id: String) {
        guard VeggNokkel.tolk(id) != nil else { return }
        Vegger.shared.slettet(id)
        // Slettet mens iPaden henger her: den legger seg inn igjen
        if erVeggskjerm { Task { await hent() } }
    }

    /// En rad fra serveren. Bare de som gjelder veggen som vises, brukes her.
    private func ta(_ id: String, _ raw: Data) {
        guard parkert[id] == nil else { return }
        if id == Self.utseendeNøkkel { bruk(id, raw); return }
        // En iPad som ikke er registrert, skal ikke få flisene til den gamle veggen
        if erVeggskjerm, Vegger.shared.vist == nil { return }
        if let t = VeggNokkel.tolk(id), let n = t.n, t.vegg == Vegger.shared.vist, n == ProveData.valgNøkkel { ProveData.shared.byttetVegg(); return }
        guard let n = Self.nøkler.first(where: { $0 != Self.utseendeNøkkel && rad($0) == id }) else { return }
        bruk(n, raw)
    }

    private func bruk(_ n: String, _ raw: Data) {
        // Endret her og ikke sendt ennå: den endringen er nyest og går ut
        let her = lokal(n)
        if let s = sist(n), s != her { return }
        bruker = true
        defer { bruker = false }
        func pakke<T: Codable>(_ t: T.Type) -> T? {
            let p = try? JSONDecoder().decode(Pakke<T>.self, from: raw)
            if p == nil { ukjente.insert(rad(n)) } else { ukjente.remove(rad(n)) }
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
