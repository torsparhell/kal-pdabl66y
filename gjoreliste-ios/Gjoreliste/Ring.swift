import CoreLocation
import Felles
import PushKit
import UIKit

/// «Ring meg» i Gjøreliste (Tor 23.12.2026, skisse A): oppgaver med `ring` ringer når Tor drar hjemmefra, eller – har
/// oppgaven et hentested eller en butikk – når han kommer dit (pakker). Samtalen og stedsvakta ligger i felles/Ring.
/// Hjemmets posisjon ligger i databasen (config «gjoreliste_hjem»), aldri i koden – repoet er offentlig.
@MainActor
final class Ring: NSObject {
    static let shared = Ring()
    private var register: PKPushRegistry?
    private static let hjemme = "hjemme"
    private static let forstavelse = "oppg-"
    private static let tarDetNokkel = "ringTarDet"
    private static let hjemkomst = "hjemkomst"
    private static let hjemNokkel = "ringNaarHjemme"

    /// Oppgavene han har sagt han tar i kveld eller når han kommer hjem.
    private static var naarHjemme: Set<String> { Set(UserDefaults.standard.stringArray(forKey: hjemNokkel) ?? []) }
    private static func husk(_ id: String, naarHjemme paa: Bool) {
        var s = naarHjemme
        if paa { s.insert(id) } else { s.remove(id) }
        UserDefaults.standard.set(Array(s), forKey: hjemNokkel)
    }

    /// Oppgavene han har svart «jeg tar det» på: de ringer igjen neste gang, og da spørres det om de ble gjort.
    private static var tarDet: Set<String> { Set(UserDefaults.standard.stringArray(forKey: tarDetNokkel) ?? []) }
    private static func husk(_ id: String, tarDet paa: Bool) {
        var s = tarDet
        if paa { s.insert(id) } else { s.remove(id) }
        UserDefaults.standard.set(Array(s), forKey: tarDetNokkel)
    }

    func koble() {
        Ringer.felles.koble()
        if register == nil {
            // Anropspush: vekker appen og ringer også når den er lukket (Tor 23.12.2026)
            let r = PKPushRegistry(queue: .main)
            r.delegate = self
            r.desiredPushTypes = [.voIP]
            register = r
        }
        Stedsvakt.felles.hendt = { id, ankom in await Ring.shared.hendt(id, ankom: ankom) }
        Stedsvakt.felles.lovEndret = { await Ring.shared.oppdater() }
        Stedsvakt.felles.koble()
    }

    /// Oppgavene det skal ringes om: merket, åpne og ikke lagt bort fram i tid.
    private var venter: [TaskRow] {
        let s = Store.shared
        return s.tasks.filter { $0.ring == true && s.isOpenIgnoringTime($0) && ($0.snooze ?? "") <= s.today }
    }

