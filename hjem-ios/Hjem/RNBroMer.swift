import Felles
import GjorelisteKjerne
import HjemRNBibliotek
import SwiftUI
import UserNotifications

// Broen, del to (Tor 28.12.2026: «det kommer flere interfaceting jeg ønsker å endre live uten nytt bygg»). Nye meldinger fra
// React Native legges her. Alle med «nr» får svar, også når de avvises.

extension RNBro {
    /// Hva denne versjonen av appen kan, så koden over nett kan spørre i stedet for å gjette
    static let kan = ["sett", "valg", "abonner", "utfor", "tilgang", "aapneSide", "valglister", "lyd", "varsle", "lytt", "tale", "bakgrunn", "bakLag",
                      "bevegelser", "oppdater", "kode", "rammer.id", "rammer.anim", "laast", "modus", "smart", "bil", "post.hent"]

    func svar(_ nr: Int, _ v: Any = true) { if nr != 0 { si(["type": "svar", "nr": nr, "svar": v]) } }

    /// false: ukjent melding
    func taMer(_ hva: String, _ o: [String: Any], _ nr: Int) -> Bool {
        switch hva {
        case "oppe": RNKode.shared.oppe()
        case "puls": break
        case "sett":
            if let feil = RNInnstillinger.sett(o["nokkel"] as? String ?? "", o["verdi"]) { svarFeil(nr, feil) } else { svar(nr) }
            meldTilstand()
        case "abonner":
            RNData.shared.ønsk((o["kilder"] as? [String] ?? []).filter { $0.count < 80 })
            svar(nr, RNData.navn + RNTillatt.shared.kilder.keys.sorted())
        case "oppdater":
            guard let n = o["hva"] as? String else { return false }
            Task { await RNData.shared.oppdater(n); svar(nr) }
        case "utfor":
            guard let h = o["handling"] as? String else { return false }
            Task {
                do {
                    let r = try await RNHandlinger.utfor(h, o["data"] as? [String: Any] ?? [:])
                    svar(nr, r.merging(["ok": true]) { a, _ in a })
                } catch {
                    let tekst = (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error)
                    svar(nr, ["ok": false, "feil": tekst])
                    if !(error is RNHandlinger.Feil), !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.utfor", "\(h): \(hjemFeilkode(error))") }
                }
            }
        case "aapneSide":
            guard let side = o["navn"] as? String else { return false }
            Task {
                await ingenArk()
                switch side {
                case "innstillinger": visInnstillinger = true
                case "tilganger": visSide = .tilganger
                case "vegger": if Vegger.erPad { svarFeil(nr, "Bare på telefonen"); return }; visVegger = true
                case "spillelister": visSide = .spillelister
                default: svarFeil(nr, "ukjent"); return
                }
                svar(nr)
            }
        case "valglister": svar(nr, valglister())
        case "tilgang", "beOmTilgang":
            guard let t = (o["hva"] as? String).flatMap(RNTilgang.init(rawValue:)) else { svarFeil(nr, "ukjent"); return true }
            Task { svar(nr, hva == "tilgang" ? await t.status() : await t.be()) }
        case "lyd":
            let adresse = (o["adresse"] as? String).flatMap { URL(string: $0) }.flatMap { $0.scheme == "https" ? $0 : nil }
            let navn = o["navn"] as? String ?? "ring", styrke = o["styrke"] as? Double ?? 0.8, ganger = o["ganger"] as? Int ?? 1
            Task {
                do { try await RNLyd.shared.spill(navn, styrke: styrke, ganger: ganger, adresse: adresse); svar(nr) } catch { svarFeil(nr, hjemFeiltekst(error)) }
            }
        case "lydStopp": RNLyd.shared.stopp(); svar(nr)
        case "lytt":
            guard o["paa"] as? Bool == true else { Lytter.shared.stopp(); svar(nr); return true }
            let bånd = o["baand"] as? Int ?? 24
            Task { do { try await Lytter.shared.start(bånd: bånd); svar(nr) } catch { svarFeil(nr, hjemFeiltekst(error)) } }
        case "tale":
            guard o["paa"] as? Bool == true else { Tale.shared.stopp(); svar(nr); return true }
            Task { do { try await Tale.shared.start(); svar(nr) } catch { svarFeil(nr, hjemFeiltekst(error)) } }
        case "varsle": varsle(o, nr)
        case "avlys":
            guard let id = o["id"] as? String else { return false }
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["rn." + id])
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["rn." + id])
            svar(nr)
        case "bakgrunn":
            var b = Bakgrunn()
            b.farger = (o["farger"] as? [String] ?? []).filter { $0.count <= 9 }
            b.bilde = o["bilde"] as? String
            b.lag = o["lag"] as? Bool ?? false
            b.modus = o["modus"] as? String
            settBakgrunn(b)
            svar(nr)
        case "bevegelser": settBevegelser(Set((o["navn"] as? [String] ?? []).prefix(5))); svar(nr)
        case "vaaken":
            // Skjermen holdes på uansett når enheten er en veggskjerm
            UIApplication.shared.isIdleTimerDisabled = Store.shared.erFastVegg || (o["paa"] as? Bool ?? false)
            svar(nr)
        case "kode":
            guard let v = (o["velg"] as? String).flatMap({ RNKode.Velg(rawValue: $0) }) else { svarFeil(nr, "ukjent"); return true }
            svar(nr)
            RNKode.shared.velg(v)
        default: return false
        }
        return true
    }

    /// Lokalt varsel, så en timer ringer også når appen ikke er framme
    private func varsle(_ o: [String: Any], _ nr: Int) {
        guard let id = o["id"] as? String, id.count < 80, let tittel = o["tittel"] as? String, tittel.count < 120, let ms = o["tid"] as? Double, ms.isFinite else { svarFeil(nr, "Ugyldig"); return }
        let tekst = String((o["tekst"] as? String ?? "").prefix(300)), om = ms / 1000 - Date().timeIntervalSince1970
        guard om > 0, om < 400 * 86_400 else { svarFeil(nr, "Tiden er ute"); return }
        Task {
            guard await RNTilgang.varsler.be() == "gitt" else { svarFeil(nr, "Varsler er ikke tillatt"); return }
            let i = UNMutableNotificationContent()
            i.title = tittel; i.body = tekst; i.sound = .default
            do {
                try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rn." + id, content: i, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, om), repeats: false)))
                svar(nr)
            } catch { svarFeil(nr, hjemFeiltekst(error)) }
        }
    }

    /// Navn og id til valgene i flisene. Aldri beløp.
    private func valglister() -> [String: Any] {
        var o: [String: Any] = ["apninger": Apning.allCases.map(\.rawValue)]
        if Album.harTilgang { o["album"] = [["id": "", "navn": "Favoritter"]] + Album.alle().map { ["id": $0.localIdentifier, "navn": $0.localizedTitle ?? "Uten navn"] } }
        if Vegg.shared.profil == "Tor" {
            o["kalendere"] = VeggKalender.shared.lager.calendars.filter { $0.eier == true }.map { ["id": $0.id, "navn": $0.name, "farge": $0.colorHex] }
            if Naerhet.shared.nær {
                o["budsjettposter"] = VeggBudsjett.shared.kategorier.map { ["id": $0.navn, "navn": $0.navn] }
                o["sparemal"] = MacData.shared.sparemal.map { ["id": $0.id, "navn": $0.navn] }
            }
        }
        if case .klar(let e) = MacData.shared.ha {
            o["hus"] = e.compactMap(RNHus.enhet).map { ["id": $0["id"] ?? "", "navn": $0["navn"] ?? "", "slag": $0["slag"] ?? "", "rom": $0["rom"] ?? ""] }
        }
        return o
    }

    /// Dører, låser, porter og alarm styres aldri herfra (bilen har sin egen vei, `Bilnøkkel`)
    static func sperret(_ id: String, _ navn: String) -> Bool {
        let t = (id + " " + navn).lowercased()
        return id.hasPrefix("lock.") || id.hasPrefix("cover.") || id.hasPrefix("alarm")
            || ["lock", "laas", "las_", "lås", "door", "dor", "dør", "port", "gate", "garage", "garasje", "alarm"].contains { t.contains($0) }
    }
}

