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
        HandleOppsett.ringEndret = { await oppdater() }
        Ringer.felles.koble()
        Stedsvakt.felles.hendt = { id, ankom in
            if ankom, id.hasPrefix(forstavelse) { await ankommet(String(id.dropFirst(forstavelse.count))) }
        }
        Stedsvakt.felles.lovEndret = { await oppdater() }
        Stedsvakt.felles.koble()
    }

    private static var paa: Bool { UserDefaults.standard.object(forKey: HandleOppsett.ringNokkel) as? Bool ?? true }

    private static func butikker() async -> [Butikk] {
        if let token = await HandleOppsett.tilgang?() {
            var r = URLRequest(url: Supabase.url.appendingPathComponent("rest/v1/config")
                .appending(queryItems: [URLQueryItem(name: "id", value: "eq.handle_butikker"), URLQueryItem(name: "select", value: "tekst")]))
            r.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
            r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            r.timeoutInterval = 6
            if let (data, _) = try? await URLSession.shared.data(for: r),
               let tekst = (try? JSONDecoder().decode([ConfigRad].self, from: data))?.first?.tekst {
                UserDefaults.standard.set(Data(tekst.utf8), forKey: "handle.butikker")
            }
        }
        return UserDefaults.standard.data(forKey: "handle.butikker")
            .flatMap { try? JSONDecoder().decode([Butikk].self, from: $0) } ?? []
    }

    /// Når appen er åpen: be om lov og pass på butikkene. Avslått i Innstillinger: ingen steder.
    static func oppdater() async {
        guard !HandleLager.felles.utlogget else { return }
        guard paa else { Stedsvakt.felles.pass(paa: []); return }
        let liste = await butikker()
        guard !liste.isEmpty else { return }
        await Ringer.felles.beOmLov()
        guard Stedsvakt.felles.beOmLov() else { return }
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
        let bakgrunn = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(bakgrunn) }
        let hent = Task { await HandleLager.felles.last() }
        let frist = Task { try? await Task.sleep(for: .seconds(6)) }
        await withTaskGroup(of: Void.self) { g in
            g.addTask { await hent.value }
            g.addTask { await frist.value }
            await g.next()
            frist.cancel()
            g.cancelAll()
        }
        let varer = HandleLager.felles.varer.map(\.tekst)
        guard !varer.isEmpty else { return }
        // Navnet på anropsskjermen: «Handle: Melk», ikke bare varen eller butikken (Tor 23.12.2026)
        let forste = varer[0].prefix(1).uppercased() + varer[0].dropFirst()
        let navn = "Handle: " + forste + (varer.count > 1 ? " og \(varer.count - 1) til" : "")
        let ringte = await Ringer.felles.ring(fra: "Handle", navn: navn) { r in
            await r.si("Du er ved \(butikk). På handlelista står: " + varer.joined(separator: ", ") + ".")
            try? await Task.sleep(for: .seconds(2))
            await r.si("En gang til: " + varer.joined(separator: ", ") + ".")
        }
        if ringte { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "handle.ringSist") }
    }
}