    /// Hentestedet: oppgavens eget sted (ikke hjemme), ellers en butikk nevnt i teksten.
    private static func stedsnavn(_ t: TaskRow) -> String? {
        if let s = t.sted { return s.navn == "Hjemme" ? nil : s.navn }
        let tekst = t.t + "\n" + (t.w ?? "")
        let kjeder = "(Coop Extra|Coop Prix|Coop Mega|Extra|Kiwi|Meny|Rema 1000|Joker|Bunnpris|Spar|Narvesen|Obs)"
        guard let r = tekst.range(of: kjeder + #" [A-ZÆØÅ][\wæøåÆØÅ-]+( [A-ZÆØÅ][\wæøåÆØÅ-]+)?"#, options: .regularExpression)
        else { return nil }
        return String(tekst[r])
    }

    /// Anropspush fra serveren: meld anropet straks, og hent lista når han svarer.
    /// `fraServer` er navnet serveren sendte med: lista på telefonen kan være gammel når pushet vekker appen.
    private func ringFraPush(fraServer: String?, ferdig: @escaping @Sendable () -> Void) {
        let navn = fraServer ?? venter.first.map(Self.anropsnavn) ?? "Gjøreliste"
        Task { await hentTekster() }
        Ringer.felles.ringStraks(fra: "Gjøreliste", navn: navn, manus: { r in
            await GjorelisteAppDelegate.hentIBakgrunnen()
            await Self.manus(r, Ring.shared.venter)
        }, ferdig: ferdig)
    }

    private struct ConfigRad: Decodable { let tekst: String }

    /// Ordlyden ligger i databasen (config «ring_tekster»). Hentes når appen er åpen og når det skal ringes.
    private func hentTekster() async {
        do {
            let rader: [ConfigRad] = try await API.shared.select("config",
                [URLQueryItem(name: "id", value: "eq." + Ringtekster.configId)], felt: "tekst")
            if let tekst = rader.first?.tekst { Ringtekster.lagre(tekst) }
        } catch where erAvbrutt(error) {
        } catch {
            Feillogg.logg("ring", "Fikk ikke hentet samtaletekstene: \(error.localizedDescription)", feil: error)
        }
    }

    private func hjem() async -> Sted? {
        do {
            let rader: [ConfigRad] = try await API.shared.select("config",
                [URLQueryItem(name: "id", value: "eq.gjoreliste_hjem")], felt: "tekst")
            if let tekst = rader.first?.tekst, let data = tekst.data(using: .utf8) {
                UserDefaults.standard.set(data, forKey: "ringHjem")
            }
        } catch where erAvbrutt(error) {
        } catch {
            Feillogg.logg("ring", "Fikk ikke hentet hjemmet: \(error.localizedDescription)", feil: error)
        }
        return UserDefaults.standard.data(forKey: "ringHjem").flatMap { try? JSONDecoder().decode(Sted.self, from: $0) }
    }

    /// Når appen er åpen og lista lastet: be om lov hvis noe skal ringes om, og pass på stedene.
    /// `straks`: Tor slo nettopp på bryteren, så mangler noe, sies det med en gang.
    func oppdater(straks: Bool = false) async {
        koble()
        guard Store.shared.loggedIn else { return }
        await hentTekster()
        guard !venter.isEmpty else { return }
        await Ringer.felles.beOmLov()
        let lov = Stedsvakt.felles.beOmLov()
        if let tekst = Stedsvakt.varsel(lov, app: "Gjøreliste", straks: straks) {
            Store.shared.visFeil(tekst, kode: "Gjøreliste · posisjon", knapp: ("Innstillinger", "gear")) {
                if let url = URL(string: UIApplication.openSettingsURLString) { _ = await UIApplication.shared.open(url) }
            }
            Feillogg.logg("ring", tekst)
        }
        guard lov != .av else { return }
        await passPaaStedene()
    }

    /// Etter at iOS har vekket appen og hentet lista: pass på nye hentesteder, uten å spørre om noe. Før måtte appen åpnes
    /// én gang først (feiljakt 25.12.2026).
    func oppdaterIBakgrunnen() async {
        guard Store.shared.loggedIn, Stedsvakt.felles.lov == .alltid, !venter.isEmpty else { return }
        await passPaaStedene()
    }

    private func passPaaStedene() async {
        var steder: [Ringsted] = []
        let h = await hjem()
        if let h {
            steder.append(Ringsted(id: Self.hjemme, lat: h.lat, lon: h.lon, radius: h.radius ?? 150, vedAnkomst: false))
        }
        if let h, venter.contains(where: { Self.naarHjemme.contains($0.id) }) {
            steder.append(Ringsted(id: Self.hjemkomst, lat: h.lat, lon: h.lon, radius: h.radius ?? 150, vedAnkomst: true))
        }
        for t in venter {
            guard let navn = Self.stedsnavn(t) else { continue }
            var k: CLLocationCoordinate2D?
            if let s = t.sted { k = CLLocationCoordinate2D(latitude: s.lat, longitude: s.lon) }
            else { k = await Stedsvakt.finn(navn, naer: h.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }) }
            if let k { steder.append(Ringsted(id: Self.forstavelse + t.id, lat: k.latitude, lon: k.longitude, vedAnkomst: true)) }
        }
        Stedsvakt.felles.pass(paa: steder)
    }