/// Handlingene i fliser som tegnes av React Native. Fast liste; svaret har «angre» der det går an (en ny handling).
@MainActor
enum RNHandlinger {
    struct Feil: Error { let tekst: String; init(_ t: String) { tekst = t } }
    private static func angre(_ h: String, _ d: [String: Any]) -> [String: Any] { ["angre": ["handling": h, "data": d]] }

    static func utfor(_ h: String, _ d: [String: Any]) async throws -> [String: Any] {
        let id = d["id"] as? String ?? "", tekst = (d["tekst"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        func trengerTekst(_ maks: Int = 300) throws { if tekst.isEmpty || tekst.count > maks { throw Feil("Mangler tekst") } }
        func trengerTor() throws { if Vegg.shared.profil != "Tor" { throw Feil("Bare på Tors profil") } }
        let lager = Store.shared, handle = HandleLager.felles
        switch h {
        // Gjøreliste og husarbeid
        case "gjoremal.kryss":
            try trengerTor()
            guard await GjorelisteBro.kryss(id) else { throw Feil("Fant ikke gjøremålet") }
            return angre("gjoremal.angre", ["id": id])
        case "gjoremal.angre":
            try trengerTor()
            guard await GjorelisteBro.angre(id) else { throw Feil("Kan ikke angres lenger") }
            return [:]
        case "gjoremal.ny":
            try trengerTor(); try trengerTekst()
            let lenke = (d["lenke"] as? String).flatMap { $0.count < 500 && ($0.hasPrefix("brev://") || $0.hasPrefix("https://")) ? $0 : nil }
            guard let ny = await GjorelisteBro.ny(tekst + (lenke.map { "\n" + $0 } ?? "")) else { throw Feil("Gjøreliste er ikke klar") }
            return angre("gjoremal.fjern", ["id": ny]).merging(["id": ny]) { a, _ in a }
        case "gjoremal.fjern":
            guard await GjorelisteBro.fjern(id) else { throw Feil("Kan ikke angres lenger") }
            return [:]
        // Listene
        case "handle.leggTil":
            try trengerTekst()
            let før = Set(handle.varer.map(\.id))
            _ = handle.leggTil(tekst)
            let ny = handle.varer.first { !før.contains($0.id) }?.id ?? ""
            return angre("handle.slett", ["id": ny]).merging(["id": ny]) { a, _ in a }
        case "handle.kryss", "handle.slett":
            guard let v = handle.varer.first(where: { $0.id == id }) else { throw Feil("Fant ikke varen") }
            if h == "handle.kryss" { handle.kryssAv(v) } else { handle.slett(v) }
            return angre("handle.angre", ["id": id])
        case "handle.angre":
            guard handle.angre?.vare.id == id else { throw Feil("Kan ikke angres lenger") }
            handle.angreSiste()
            return [:]
        case "huske.leggTil":
            try trengerTekst()
            let før = Set(lager.liste.map(\.id)), frist = (d["frist"] as? String).flatMap { Dato.fraDag($0) == nil ? nil : $0 }
            await lager.leggTil(tekst, liste: "huske", frist: frist)
            let ny = lager.liste.first { !før.contains($0.id) }?.id ?? ""
            return angre("huske.slett", ["id": ny]).merging(["id": ny]) { a, _ in a }
        case "huske.kryss":
            guard let r = lager.liste.first(where: { $0.id == id && $0.liste == "huske" }) else { throw Feil("Fant ikke raden") }
            await lager.veksle(r)
            return angre("huske.kryss", ["id": id])
        case "huske.slett":
            guard let r = lager.liste.first(where: { $0.id == id && $0.liste == "huske" }) else { throw Feil("Fant ikke raden") }
            Task { await lager.slett(r) }
            return angre("huske.angre", [:])
        case "huske.angre": lager.angreSletting(); return [:]
        // Beskjeder. Avsenderen er alltid profilen som vises.
        case "beskjed.send":
            try trengerTekst(1000)
            let til = d["til"] as? String ?? "Alle"
            guard ["Alle", "Tor", "Elisabeth"].contains(til) else { throw Feil("Ukjent mottaker") }
            _ = await lager.send(fra: Vegg.shared.profil, til: til, tekst: tekst, tegning: nil)
            return [:]
        case "beskjed.fjern":
            guard let b = lager.beskjeder.first(where: { $0.id == id }) else { throw Feil("Fant ikke beskjeden") }
            Task { await lager.fjern(b) }
            return angre("beskjed.angre", [:])
        case "beskjed.angre": lager.angreFjern(); return [:]
        // Kalender og e-post
        case "hendelse.vis": try trengerTor(); RNBro.shared.visSide = .hendelse(id); return [:]
        case "hendelse.ny":
            try trengerTor()
            RNBro.shared.visSide = .nyHendelse((d["dato"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now)
            return [:]
        case "post.hent": return ["epost": try await post(id, d["konto"] as? String ?? "")]
        case "post.apne":
            guard RNData.shared.åpning("post") == .alltid || erFestet(id) else { throw Feil("Lås opp veggen først") }
            guard let b = VeggBrev.shared.brev.first(where: { $0.id == id }), let url = RNTillatt.adresse("brev", ["sted": "epost", "felt": ["mid": b.messageID]]) else { throw Feil("Fant ikke e-posten") }
            guard await UIApplication.shared.open(url) else { throw Feil("Brev er ikke installert på denne skjermen") }
            return [:]
        // Musikk
        case "spotify.spill":
            if let uri = d["uri"] as? String, uri.hasPrefix("spotify:"), uri.count < 200 { SpotifyStyrer.shared.spill(uri) } else if !SpotifyStyrer.shared.spiller { SpotifyStyrer.shared.spillEllerPause() }
            return [:]
        case "spotify.pause": if SpotifyStyrer.shared.spiller { SpotifyStyrer.shared.spillEllerPause() }; return [:]
        case "spotify.neste": SpotifyStyrer.shared.neste(); return [:]
        case "spotify.forrige": SpotifyStyrer.shared.forrige(); return [:]
        // Bilder
        case "bilde.hent":
            var f = VeggFlis(type: .bilder, x: 0, y: 0, b: 1, h: 1)
            f.album = d["album"] as? String; f.kilde = d["kilde"] as? String
            return ["bilder": await RNData.shared.bilder(f, antall: d["antall"] as? Int ?? 5, tilfeldig: d["tilfeldig"] as? Bool ?? true)]
        // Huset og bilen
        case "hus": return try await RNHusStyrer.shared.kall(d)
        case "bil": return try await Bilnøkkel.shared.kall(d["handling"] as? String ?? "")
        case "posisjon": await lager.settPosisjon(); return [:]
        // Edge-funksjonen for «Lag din egen flis»
        case "flis.lag":
            guard JSONSerialization.isValidJSONObject(d) else { throw Feil("Ugyldig") }
            let svar = try await API.shared.egenFunksjon("hjem-flis", d)
            return ["svar": try JSONSerialization.jsonObject(with: svar)]
        default: throw Feil("Denne versjonen kan ikke «\(h)»")
        }
    }

    /// En e-post han har festet på veggen, med «Vis alltid»
    private static func erFestet(_ id: String) -> Bool {
        RNBro.shared.fliserNå().contains { f in
            let valg = f["valg"] as? [String: Any]
            return f["laast"] as? String == "alltid" && (f["epostId"] as? String == id || valg?["epostId"] as? String == id)
        }
    }

    /// Én e-post, med teksten. Lagres aldri. Er veggen låst, bare den som er festet med «Vis alltid».
    private static func post(_ id: String, _ konto: String) async throws -> [String: Any] {
        guard Vegg.shared.profil == "Tor", Naerhet.shared.nær || erFestet(id) else { throw Feil("Lås opp veggen først") }
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { throw Feil("Ugyldig") }
        let e = try await VeggBrev.shared.hentEn(id, konto: konto)
        // Låst mens den ble hentet
        guard Naerhet.shared.nær || erFestet(id) else { throw Feil("Lås opp veggen først") }
        return e
    }
}

/// Lys og resten av huset fra React Native. En skyvebryter gir mange kall: bare det siste sendes, høyst fire i sekundet, og
/// aldri to samtidig. Endringen vises med en gang og går tilbake når huset sier nei.
@MainActor
final class RNHusStyrer {
    static let shared = RNHusStyrer()
    private var neste: [String: (kall: [String: Any], svar: CheckedContinuation<[String: Any], Error>)] = [:]
    private var rekke: [String] = []
    private var går = false

    func kall(_ d: [String: Any]) async throws -> [String: Any] {
        guard let trygt = RNBro.trygtHuskall(d), let domene = trygt["domene"] as? String, let tjeneste = trygt["tjeneste"] as? String,
              let data = trygt["data"] as? [String: Any], let ider = data["entity_id"] as? [String] else { throw RNHandlinger.Feil("Ikke tillatt") }
        MacData.shared.visLokalt(ider, tjeneste: tjeneste, data)
        let n = domene + tjeneste + ider.joined(separator: ",")
        return try await withCheckedThrowingContinuation { c in
            // Et nyere tall tar over for det som ikke er sendt
            if let gammel = neste[n] { gammel.svar.resume(returning: ["erstattet": true]) } else { rekke.append(n) }
            neste[n] = (trygt, c)
            if !går { går = true; Task { await send() } }
        }
    }

    private func send() async {
        while let n = rekke.first {
            rekke.removeFirst()
            guard let k = neste.removeValue(forKey: n) else { continue }
            do {
                try await API.shared.funksjon("ha-tjeneste", k.kall)
                k.svar.resume(returning: [:])
            } catch {
                k.svar.resume(throwing: error)
                await MacData.shared.lastHA()   // tilbake til det huset faktisk står i
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        går = false
        // Bekreft med det huset selv sier, når det har fått tid til å endre seg
        try? await Task.sleep(for: .seconds(1.2))
        if !går { await MacData.shared.lastHA() }
    }
}
