import AVFoundation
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
                      "bevegelser", "oppdater", "kode", "rammer.id", "rammer.anim", "laast", "modus", "smart", "bil", "post.hent", "rest", "funksjon", "fil", "elisabeth", "epost", "toppmeny", "telefonside", "kvittering", "tastatur", "laas", "varsel.trykk", "varsel.knapper", "lenke", "aapneLenke", "lukkArk", "alleTaster", "hennes", "helse", "ferske", "kant", "veggfletting", "naerProfil", "lyder", "stemmer", "gjort", "bagasjeIgjen"]

    func svar(_ nr: Int, _ v: Any = true) { if nr != 0 { si(["type": "svar", "nr": nr, "svar": v]) } }

    /// false: ukjent melding
    func taMer(_ hva: String, _ o: [String: Any], _ nr: Int) -> Bool {
        switch hva {
        case "oppe": RNKode.shared.oppe()
        case "ferske":
            Task { do { svar(nr, try await ferske(o["rader"] as? [String] ?? [])) } catch { svarFeil(nr, (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error)) } }
        case "taGjort": tarGjort = o["paa"] as? Bool ?? false; SwiftGjort.shared.start()
        case "angreGjort":
            let id = o["id"] as? Int ?? 0
            if !SwiftGjort.shared.angre(id) { si(["type": "angreSvar", "id": id, "ok": false, "feil": "Kan ikke angres lenger"]) }
        case "lukkSide": lukkSide.send()
        case "dybde": dybde = max(0, o["n"] as? Int ?? 0)
        case "puls": RNPuls.shared.svarte()
        case "rest":
            Task {
                do { svar(nr, try await RNRest.kall(o)) } catch {
                    svarFeil(nr, (error as? RNHandlinger.Feil)?.tekst ?? hjemFeiltekst(error))
                    // Aldri noe fra Elisabeths tabeller i loggen
                    if !(error is RNHandlinger.Feil), o["som"] == nil, !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.rest", "\(o["tabell"] as? String ?? ""): \(hjemFeilkode(error))") }
                }
            }
        case "funksjon":
            // Navngitte Edge-funksjoner. Lista ligger på serveren («hjem.tillatt»).
            guard let navn = o["navn"] as? String, RNTillatt.shared.funksjoner.contains(navn), navn != "hjem-regi" || Vegg.shared.profil == "Tor", let data = o["data"] as? [String: Any], JSONSerialization.isValidJSONObject(data) else { svarFeil(nr, "Ikke tillatt"); return true }
            if !["hjem-flis", "hjem-regi"].contains(navn) { RNRest.lestAnnet = true }
            Task {
                do { svar(nr, try JSONSerialization.jsonObject(with: try await API.shared.egenFunksjon(navn, data, tid: min(120, max(5, o["tid"] as? Double ?? 40))), options: .fragmentsAllowed)) }
                catch APIError.http(let kode, let tekst) where (400..<500).contains(kode) || kode == 503 { svar(nr, ["feil": tekst, "status": kode]) }
                catch { svarFeil(nr, hjemFeiltekst(error)) }
            }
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
            SwiftGjort.shared.fraRN(h)
            Task {
                do {
                    let r = try await RNHandlinger.utfor(h, o["data"] as? [String: Any] ?? [:])
                    svar(nr, r.merging(["ok": true]) { a, _ in a })
                } catch let u as RNHandlinger.Ukjent {
                    svar(nr, ["ok": false, "ukjent": true, "feil": u.tekst])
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
                case "nyVare": visSide = .nyVare
                case "nyttAHuske": visSide = .nyttAHuske
                case "elisabeth": visSide = .elisabeth
                case "sparing": guard Vegg.shared.profil == "Tor", Naerhet.shared.nær else { svarFeil(nr, "Lås opp veggen først"); return }; visSide = .sparing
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
        case "logg": if let t = o["tekst"] as? String { Feillogg.logg("vegg.rn.kode", String(t.prefix(1000))) }
        case "tast":
            // Tastene 1–4 på et tastatur, eller en knapp som sier den er et. Hører bare etter når en flis bruker dem.
            RNTast.shared.lytt(o["paa"] as? Bool ?? false, alle: o["alle"] as? Bool ?? false); svar(nr)
        case "lukkArk": visSide = nil; visVegger = false; visProfil = nil; flisvalg = nil; svar(nr)
        case "aapneLenke":
            // Bare vanlige nettsider, og bare når han nettopp trykket
            guard Berøring.shared.trykket, let u = (o["adresse"] as? String).flatMap({ URL(string: $0) }), u.scheme == "https", u.host() != nil else { svarFeil(nr, "Ikke tillatt"); return true }
            UIApplication.shared.open(u) { [weak self] ok in Task { @MainActor in if ok { self?.svar(nr) } else { self?.svarFeil(nr, "Fikk ikke åpnet lenken") } } }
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
            i.title = tittel; i.body = tekst; i.sound = o["lyd"] as? String == "stille" ? nil : .default
            // Det flisa vil ha tilbake når han trykker. Aldri innhold: bare korte merker.
            if let d = o["data"] as? [String: String], d.count < 12, d.allSatisfy({ $0.key.count < 40 && $0.value.count < 200 }) { i.userInfo = ["rn": d] }
            let knapper = (o["knapper"] as? [[String: String]] ?? []).prefix(4).compactMap { k -> UNNotificationAction? in
                guard let kid = k["id"], let t = k["tekst"], kid.count < 40, !t.isEmpty, t.count < 40 else { return nil }
                return UNNotificationAction(identifier: "rn." + kid, title: t, options: k["framme"] == "nei" ? [] : .foreground)
            }
            if !knapper.isEmpty {
                let navn = "rn." + knapper.map { $0.identifier + $0.title }.joined(separator: "|")
                let c = UNUserNotificationCenter.current(), har = await c.notificationCategories()
                c.setNotificationCategories(har.filter { $0.identifier != navn }.union([UNNotificationCategory(identifier: navn, actions: Array(knapper), intentIdentifiers: [])]))
                i.categoryIdentifier = navn
            }
            do {
                try await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "rn." + id, content: i, trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(1, om), repeats: false)))
                svar(nr)
            } catch { svarFeil(nr, hjemFeiltekst(error)) }
        }
    }

    /// Navn og id til valgene i flisene. Aldri beløp.
    private func valglister() -> [String: Any] {
        var o: [String: Any] = ["apninger": Apning.allCases.map(\.rawValue),
                                "stemmer": AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("nb") }.map { ["v": $0.identifier, "navn": $0.name] }]
        if Album.harTilgang { o["album"] = [["id": "", "navn": "Favoritter"]] + Album.alle().map { ["id": $0.localIdentifier, "navn": $0.localizedTitle ?? "Uten navn"] } }
        if Vegg.shared.profil == "Tor" {
            o["kalendere"] = VeggKalender.shared.lager.calendars.filter { RNBro.shared.paaVeggen($0) }.map { ["id": $0.id, "navn": $0.name, "farge": $0.colorHex] }
            if Naerhet.shared.nær {
                o["budsjettposter"] = VeggBudsjett.shared.kategorier.map { ["id": $0.navn, "navn": $0.navn] }
                o["sparemal"] = MacData.shared.sparemal.map { ["id": $0.id, "navn": $0.navn] }
            }
        }
        if RNHusdata.shared.status == "klar" {
            o["hus"] = RNHusdata.shared.enheter.map(RNHus.enhet).map { ["id": $0["id"] ?? "", "navn": $0["navn"] ?? "", "slag": $0["slag"] ?? "", "rom": $0["rom"] ?? ""] }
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
    /// Gjort eller ikke? Det vet vi ikke. Da påstås ingenting, og tilstanden hentes på nytt.
    struct Ukjent: Error { let tekst: String }
    /// `frist`: sekunder Angre virker. Swift holder ett sekund lenger, så boblen aldri lover for mye.
    private static func angre(_ h: String, _ d: [String: Any], frist: Double? = nil) -> [String: Any] {
        var o: [String: Any] = ["angre": ["handling": h, "data": d]]
        o["frist"] = frist
        return o
    }
    private static let viktig = 20.0, vanlig = 6.0
    /// Flyttinger som kan angres, etter hendelsen
    private static var flyttet: [String: FlyttetHendelse] = [:]
    private static let forSent = Feil("Kan ikke angres lenger")
    /// Det `utfor` kjenner, så React Native kan skjule resten. Prøven tester/edge/hjem_kall_test.ts holder lista lik koden.
    static let kall: [String] = [
        "gjoremal.kryss", "gjoremal.angre", "gjoremal.ny", "gjoremal.fjern", "gjoremal.steg", "gjoremal.angreSteg",
        "gjoremal.plakatNed", "gjoremal.plakatOpp", "handle.leggTil", "handle.kryss", "handle.slett", "handle.angre",
        "huske.leggTil", "huske.kryss", "huske.slett", "huske.angre", "beskjed.angre", "beskjed.send",
        "beskjed.hjerte", "beskjed.fest", "beskjed.sett", "beskjed.fjern", "beskjed.spill", "kamera.ta",
        "hendelse.vis", "hendelse.ny", "hendelse.rediger", "hendelse.dupliser", "hendelse.del", "hendelse.slett",
        "hendelse.angreSlett", "hendelse.flyttDagEtter", "hendelse.angreFlytt", "kalender.alarm", "hendelse.lag", "hendelse.fjernNy", "hendelse.hentMaaned",
        "post.hent", "post.apne", "spotify.spill", "spotify.pause", "spotify.neste", "spotify.forrige",
        "spotify.api", "spotify.loggUt", "bilder.velg", "spotify.loggInn", "fil.send", "fil.hent",
        "fil.slett", "hus.bilde", "bilde.hjerte", "bilde.hent", "hus", "helse.be",
        "hus.data", "bil", "bil.styring", "elisabeth.loggInn", "elisabeth.laasOpp", "elisabeth.visLaast",
        "elisabeth.del", "posisjon", "flis.lag"
    ]

    static func utfor(_ h: String, _ d: [String: Any]) async throws -> [String: Any] {
        let id = d["id"] as? String ?? "", tekst = (d["tekst"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        func trengerTekst(_ maks: Int = 300) throws { if tekst.isEmpty || tekst.count > maks { throw Feil("Mangler tekst") } }
        func trengerTor() throws {
            // Det han har åpnet for Elisabeths profil, kan hun også bruke
            let kilde = h.hasPrefix("gjoremal.") ? "gjoremal" : h.hasPrefix("hendelse.") ? "kalender" : h.hasPrefix("post.") ? "post" : "bare Tor"
            if !RNBro.shared.kanBruke(kilde) || (kilde == "bare Tor" && Vegg.shared.profil != "Tor") { throw Feil("Bare på Tors profil") }
        }
        // Alt som gjør noe, følger kilden det hører til (Tor bestemmer hva Elisabeths profil kan bruke)
        let hører = ["handle": "handleliste", "huske": "huskeliste", "beskjed": "beskjeder", "spotify": "musikk", "bilde": "bilder", "bilder": "bilder", "hus": "hus", "gjoremal": "gjoremal", "hendelse": "kalender", "kalender": "kalender", "post": "post", "bil": "bil", "posisjon": "posisjoner", "kamera": "bilder"]
        if let k = hører[String(h.prefix { $0 != "." })], !RNBro.shared.kanBruke(k) { throw Feil("Ikke tillatt på denne profilen") }
        let lager = Store.shared, handle = HandleLager.felles
        switch h {
        // Gjøreliste og husarbeid
        case "gjoremal.kryss":
            try trengerTor()
            guard await GjorelisteBro.kryss(id) else { throw Feil("Fant ikke gjøremålet") }
            return GjorelisteBro.kanAngres(id) ? angre("gjoremal.angre", ["id": id], frist: viktig) : [:]
        case "gjoremal.angre":
            try trengerTor()
            guard await GjorelisteBro.angre(id) else { throw forSent }
            return [:]
        case "gjoremal.ny":
            try trengerTor(); try trengerTekst()
            let lenke = (d["lenke"] as? String).flatMap { $0.count < 500 && ($0.hasPrefix("brev://") || $0.hasPrefix("https://")) ? $0 : nil }
            var tekst = tekst
            if let e = d["epost"] as? [String: Any], let id = e["id"] as? String, let b = VeggBrev.shared.brev.first(where: { $0.id == id }), Naerhet.shared.nær || RNBro.shared.erFestet(id),
               let l = RNTillatt.adresse("brev", ["sted": "epost", "felt": ["mid": b.messageID]]) { tekst += "\n" + l.absoluteString }
            guard let ny = await GjorelisteBro.ny(tekst + (lenke.map { "\n" + $0 } ?? "")) else { throw Feil("Gjøreliste er ikke klar") }
            return angre("gjoremal.fjern", ["id": ny], frist: viktig).merging(["id": ny]) { a, _ in a }
        case "gjoremal.fjern":
            guard await GjorelisteBro.angre(id) else { throw forSent }
            return [:]
        case "gjoremal.steg":
            try trengerTor()
            guard await GjorelisteBro.steg(id) else { throw Feil("Fant ikke steget") }
            return GjorelisteBro.kanAngres(id) ? angre("gjoremal.angreSteg", ["id": id], frist: viktig) : [:]
        case "gjoremal.angreSteg":
            guard await GjorelisteBro.angre(id) else { throw forSent }
            return [:]
        case "gjoremal.plakatNed", "gjoremal.plakatOpp":
            try trengerTor()
            GjorelisteBro.settPlakat(nede: h == "gjoremal.plakatNed")
            return angre(h == "gjoremal.plakatNed" ? "gjoremal.plakatOpp" : "gjoremal.plakatNed", [:])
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
            return angre("handle.angre", ["id": id], frist: vanlig - 1)   // den felles lista holder den i seks sekunder
        case "handle.angre":
            guard handle.angre?.vare.id == id else { throw forSent }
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
            lager.slettMedFrist(r, vanlig + 1)
            return angre("huske.angre", ["id": id], frist: vanlig)
        case "huske.angre", "beskjed.angre":
            guard lager.angreVentende(id) else { throw forSent }
            return [:]
        // Beskjeder. Avsenderen er alltid profilen som vises.
        case "beskjed.send":
            // En talebeskjed eller et bilde kan stå uten tekst. Fila er alt lagt i den private mappa med «fil.send».
            let lyd = d["lyd"] as? String, bilde = d["bilde"] as? String
            if lyd == nil, bilde == nil { try trengerTekst(1000) }
            guard tekst.count <= 1000 else { throw Feil("For lang") }
            let til = d["til"] as? String ?? "Alle"
            guard ["Alle", "Tor", "Elisabeth"].contains(til) else { throw Feil("Ukjent mottaker") }
            _ = await lager.send(fra: Vegg.shared.profil, til: til, tekst: tekst.isEmpty ? nil : tekst, tegning: nil, lyd: lyd, bilde: bilde)
            guard let ny = lager.beskjeder.first?.id else { return [:] }
            return angre("beskjed.fjern", ["id": ny]).merging(["id": ny]) { a, _ in a }
        case "beskjed.hjerte", "beskjed.fest":
            let på = d["paa"] as? Bool ?? true
            guard await lager.merk(id, h == "beskjed.hjerte" ? "hjerte" : "festet", på) else { throw Feil("Fant ikke beskjeden") }
            return angre(h, ["id": id, "paa": !på])
        case "beskjed.sett":
            guard let b = lager.beskjeder.first(where: { $0.id == id }) else { throw Feil("Fant ikke beskjeden") }
            await lager.merkSett(b)
            return [:]
        case "beskjed.fjern":
            guard let b = lager.beskjeder.first(where: { $0.id == id }) else { throw Feil("Fant ikke beskjeden") }
            lager.fjernMedFrist(b, viktig + 1)
            return angre("beskjed.angre", ["id": id], frist: viktig)
        case "beskjed.spill":
            guard let lyd = lager.beskjeder.first(where: { $0.id == id })?.lyd else { throw Feil("Beskjeden har ingen lyd") }
            guard let adresse = (try await RNFiler.hent(lyd))["adresse"] as? String, let url = URL(string: adresse) else { throw Feil("Fant ikke opptaket") }
            RNLyd.shared.stopp()
            try await RNLyd.shared.spill("", styrke: 1, ganger: 1, adresse: url)
            return [:]
        case "kamera.ta":
            // Kameraet i galleriet, med nedtelling. Fra Bilder-flisa lagres det i Bilder, som før. Ellers (gjesteboka, Plattingen)
            // bare i den private mappa. Id-en kan alltid slås opp med «fil.hent».
            guard let foto = await RNKamera.shared.ta() else { return ["avbrutt": true] }
            if d["til"] as? String == "gjestebok" || (d["kilde"] == nil && d["album"] == nil) { return try await RNFiler.nytt(foto) }
            var f = RNBro.shared.flis(.bilder) ?? VeggFlis(type: .bilder, x: 0, y: 0, b: 1, h: 1)
            if let k = d["kilde"] as? String { f.kilde = k }
            if let a = d["album"] as? String { f.album = a }
            let r = try await f.gallerikilde.lagre(foto)
            Task { await RNData.shared.oppdater("bilder") }
            var o = try RNFiler.midlertidig(foto)
            o["bilde"] = r.bilde.id
            o["melding"] = r.melding
            return o
        // Kalender og e-post
        case "hendelse.vis": try trengerTor(); RNBro.shared.visSide = .hendelse(id); return [:]
        case "hendelse.ny":
            try trengerTor()
            RNBro.shared.visSide = .nyHendelse((d["dato"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) } ?? .now, String((d["tittel"] as? String ?? "").prefix(200)))
            return [:]
        case "hendelse.rediger", "hendelse.dupliser", "hendelse.del":
            try trengerTor()
            let e = try finnHendelse(id)
            if h == "hendelse.rediger", !VeggKalender.shared.lager.kanEndres(e) { throw Feil("Kan ikke endres herfra") }
            RNBro.shared.visSide = h == "hendelse.rediger" ? .rediger(id) : h == "hendelse.dupliser" ? .dupliser(id) : .del(id)
            return [:]
        case "hendelse.slett":
            try trengerTor()
            let e = try finnHendelse(id), kal = VeggKalender.shared.lager
            guard kal.kanEndres(e) else { throw Feil("Kan ikke slettes herfra") }
            // Serier og møter med andre: de samme spørsmålene som i Almanakk
            if SlettValg.trengerValg(e) { RNBro.shared.visSide = .slett(id); return ["spor": true] }
            return kal.slettIBakgrunnen(e, scope: .this, send: false, angretid: viktig + 1) ? angre("hendelse.angreSlett", ["id": id], frist: viktig) : [:]
        case "hendelse.angreSlett":
            try trengerTor()
            guard VeggKalender.shared.lager.angreSlett(id) else { throw forSent }
            return [:]
        case "hendelse.flyttDagEtter":
            try trengerTor()
            let e = try finnHendelse(id), kal = VeggKalender.shared.lager
            guard kal.kanEndres(e) else { throw Feil("Kan ikke flyttes herfra") }
            if SlettValg.trengerValg(e) { RNBro.shared.visSide = .rediger(id); return ["spor": true] }
            guard let f = kal.flyttTilDagenEtter(e) else { throw Feil("Kan ikke flyttes herfra") }
            flyttet[id] = f
            Task { try? await Task.sleep(for: .seconds(viktig + 1)); if flyttet[id] == f { flyttet[id] = nil } }
            return angre("hendelse.angreFlytt", ["id": id], frist: viktig)
        case "hendelse.angreFlytt":
            try trengerTor()
            guard let f = flyttet.removeValue(forKey: id), VeggKalender.shared.lager.angreFlytt(f) else { throw forSent }
            return [:]
        case "kalender.alarm":
            // Som i Almanakk: Klokke åpnes, og alarmen regnes som satt
            try trengerTor()
            AlarmMerker.shared.merkSatt(try finnHendelse(id))
            await RNData.shared.oppdater("kalender")
            guard await withCheckedContinuation({ c in AlarmMerker.apneKlokke { c.resume(returning: $0) } }) else { throw Feil("Fikk ikke åpnet Klokke") }
            return [:]
        // Rett i kalenderen, uten påminnelse og uten andre deltakere (Date Night)
        case "hendelse.lag":
            try trengerTor()
            let kal = VeggKalender.shared.lager, tittel = String((d["tittel"] as? String ?? "").prefix(200))
            guard !tittel.isEmpty, let start = d["start"] as? Double, let slutt = d["slutt"] as? Double, slutt > start, start.isFinite, slutt.isFinite else { throw Feil("Mangler tid") }
            let mål = (d["kalender"] as? String).flatMap(kal.calendar) ?? kal.calendars.first { $0.eier == true && $0.writable && !JobbNotat.erJobb($0.name) }
            guard let mål, mål.eier == true, mål.writable else { throw Feil("Fant ikke en kalender å skrive i") }
            var u = EventDraft(title: tittel, start: Date(timeIntervalSince1970: start / 1000), end: Date(timeIntervalSince1970: slutt / 1000))
            u.allDay = d["heldag"] as? Bool ?? false
            u.location = String((d["sted"] as? String ?? "").prefix(200))
            let ny = kal.lagreIBakgrunnen(u, in: mål, scope: .this, send: false)
            return angre("hendelse.fjernNy", ["id": ny, "tittel": tittel, "start": start]).merging(["id": ny]) { a, _ in a }
        case "hendelse.fjernNy":
            try trengerTor()
            // Google kan ha gitt den en ny id imens
            let kal = VeggKalender.shared.lager, start = Date(timeIntervalSince1970: (d["start"] as? Double ?? 0) / 1000)
            guard let e = kal.event(id) ?? kal.events(on: start).first(where: { $0.title == d["tittel"] as? String && abs($0.start.timeIntervalSince(start)) < 1 }) else { throw Feil("Fant ikke hendelsen") }
            kal.slettIBakgrunnen(e, scope: .this, send: false)
            return [:]
        case "hendelse.hentMaaned":
            try trengerTor()
            await VeggKalender.shared.lager.ensureLoaded(around: Date(timeIntervalSince1970: (d["dag"] as? Double ?? Date().timeIntervalSince1970 * 1000) / 1000))
            return [:]
        case "post.hent": return ["epost": try await post(id, d["konto"] as? String ?? "")]
        case "post.apne":
            guard RNData.shared.åpning("post") == .alltid || RNBro.shared.erFestet(id) else { throw Feil("Lås opp veggen først") }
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
        case "spotify.api":
            return ["svar": try await SpotifyStyrer.shared.api(d["metode"] as? String ?? "GET", d["sti"] as? String ?? "", d["sporring"] as? [String: String] ?? [:], d["kropp"])]
        case "spotify.loggUt": SpotifyStyrer.shared.loggUtLister(); return [:]
        case "bilder.velg":
            // Googles egen velger. Appen får bare bildene han velger der.
            guard GoogleFoto.shared.status == .klar else { throw Feil("Velgeren er åpen fra før") }
            GoogleFoto.shared.velg(); return [:]
        case "spotify.loggInn": Task { await SpotifyStyrer.shared.loggInn() }; return [:]
        // Filer og bilder
        case "fil.send": return try await RNFiler.send(d["adresse"] as? String ?? "")
        case "fil.hent": return try await RNFiler.hent(id)
        case "fil.slett": try await RNFiler.slett(id); return [:]
        case "hus.bilde": return try await RNFiler.hus(d["navn"] as? String ?? "")
        case "bilde.hjerte":
            guard await Album.favoritt(id, d["paa"] as? Bool ?? true) else { throw Feil("Fikk ikke endret bildet") }
            return angre("bilde.hjerte", ["id": id, "paa": !(d["paa"] as? Bool ?? true)])
        case "bilde.hent":
            var f = VeggFlis(type: .bilder, x: 0, y: 0, b: 1, h: 1)
            f.album = d["album"] as? String; f.kilde = d["kilde"] as? String
            return ["bilder": await RNData.shared.bilder(f, antall: d["antall"] as? Int ?? 5, tilfeldig: d["tilfeldig"] as? Bool ?? true)]
        // Huset og bilen
        case "hus":
            guard RNBro.shared.kanBruke("hus") else { throw Feil("Ikke tillatt på denne profilen") }
            return try await RNHusStyrer.shared.kall(d)
        case "helse.be":
            // Spør bare når han legger til en flis som trenger målingen
            try await RNHelse.shared.be(d["maalinger"] as? [String] ?? [])
            for n in d["maalinger"] as? [String] ?? [] { await RNData.shared.oppdater(RNHelse.foran + n) }
            return [:]
        case "hus.data":
            // Navngitte lister på serveren (strøm, tidsplaner). Nye trenger ikke nytt bygg.
            guard RNBro.shared.kanBruke("hus"), let n = d["navn"] as? String, n.count < 40 else { throw Feil("Ikke tillatt på denne profilen") }
            guard let o = try JSONSerialization.jsonObject(with: try await API.shared.funksjon("hus-data", ["navn": n])) as? [String: Any], let l = o["data"] else { throw Feil("Fikk ikke svar") }
            return ["liste": l]
        case "bil": return try await Bilnøkkel.shared.kall(d["handling"] as? String ?? "")
        case "bil.styring":
            try trengerTor()
            await Bilnøkkel.shared.meldInn(tving: true)
            guard Bilnøkkel.shared.godkjent else { throw Feil(Bilnøkkel.shared.melding ?? "Fikk ikke svar") }
            return [:]
        case "elisabeth.loggInn", "elisabeth.laasOpp": RNBro.shared.visSide = .elisabeth; return [:]
        case "elisabeth.visLaast":
            // Hun velger selv at flisa skal synes når veggen er låst
            guard ElisabethOkt.shared.visLåst(d["kilde"] as? String ?? "", d["flis"] as? String ?? "", d["paa"] as? Bool ?? false) else { throw Feil("Bare Elisabeth kan velge dette, på sin egen profil") }
            return angre("elisabeth.visLaast", ["kilde": d["kilde"] ?? "", "flis": d["flis"] ?? "", "paa": !(d["paa"] as? Bool ?? false)])
        case "elisabeth.del":
            guard ElisabethOkt.shared.del(d["kilde"] as? String ?? "", d["flis"] as? String ?? "", d["paa"] as? Bool ?? false) else { throw Feil("Bare Elisabeth kan dele, på sin egen profil") }
            return angre("elisabeth.del", ["kilde": d["kilde"] ?? "", "flis": d["flis"] ?? "", "paa": !(d["paa"] as? Bool ?? false)])
        case "posisjon": await lager.settPosisjon(); return [:]
        // Edge-funksjonen for «Lag din egen flis»
        case "flis.lag":
            guard JSONSerialization.isValidJSONObject(d) else { throw Feil("Ugyldig") }
            let svar = try await API.shared.egenFunksjon("hjem-flis", d)
            return ["svar": try JSONSerialization.jsonObject(with: svar)]
        default: throw Feil("Denne versjonen kan ikke «\(h)»")
        }
    }

    private static func finnHendelse(_ id: String) throws -> CalEvent {
        guard let e = VeggKalender.shared.lager.event(id) else { throw Feil("Fant ikke hendelsen") }
        return e
    }

    /// Én e-post, med teksten. Lagres aldri. Er veggen låst, bare den som er festet med «Vis alltid».
    private static func post(_ id: String, _ konto: String) async throws -> [String: Any] {
        guard RNBro.shared.kanBruke("post"), Naerhet.shared.nær || RNBro.shared.erFestet(id) else { throw Feil("Lås opp veggen først") }
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { throw Feil("Ugyldig") }
        RNRest.lestAnnet = true
        let e = try await VeggBrev.shared.hentEn(id, konto: konto)
        // Låst mens den ble hentet
        guard Naerhet.shared.nær || RNBro.shared.erFestet(id) else { throw Feil("Lås opp veggen først") }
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
        RNHusdata.shared.visLokalt(ider, tjeneste: tjeneste, data)
        let n = domene + tjeneste + ider.joined(separator: ",")
        return try await withCheckedThrowingContinuation { c in
            // Et nyere tall tar over for det som ikke er sendt
            // og havner bakerst: på, av og på igjen skal ende som på
            if let gammel = neste[n] { gammel.svar.resume(returning: ["erstattet": true]); rekke.removeAll { $0 == n } }
            rekke.append(n)
            neste[n] = (trygt, c)
            if !går { går = true; Task { await send() } }
        }
    }

    private func send() async {
        while let n = rekke.first {
            rekke.removeFirst()
            guard let k = neste.removeValue(forKey: n) else { continue }
            do {
                try await API.shared.funksjon("ha-tjeneste", k.kall.merging(["v": 2]) { a, _ in a })
                k.svar.resume(returning: [:])
            } catch {
                k.svar.resume(throwing: error)
                await RNHusdata.shared.hent()   // tilbake til det huset faktisk står i
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        går = false
        // Bekreft med det huset selv sier, når det har fått tid til å endre seg
        try? await Task.sleep(for: .seconds(1.2))
        if !går { await RNHusdata.shared.hent() }
    }
}
