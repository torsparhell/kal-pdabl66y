import CoreLocation
import Felles
import SwiftUI
import UIKit

/// Butikkstoppet (Tor 23.12.2026): kommer du til en av butikkene og det står noe på handlelista, ringer Handle og
/// leser den opp. Samtalen og stedsvakta er de samme som i Gjøreliste (felles/Ring). Hvilke butikker det gjelder,
/// står i databasen (config «handle_butikker»), ikke i koden.
@MainActor
enum HandleRing {
    private static let forstavelse = "butikk-"

    private struct Butikk: Codable { var navn: String; var sok: String }
    private struct ConfigRad: Decodable { let tekst: String }

    /// Ved oppstart, også når iOS har vekket appen.
    static func koble() {
        HandleOppsett.ringValg = true
        HandleOppsett.ringEndret = { await oppdater(straks: true) }
        Ringer.felles.koble()
        Stedsvakt.felles.hendt = { id, ankom in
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

    private static func butikker() async -> [Butikk] {
        if let tekst = await config("handle_butikker") {
            UserDefaults.standard.set(Data(tekst.utf8), forKey: "handle.butikker")
        }
        return UserDefaults.standard.data(forKey: "handle.butikker")
            .flatMap { try? JSONDecoder().decode([Butikk].self, from: $0) } ?? []
    }

    /// Når appen er åpen: be om lov og pass på butikkene. Avslått i Innstillinger: ingen steder.
    /// `straks`: Tor slo nettopp på bryteren, så mangler noe, sies det med en gang.
    static func oppdater(straks: Bool = false) async {
        guard !HandleLager.felles.utlogget else { return }
        guard paa else { Stedsvakt.felles.pass(paa: []); return }
        await hentTekster()
        let liste = await butikker()
        guard !liste.isEmpty else { return }
        await Ringer.felles.beOmLov()
        let lov = Stedsvakt.felles.beOmLov()
        if let tekst = Stedsvakt.varsel(lov, app: "Handle", straks: straks) {
            withAnimation(.snappy) {
                HandleLager.felles.feil = HandleFeil(tjeneste: "Ring meg", kode: "posisjon", tekst: tekst)
            }
            Feillogg.logg("ring", tekst)
        }
        guard lov != .av else { return }
        var steder: [Ringsted] = []
        for b in liste {
            if let k = await Stedsvakt.finn(b.sok, naer: nil) {
                steder.append(Ringsted(id: forstavelse + b.navn, lat: k.latitude, lon: k.longitude, vedAnkomst: true))
            }
        }
        Stedsvakt.felles.pass(paa: steder)
    }

    /// Høyst én samtale hver fjerde time, og aldri om natta.
    private static func ankommet(_ butikk: String) async {
        let time = Calendar.current.component(.hour, from: Date())
        guard paa, (7..<22).contains(time),
              Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: "handle.ringSist") > 4 * 3600 else { return }
        let bakgrunn = Bakgrunnstid()
        defer { bakgrunn.slutt() }
        await Frist.vent(sekunder: 6) {
            await hentTekster()
            await HandleLager.felles.last()
        }
        let varer = HandleLager.felles.varer.map(\.tekst)
        guard !varer.isEmpty else { return }
        // Navnet på anropsskjermen: «Handle: Melk», ikke bare varen eller butikken (Tor 23.12.2026)
        let forste = varer[0].prefix(1).uppercased() + varer[0].dropFirst()
        let navn = Ringtekster.tekst(varer.count > 1 ? "handle_navn_flere" : "handle_navn",
                                     ["vare": forste, "antall": String(varer.count - 1)])
        let ringte = await Ringer.felles.ring(fra: "Handle", navn: navn) { r in
            await r.si(Ringtekster.tekst("handle_liste", ["butikk": butikk, "varer": varer.joined(separator: ", ")]))
            try? await Task.sleep(for: .seconds(2))
            await r.si(Ringtekster.tekst("handle_igjen", ["butikk": butikk, "varer": varer.joined(separator: ", ")]))
        }
        if ringte { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "handle.ringSist") }
    }
}
