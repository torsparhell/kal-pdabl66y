import CoreLocation
import Felles
import SwiftUI
import UIKit

/// Butikkstoppet (Tor 23.12.2026): kommer du til en av butikkene og det står noe på handlelista, ringer Handle og
/// leser den opp – men ikke når han akkurat har dratt hjemmefra (Tor 30.12.2026). Samtalen og stedsvakta er de samme som i Gjøreliste (felles/Ring). Hvilke butikker det gjelder,
/// står i databasen (config «handle_butikker»), ikke i koden.
@MainActor
enum HandleRing {
    private static let forstavelse = "butikk-"
    private static let hjemInn = "hjem-inn", hjemUt = "hjem-ut"
    /// Satt mens han er hjemme, og tidspunktet han sist dro.
    private static let erHjemme = "handle.erHjemme", droNokkel = "handle.droHjemmefra"
    /// Så lenge etter at han dro, er han på vei ut og skal ikke ringes.
    private static let paaVeiUt: TimeInterval = 20 * 60

    /// Hjemstedet er det samme som Gjøreliste bruker (config «gjoreliste_hjem»).
    private struct Hjem: Codable { var lat: Double; var lon: Double; var radius: Double? }
    private struct ConfigRad: Decodable { let tekst: String }

    /// Ved oppstart, også når iOS har vekket appen.
    static func koble() {
        HandleOppsett.ringValg = true
        HandleOppsett.ringEndret = { await oppdater(straks: true) }
        Ringer.felles.koble()
        Stedsvakt.felles.hendt = { id, ankom in
            if id == hjemInn, ankom { UserDefaults.standard.set(true, forKey: erHjemme) }
            if id == hjemUt, !ankom {
                UserDefaults.standard.set(false, forKey: erHjemme)
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: droNokkel)
            }
            if ankom, id.hasPrefix(forstavelse) { await ankommet(String(id.dropFirst(forstavelse.count))) }
        }
        Stedsvakt.felles.lovEndret = { await oppdater() }
        Stedsvakt.felles.koble()
    }

    private static var paa: Bool { UserDefaults.standard.object(forKey: HandleOppsett.ringNokkel) as? Bool ?? true }

    /// En rad i config. nil = ikke innlogget, ingen nett eller ingen rad.
    private static func config(_ id: String) async -> String? {
        guard let token = await HandleOppsett.tilgang?() else { return nil }
        var r = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/config")
            .appending(queryItems: [URLQueryItem(name: "id", value: "eq." + id), URLQueryItem(name: "select", value: "tekst")]))
        r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.timeoutInterval = 6
        guard let (data, _) = try? await URLSession.shared.data(for: r) else { return nil }
        return (try? JSONDecoder().decode([ConfigRad].self, from: data))?.first?.tekst
    }

    private static func hentTekster() async {
        if let t = await config(Ringtekster.configId) { Ringtekster.lagre(t) }
    }

    private static func hjem() async -> Hjem? {
        if let tekst = await config("gjoreliste_hjem") {
            UserDefaults.standard.set(Data(tekst.utf8), forKey: "handle.hjem")
        }
        return UserDefaults.standard.data(forKey: "handle.hjem")
            .flatMap { try? JSONDecoder().decode(Hjem.self, from: $0) }
    }

    /// Ringene rundt hjemmet. Er han hjemme akkurat nå, huskes det uten å vente på at han kommer inn i ringen.
    private static func hjemringer() async -> [Ringsted] {
        guard let h = await hjem() else { return [] }
        let radius = h.radius ?? 150
        if let her = CLLocationManager().location, her.timestamp.timeIntervalSinceNow > -300,
           her.distance(from: CLLocation(latitude: h.lat, longitude: h.lon)) < radius {
            UserDefaults.standard.set(true, forKey: erHjemme)
        }
        return [Ringsted(id: hjemInn, lat: h.lat, lon: h.lon, radius: radius, vedAnkomst: true),
                Ringsted(id: hjemUt, lat: h.lat, lon: h.lon, radius: radius, vedAnkomst: false)]
    }

    /// Når appen er åpen: be om lov og pass på butikkene. Avslått i Innstillinger: ingen steder.
    /// `straks`: Tor slo nettopp på bryteren, så mangler noe, sies det med en gang.
    static func oppdater(straks: Bool = false) async {
        guard !HandleLager.felles.utlogget else { return }
        guard paa else { Stedsvakt.felles.pass(paa: []); return }
        await hentTekster()
        // Butikkene og stedene ligger i Handles egne innstillinger (Tor 31.12.2026)
        await HandleLager.felles.hentButikker()
        let liste = HandleLager.felles.butikker.filter { $0.ring != "aldri" && !$0.steder.isEmpty }
        guard !liste.isEmpty else { Stedsvakt.felles.pass(paa: []); return }
        await Ringer.felles.beOmLov()
        let lov = Stedsvakt.felles.beOmLov()
        if let tekst = Stedsvakt.varsel(lov, app: "Handle", straks: straks) {
            withAnimation(.snappy) {
                HandleLager.felles.feil = HandleFeil(tjeneste: "Ring meg", kode: "posisjon", tekst: tekst)
            }
            Feillogg.logg("ring", tekst)
        }
        guard lov != .av else { return }
        await HandleKontakt.klargjor()
        var steder = await hjemringer()
        for b in liste {
            for s in b.steder {
                if let k = await Stedsvakt.finn(s.sok, naer: nil) {
                    steder.append(Ringsted(id: forstavelse + b.id + "|" + s.navn, lat: k.latitude, lon: k.longitude, vedAnkomst: true))
                }
            }
        }
        Stedsvakt.felles.pass(paa: steder)
    }

    /// Høyst én samtale hver fjerde time, og aldri om natta.
    private static func ankommet(_ sted: String) async {
        let deler = sted.split(separator: "|", maxSplits: 1).map(String.init)
        guard let b = HandleLager.felles.butikk(deler.first), b.ring != "aldri" else { return }
        let butikk = deler.count > 1 ? "\(b.navn) \(deler[1])" : b.navn
        let time = Calendar.current.component(.hour, from: Date())
        let d = UserDefaults.standard
        // Butikken kan ligge så nær at iOS melder den før den har meldt at han dro: da står han ennå som hjemme
        if b.ring == "vei_hjem" {
            guard !d.bool(forKey: erHjemme),
                  Date().timeIntervalSince1970 - d.double(forKey: droNokkel) > paaVeiUt else { return }
        }
        guard paa, (7..<22).contains(time),
              Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "handle.ringSist") > 4 * 3600 else { return }
        let bakgrunn = Bakgrunnstid()
        defer { bakgrunn.slutt() }
        await Frist.vent(sekunder: 6) {
            await hentTekster()
            await HandleLager.felles.last()
        }
        // En lenke leses opp med det korte navnet (Tor 30.12.2026)
        // Bare det som hører til her: ikke puter på Rema (Tor 31.12.2026). Usorterte varer tas med i dagligvarebutikker.
        let lager = HandleLager.felles
        let her = lager.varer.filter { v in
            guard let hos = lager.butikk(v.butikk ?? v.forslag_butikk) else { return b.dagligvare }
            return hos.id == b.id || (b.dagligvare && hos.dagligvare)
        }
        let varer = her.map { HandleLenke.kortnavn($0.tekst) }
        guard !varer.isEmpty else { return }
        // Navnet på anropsskjermen: «Handle: Melk», ikke bare varen eller butikken (Tor 23.12.2026)
        let forste = varer[0].prefix(1).uppercased() + varer[0].dropFirst()
        let navn = Ringtekster.tekst(varer.count > 1 ? "handle_navn_flere" : "handle_navn",
                                     ["vare": forste, "antall": String(varer.count - 1)])
        // Bare de to første leses opp, resten telles (Tor 30.12.2026)
        let opplest: String
        switch varer.count {
        case 1: opplest = varer[0]
        case 2: opplest = "\(varer[0]) og \(varer[1])"
        case 3: opplest = "\(varer[0]), \(varer[1]) og 1 annen ting"
        default: opplest = "\(varer[0]), \(varer[1]) og \(varer.count - 2) andre ting"
        }
        let ringte = await Ringer.felles.ring(fra: "Handle", navn: navn, nummer: HandleKontakt.ringenummer()) { r in
            await r.si(Ringtekster.tekst("handle_liste", ["butikk": butikk, "varer": opplest]))
            try? await Task.sleep(for: .seconds(2))
            await r.si(Ringtekster.tekst("handle_igjen", ["butikk": butikk, "varer": opplest]))
        }
        if ringte { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "handle.ringSist") }
    }
}