    /// Tor har dratt hjemmefra, eller kommet til et hentested.
    private func hendt(_ id: String, ankom: Bool) async {
        let nokkel = "ringSist." + id
        // Én samtale per gang (ikke på nytt for samme sted innen en halvtime). Har han sagt «jeg tar det», ringer det
        // neste gang uansett (Tor 24.12.2026) – to minutter mellom, så en urolig posisjon ikke ringer med en gang.
        let siden = Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: nokkel)
        let lovet = venter.contains { Self.tarDet.contains($0.id) }
        guard siden > (lovet ? 2 * 60 : 30 * 60) else { return }
        let ringte: Bool
        if id == Self.hjemme, !ankom {
            // Det som har et eget hentested, ringer der i stedet – men bare når telefonen faktisk passer på stedet.
            // Finnes det ikke på kartet, eller er det ikke lagt inn ennå, ringer den nå (feiljakt 25.12.2026)
            ringte = await ringNa { Self.stedsnavn($0) == nil || !Stedsvakt.felles.passerPaa(Self.forstavelse + $0.id) }
        } else if id == Self.hjemkomst, ankom {
            ringte = await ringNa { Self.naarHjemme.contains($0.id) }
        } else if ankom, id.hasPrefix(Self.forstavelse) {
            let oppgave = String(id.dropFirst(Self.forstavelse.count))
            ringte = await ringNa { $0.id == oppgave }
        } else { return }
        if ringte { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: nokkel) }
    }

    @discardableResult
    func ringNa(bare: (TaskRow) -> Bool = { _ in true }) async -> Bool {
        koble()
        guard Store.shared.loggedIn, !Ringer.felles.opptatt else { return false }
        let bakgrunn = Bakgrunnstid()
        defer { bakgrunn.slutt() }
        // Fersk liste når nettet rekker det, ellers den som ligger på telefonen. iOS gir knapt ti sekunder.
        await Frist.vent(sekunder: 6) {
            await self.hentTekster()
            await GjorelisteAppDelegate.hentIBakgrunnen()
        }
        let liste = venter.filter(bare)
        guard !liste.isEmpty else { return false }
        return await Ringer.felles.ring(fra: "Gjøreliste", navn: liste.first.map(Self.anropsnavn) ?? "Gjøreliste") { r in
            await Self.manus(r, liste)
        }
    }

    /// Navnet på anropsskjermen: det viktigste først («Skoop før du drar»), laget av serveren (tasks.ringtittel).
    // «Husk:» først, for Siri kutter starten av navnet når det leses opp (Tor 24.12.2026)
    private static func anropsnavn(_ t: TaskRow) -> String { Ringtekster.tekst("navn", ["tittel": t.ringtittel ?? t.t]) }

    private static func opplest(_ t: TaskRow) -> String {
        var s = t.t
        if !s.hasSuffix(".") { s += "." }
        if let hvem = t.src?.compactMap({ $0.who }).first?.split(separator: " ").first {
            s += Ringtekster.tekst("bedt_av", ["hvem": String(hvem)])
        }
        return s
    }

    private struct Tolkning: Decodable { let handling: String; var til: String?; var svar: String? }

    /// Haiku tolker det han sa (gjoreliste-ring). Uten nett gjelder «gjort», «jeg tar det» og «ikke nå».
    private static func tolk(_ t: TaskRow, _ sagt: String) async -> Tolkning {
        do {
            let data = try await API.shared.funksjon("gjoreliste-ring", ["task_id": t.id, "tekst": sagt], timeout: 10)
            return try JSONDecoder().decode(Tolkning.self, from: data)
        } catch {
            Feillogg.logg("ring", "Fikk ikke tolket svaret: \(error.localizedDescription)", feil: error)
            switch Lytter.tolk(sagt) {
            case .gjort: return Tolkning(handling: "gjort")
            case .tarDet: return Tolkning(handling: "tar_det")
            case .ikkeNaa: return Tolkning(handling: "ikke_naa")
            case nil: return Tolkning(handling: "uklart")
            }
        }
    }

    private static func utfor(_ v: Tolkning, _ t: TaskRow, _ r: Ringer) async {
        if v.handling != "uklart" {
            husk(t.id, tarDet: v.handling == "tar_det")
            husk(t.id, naarHjemme: v.handling == "hjemme")
        }
        let reserve: String
        switch v.handling {
        case "gjort":
            await Store.shared.complete(t)
            reserve = "gjort"
        case "tar_det", "hjemme":
            reserve = "tar_det"
        case "utsett":
            if let til = v.til { await Store.shared.utsett(t, til: til) }
            reserve = "ikke_naa"
        case "ikke_naa":
            await Store.shared.ikkeNaa(t)
            reserve = "ikke_naa"
        case "ikke_viktig", "feil":
            await Store.shared.settRing(t.id, false)
            reserve = "ikke_naa"
        default:
            reserve = "uklart"
        }
        await Store.shared.ventPaKo()
        await r.si(v.svar.flatMap { $0.isEmpty ? nil : $0 } ?? Ringtekster.tekst(reserve))
        // Nytt sted å passe på når han skal ha det når han kommer hjem
        if v.handling == "hjemme" { await shared.oppdater() }
    }

    /// Selve samtalen: les en oppgave, hør etter «gjort» eller «ikke nå», neste.
    private static func manus(_ r: Ringer, _ oppgaver: [TaskRow]) async {
        let sporsmal = r.kanLytte ? Ringtekster.tekst("sporsmal") : ""
        if oppgaver.isEmpty {
            await r.si(Ringtekster.tekst("prove") + sporsmal)
            guard r.kanLytte else { return }
            switch await r.vent().flatMap(Lytter.tolk) {
            case .gjort: await r.si(Ringtekster.tekst("prove_gjort"))
            case .ikkeNaa: await r.si(Ringtekster.tekst("prove_ikke_naa"))
            case .tarDet: await r.si(Ringtekster.tekst("prove_tar_det"))
            case nil: await r.si(Ringtekster.tekst("prove_uten_svar"))
            }
            return
        }
        // Si hva samtalen er før gjøremålet (Tor 23.12.2026: rakk ikke å forstå hva som skjer)
        // Innledningen leses i samme setning som det første gjøremålet, uten egen pause
        var innledning = Ringtekster.tekst("innledning")
        for t in oppgaver {
            guard !Task.isCancelled else { return }
            let start = tarDet.contains(t.id) ? Ringtekster.tekst("innledning_igjen") : innledning
            await r.si(start + opplest(t) + sporsmal)
            innledning = ""
            guard r.kanLytte else { continue }
            let sagt = await r.vent()
            guard !Task.isCancelled else { return }
            guard let sagt else { await r.si(Ringtekster.tekst("uten_svar")); continue }
            await utfor(await tolk(t, sagt), t, r)
        }
        await r.si(Ringtekster.tekst("avslutning"))
    }
}

extension Ring: @preconcurrency PKPushRegistryDelegate {
    func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        PushVarsler.shared.nyttRingetoken(pushCredentials.token.map { String(format: "%02x", $0) }.joined())
    }

    func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload,
                      for type: PKPushType, completion: @escaping () -> Void) {
        let svar = Ferdigsvar(completion)
        ringFraPush(fraServer: payload.dictionaryPayload["navn"] as? String) { svar.gi() }
    }
}

/// PushKit sitt «ferdig», sendt videre til CallKit sin tilbakekalling.
private struct Ferdigsvar: @unchecked Sendable {
    let gi: () -> Void
    init(_ gi: @escaping () -> Void) { self.gi = gi }
}
