import Felles
import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Handle: den delte dagligvarelista (Tor 21.12.2026, skisse 3A)
//
// Synkronisert mappe (som felles/Kalender): kompileres rett inn i Handle, og etter hvert Hjem og Gjøreliste,
// så alle viser nøyaktig samme side. Dataene er tabellen hjem_liste med liste = 'handle'.
// Alt her heter Handle…, så navnene ikke kolliderer med appenes egne `Store`, `API` og `ListeRad`.

/// Én vare på lista (en rad i hjem_liste).
struct HandleVare: Codable, Identifiable, Equatable {
    var id: String
    var tekst: String
    var done: Bool
    var done_at: String?
    var laget_av: String?
    var created_at: String
    /// Butikken varen står under, og Haikus forslag som venter (Tor 31.12.2026)
    var butikk: String? = nil
    var forslag_butikk: String? = nil
    var forslag_tid: String? = nil
}

/// En vare som er kjøpt før (fra databasefunksjonen handle_varer) – til «Pleier å kjøpe» og forslagene.
struct HandleKjent: Codable, Identifiable, Equatable {
    var tekst: String
    var ganger: Int
    var id: String { tekst.lowercased() }
}

/// Det appen rundt gir lista: innloggingen og hva som skjer når noe er endret.
enum HandleOppsett {
    /// Gyldig tilgangsnøkkel for Supabase (appens egen innlogging). nil = ikke logget inn.
    nonisolated(unsafe) static var tilgang: (@Sendable () async -> String?)?
    /// Bare Handle-appen: serveren avviste nøkkelen (401). Gir en fornyet nøkkel, eller nil når han må logge inn eller
    /// skrive koden fra Proton (29.12.2026). Hjem og Gjøreliste fornyer gjennom sine egne kall.
    nonisolated(unsafe) static var etterAvslag: (@Sendable (String) async -> String?)?
    /// Kalles etter at en endring er lagret på enheten (Hjem oppdaterer widgeten, Gjøreliste raden sin).
    nonisolated(unsafe) static var etterEndring: (@MainActor @Sendable () -> Void)?
    /// Bare Handle-appen: «Logg ut» i innstillingene. nil = raden vises ikke (Hjem og Gjøreliste har sin egen).
    nonisolated(unsafe) static var loggUt: (@MainActor @Sendable () -> Void)?
    /// iPhone har sin egen visning av lista (skisse 31.12.2026). iPad og Mac har den som før.
    @MainActor static var telefon: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }
    #if os(iOS)
    /// Bare Handle-appen: arket som leser varer ut av en lang tekst som limes inn i varefeltet.
    nonisolated(unsafe) static var lesArk: (@MainActor @Sendable (String, @escaping @MainActor ([String]) -> Void) -> AnyView)?
    #endif
    /// Bare Handle på iPhone: bryteren «Ring meg ved butikken» (Tor 23.12.2026).
    nonisolated(unsafe) static var ringValg = false
    nonisolated(unsafe) static var ringEndret: (@MainActor @Sendable () async -> Void)?
    static let ringNokkel = "handle.ring"
    /// Bare Handle på iPhone: arket bak «Logg inn» når innloggingen er gått ut mens lista står. nil = ingen rad
    /// (Mac har sin faste linje nederst, Hjem og Gjøreliste sin egen innlogging).
    nonisolated(unsafe) static var loggInnArk: (@MainActor @Sendable () -> AnyView)?
    /// Bare Handle på iPhone: mørkere grønn bak hvit tekst på fylte knapper (den lyse grønne i mørk modus ga
    /// kontrast 1,9:1). Samme farge som de fylte knappene i Handle for Mac.
    nonisolated(unsafe) static var knappFarge: Color?
    #if os(iOS)
    /// Bare Handle-appen: de fem knappene under feltet i «Ny vare» (31.12.2026). Hjem og Gjøreliste mangler
    /// tilgangen til kameraet, så de setter den aldri. Får «disse ble lagt til» og «lukk Ny vare».
    nonisolated(unsafe) static var smartRad: (@MainActor @Sendable (@escaping @MainActor ([String]) -> Void,
                                                                    @escaping @MainActor () -> Void) -> AnyView)?
    #endif
}

/// Feilen i banneret øverst: hvilken tjeneste, feilkoden og hva som skjedde (designreglene 7b).
struct HandleFeil: Identifiable, Equatable {
    let id = UUID()
    var tjeneste: String
    var kode: String
    var tekst: String
    /// Endringer serveren avviste. «Prøv igjen» legger dem i køen på nytt.
    var avvist: [VentendeOp] = []
    var varenavn: [String] = []

    static func == (a: HandleFeil, b: HandleFeil) -> Bool { a.id == b.id }
}

/// Det som står i angre-boblen nederst.
struct HandleAngre: Identifiable, Equatable {
    enum Art: Equatable { case handlet, slettet, flyttet }
    let id = UUID()
    var art: Art
    var vare: HandleVare
    /// .flyttet: alle varene som ble sortert, og navnet på butikken når de gikk til samme
    var flyttet: [HandleVare] = []
    var butikk: String? = nil
    /// .slettet: flere varer som ble fjernet samtidig med `vare` (kjøleskapet)
    var flere: [HandleVare] = []
    var alle: [HandleVare] { [vare] + flere }
}

private struct HandleBuffer: Codable {
    var varer: [HandleVare] = []
    var kjente: [HandleKjent] = []
    var handlet: [HandleVare] = []
    var ko: [VentendeOp] = []
    var oppdatert: Date?
    var butikker: [HandleButikk]?
    var sortering: HandleSortering?
}

private enum HandleNettFeil: Error {
    case ikkeInnlogget
    case http(Int, String)
}

@MainActor
final class HandleLager: ObservableObject {
    static let felles = HandleLager()

    /// Alt som står på lista nå (ikke krysset av), eldste først.
    @Published private(set) var varer: [HandleVare] = []
    /// Tidligere kjøp, vanligste først.
    @Published private(set) var kjente: [HandleKjent] = []
    /// Det som er handlet de siste ukene, nyeste først (klokka i søylen).
    @Published private(set) var handlet: [HandleVare] = []
    @Published private(set) var ko: [VentendeOp] = []
    /// Når lista sist ble hentet. Ikke @Published: skjermene skal ikke tegnes på nytt hvert minutt bare fordi klokka går.
    private(set) var oppdatert: Date? {
        get { UserDefaults.standard.object(forKey: "handle.oppdatert") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "handle.oppdatert") }
    }
    /// Når «Handlet» og tidligere kjøp sist ble hentet (de endres sjelden)
    private var sistAlt: Date?
    @Published private(set) var lastet = false
    /// Satt når siste forsøk mot serveren feilet på grunn av nett («Uten nett», «Får ikke kontakt»).
    @Published private(set) var frakoblet: String?
    @Published var feil: HandleFeil?
    @Published var angre: HandleAngre?
    /// Innloggingen mangler eller er gått ut – appen viser «Logg inn» i hovedvinduet.
    @Published var utlogget = false
    /// Butikkene og sorteringsvalgene. Tomt på Mac (og for Elisabeth): da er lista som før.
    @Published var butikker: [HandleButikk] = []
    @Published var sortering = HandleSortering()
    var sorterer = false
    /// Varer den andre har lagt til mens appen var oppe (Tor 31.12.2026)
    @Published var nye = Set<String>()
    var sett: Set<String>?
    @Published var slettetButikk: HandleButikk?
    var forsokt = Set<String>()

    /// Hvem som bruker denne enheten («Tor» eller «Elisabeth»). Hjem bruker samme nøkkel («hvem»).
    /// Leses hver gang, så et bytte i Hjems egne innstillinger gjelder her også.
    var hvem: String {
        get { UserDefaults.standard.string(forKey: "hvem") ?? "Tor" }
        set { objectWillChange.send(); UserDefaults.standard.set(newValue, forKey: "hvem") }
    }

    private static let tabell = "hjem_liste"
    private var endringsNr = 0
    /// Navnet på varer som er krysset av eller slettet, så en avvist endring kan si hvilken vare det gjaldt
    private var navnPaaRad: [String: String] = [:]
    private var sender = false

    private static let fil: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("handle-lager.json")
    }()

    init() {
        if let d = try? Data(contentsOf: Self.fil), let b = try? JSONDecoder().decode(HandleBuffer.self, from: d) {
            varer = b.varer; kjente = b.kjente; handlet = b.handlet; ko = b.ko
            butikker = b.butikker ?? []; sortering = b.sortering ?? HandleSortering()
            if oppdatert == nil, let o = b.oppdatert { oppdatert = o }
            lastet = oppdatert != nil
        } else if let d = try? Data(contentsOf: Self.fil), let reddet = Lagringsko.reddKo(fra: d, nokkel: "ko", app: "Handle") {
            // Fila finnes, men lar seg ikke lese: køen med endringer uten nett reddes for seg (ff-felles-1)
            ko = reddet
        }
    }

    func lagre() {
        let b = HandleBuffer(varer: varer, kjente: kjente, handlet: handlet, ko: ko, oppdatert: nil, butikker: butikker, sortering: sortering)
        if let d = try? JSONEncoder().encode(b) { try? d.write(to: Self.fil, options: .atomic) }
    }

    /// Endrer en vare som står på lista (butikk og forslag).
    func endreVare(_ id: String, _ endring: (inout HandleVare) -> Void) {
        guard let i = varer.firstIndex(where: { $0.id == id }) else { return }
        endring(&varer[i])
    }

    // MARK: Det skjermene viser

    /// «Pleier å kjøpe»: de vanligste tidligere varene som ikke står på lista nå.
    var pleier: [HandleKjent] { pleierAaKjope(3) }

    func pleierAaKjope(_ antall: Int) -> [HandleKjent] {
        let paa = Set(varer.map { $0.tekst.lowercased() })
        return Array(kjente.filter { !paa.contains($0.id) }.prefix(antall))
    }

    /// «Handlet» med én rad per vare (den siste gangen den ble handlet).
    var handletPerVare: [HandleVare] {
        var sett = Set<String>()
        return handlet.filter { sett.insert($0.tekst.lowercased()).inserted }
    }

    /// Forslag mens han skriver: tidligere varer som begynner med (eller inneholder) teksten og ikke står på lista.
    func forslag(_ sok: String) -> [HandleKjent] {
        let s = sok.trimmingCharacters(in: .whitespaces).lowercased()
        let paa = Set(varer.map { $0.tekst.lowercased() })
        let ledige = kjente.filter { !paa.contains($0.id) }
        guard !s.isEmpty else { return Array(ledige.prefix(6)) }
        let starter = ledige.filter { $0.id.hasPrefix(s) }
        let inneholder = ledige.filter { !$0.id.hasPrefix(s) && $0.id.contains(s) }
        return Array((starter + inneholder).filter { $0.id != s }.prefix(6))
    }

    /// «Melk, egg, kaffe og kattemat» – hele navn, aldri kuttet. Mange varer: de fem første «og 7 til».
    static func varetekst(_ navn: [String]) -> String {
        guard let forste = navn.first else { return "" }
        // En lenke nevnes med det korte navnet, aldri hele adressen (Tor 30.12.2026)
        var deler = [HandleLenke.kortnavn(forste)] + navn.dropFirst().map { midtISetning(HandleLenke.kortnavn($0)) }
        if deler.count > 6 {
            let rest = deler.count - 5
            deler = Array(deler.prefix(5)) + ["\(rest) til"]
        }
        if deler.count == 1 { return deler[0] }
        return deler.dropLast().joined(separator: ", ") + " og " + (deler.last ?? "")
    }

    /// Liten forbokstav midt i oppramsingen, men forkortelser beholdes («OLW-chips», «TV-pute», «C-vitamin»).
    static func midtISetning(_ navn: String) -> String {
        let resten = navn.prefix { !$0.isWhitespace }.dropFirst()
        if resten.first == "-" || resten.contains(where: \.isUppercase) { return navn }
        return navn.prefix(1).lowercased() + navn.dropFirst()
    }

    var ventendeTekst: String { ko.count == 1 ? "1 endring sendes når nettet er tilbake." : "\(ko.count) endringer sendes når nettet er tilbake." }

    // MARK: Endringer (alt lagres på enheten med en gang og sendes når det er nett)

    enum LagtTil { case ny, fantes, tom }

    /// Legger en vare på lista. Står den der fra før, legges den ikke inn to ganger.
    @discardableResult
    func leggTil(_ tekst: String, butikk valgt: String? = nil, onske: String = "") -> LagtTil {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .tom }
        if varer.contains(where: { $0.tekst.lowercased() == t.lowercased() }) { return .fantes }
        let id = UUID().uuidString.lowercased()
        let naa = Self.iso()
        // Butikken: den han skrev, ellers den han sist dro varen til
        let o = onske.trimmingCharacters(in: .whitespacesAndNewlines)
        let treff = butikker.first { $0.navn.compare(o, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }?.id
        let laert = o.isEmpty ? laertButikk(t).flatMap { i in butikker.first { $0.id == i }?.id } : nil
        let hit = valgt ?? treff ?? laert
        if hit == nil, !o.isEmpty { onsker[id] = o }   // Haiku tolker skrivefeil eller lager butikken
        var v = HandleVare(id: id, tekst: t, done: false, done_at: nil, laget_av: hvem, created_at: naa)
        v.butikk = hit
        withAnimation(.snappy) { varer.append(v) }
        var felter: [String: Any] = ["id": id, "liste": "handle", "tekst": t, "laget_av": hvem]
        if let hit { felter["butikk"] = hit; felter["sortert_tid"] = naa }
        iKo(.settInn(Self.tabell, id, felter))
        return .ny
    }

    /// Krysser av: raden klapper sammen, og Angre står i boblen nederst.
    func kryssAv(_ v: HandleVare) {
        guard let i = varer.firstIndex(where: { $0.id == v.id }) else { return }
        fullforAngre()
        HandleRekkefolge.merk(v.tekst)
        navnPaaRad[v.id] = v.tekst
        var ferdig = varer[i]
        let naa = Self.iso()
        ferdig.done = true; ferdig.done_at = naa
        withAnimation(.snappy) {
            varer.remove(at: i)
            handlet.insert(ferdig, at: 0)
            angre = HandleAngre(art: .handlet, vare: ferdig)
        }
        iKo(.oppdater(Self.tabell, v.id, ["done": true, "done_at": naa, "updated_at": naa]))
        // Poengene for tom liste gis av databasen (triggeren hjem_liste_handle_poeng), likt uansett hvilken app han krysser av i.
        skjulAngreOmLitt()
    }

    /// Et forslag han har kjøpt: inn på lista og krysset av i ett.
    func leggTilHandlet(_ tekst: String, butikk: String?) {
        guard leggTil(tekst, butikk: butikk) == .ny, let v = varer.last else { return }
        kryssAv(v)
    }

    /// Trykk på en avkrysset rad: samme vare tilbake på lista, i samme butikk.
    func taTilbake(_ gammel: HandleVare) {
        fullforAngre()
        var v = gammel
        v.done = false; v.done_at = nil
        withAnimation(.snappy) {
            handlet.removeAll { $0.id == v.id }
            if !varer.contains(where: { $0.id == v.id }) { varer.append(v) }
            varer.sort { $0.created_at < $1.created_at }
        }
        iKo(.oppdater(Self.tabell, v.id, ["done": false, "done_at": NSNull(), "updated_at": Self.iso()]))
    }

    /// Butikken han selv har flyttet en vare til.
    func laertButikk(_ tekst: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: "handle.laert") as? [String: String])?[tekst.lowercased()]
    }

    func laer(_ tekst: String, _ butikk: String?) {
        var alle = UserDefaults.standard.dictionary(forKey: "handle.laert") as? [String: String] ?? [:]
        alle[tekst.lowercased()] = butikk
        UserDefaults.standard.set(alle, forKey: "handle.laert")
    }

    /// Butikknavn han har skrevet som ikke traff nøyaktig: sendes med til sorteringen.
    var onsker: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "handle.onsker") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "handle.onsker") }
    }

    /// Sletter en vare (skrevet feil). Slettingen sendes først når angre-boblen er borte.
    func slett(_ v: HandleVare) {
        guard varer.contains(where: { $0.id == v.id }) else { return }
        fullforAngre()
        navnPaaRad[v.id] = v.tekst
        endringsNr += 1
        withAnimation(.snappy) {
            varer.removeAll { $0.id == v.id }
            angre = HandleAngre(art: .slettet, vare: v)
        }
        lagre()
        HandleOppsett.etterEndring?()
        skjulAngreOmLitt()
    }

    /// Fjerner flere varer på en gang («Fjern N fra lista»), med én angre-boble for alle.
    func fjern(_ fjernes: [HandleVare]) {
        let ids = Set(fjernes.map(\.id))
        let treff = varer.filter { ids.contains($0.id) }
        guard let forste = treff.first else { return }
        fullforAngre()
        for v in treff { navnPaaRad[v.id] = v.tekst }
        endringsNr += 1
        withAnimation(.snappy) {
            varer.removeAll { ids.contains($0.id) }
            angre = HandleAngre(art: .slettet, vare: forste, flere: Array(treff.dropFirst()))
        }
        lagre()
        HandleOppsett.etterEndring?()
        skjulAngreOmLitt()
    }

    /// «Angre» i boblen: varen kommer tilbake på lista.
    func angreSiste() {
        guard let a = angre else { return }
        if a.art == .flyttet { angreFlytting(a); return }
        var v = a.vare
        v.done = false; v.done_at = nil
        withAnimation(.snappy) {
            angre = nil
            handlet.removeAll { $0.id == v.id }
            for r in [v] + a.flere where !varer.contains(where: { $0.id == r.id }) { varer.append(r) }
            varer.sort { $0.created_at < $1.created_at }
        }
        switch a.art {
        case .handlet: iKo(.oppdater(Self.tabell, v.id, ["done": false, "done_at": NSNull(), "updated_at": Self.iso()]))
        case .slettet: endringsNr += 1; lagre(); HandleOppsett.etterEndring?()
        case .flyttet: break
        }
    }

    /// Legger en vare som er handlet før, på lista igjen (fra «Handlet» og «Pleier å kjøpe»).
    @discardableResult
    func leggPaaIgjen(_ tekst: String) -> LagtTil { leggTil(tekst) }

    /// Gjør ferdig det som står i angre-boblen: en sletting legges i køen. Kalles når tiden er ute, ved neste
    /// handling og når appen legges bort, så slettingen ikke går tapt om appen lukkes innen seks sekunder.
    func fullforAngre() {
        guard let a = angre else { return }
        withAnimation(.snappy) { angre = nil }
        if a.art == .slettet { for v in a.alle { iKo(.slett(Self.tabell, v.id)) } }
    }

    func skjulAngreOmLitt() {
        guard let id = angre?.id else { return }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))   // angre-boblen står i seks sekunder, som i Mail
            guard let self, self.angre?.id == id else { return }
            self.fullforAngre()
        }
    }

    func iKo(_ op: VentendeOp) {
        endringsNr += 1
        glemAvvist(op)
        Lagringsko.leggTil(op, i: &ko, sender: sender)
        lagre()
        HandleOppsett.etterEndring?()
        Task { await sendVentende() }
    }

    // MARK: Nett

    /// Sender det som venter, i rekkefølge. Stopper ved første feil som skyldes nett.
    func sendVentende() async {
        guard !sender else { return }
        sender = true
        defer { sender = false }
        while let e = ko.first {
            if let i = ko.firstIndex(where: { $0.id == e.id }) { ko[i].forsokt = true; lagre() }
            do {
                switch e.art {
                case .settInn:
                    try await rest("POST", e.tabell, query: [URLQueryItem(name: "on_conflict", value: "id")], body: e.felter,
                                   prefer: "resolution=ignore-duplicates,return=minimal")
                case .oppdater:
                    try await rest("PATCH", e.tabell, query: [URLQueryItem(name: "id", value: "eq.\(e.radId)")], body: e.felter,
                                   prefer: "return=minimal")
                case .slett:
                    try await rest("DELETE", e.tabell, query: [URLQueryItem(name: "id", value: "eq.\(e.radId)")], body: nil,
                                   prefer: "return=minimal")
                }
                ko.removeAll { $0.id == e.id }
                // En henting som gikk samtidig, kan ha lest lista før denne endringen: da brukes ikke svaret, ellers
                // dukket en avkrysset vare opp igjen til neste henting (kontroll 22.12.2026)
                endringsNr += 1
                lagre()
                // Køen er tom: appen rundt kan hente sine egne tall på nytt (Hjem: widgeten og flisene)
                if ko.isEmpty { HandleOppsett.etterEndring?() }
                #if os(iOS)
                if ko.isEmpty, e.art == .settInn, e.tabell == Self.tabell { Task { await sorter() } }
                #endif
            } catch HandleNettFeil.ikkeInnlogget {
                utlogget = true; return
            } catch let u as URLError {
                frakoblet = Self.frakobletTekst(u); return
            } catch HandleNettFeil.http(let kode, _) where Lagringsko.midlertidig(httpKode: kode) {
                frakoblet = "Får ikke kontakt med serveren"; return
            } catch let avvist as HandleNettFeil {   // sjekk-ok: bare 4xx utenom 401, 408 og 429 kommer hit – nett, 5xx og utløpt innlogging er tatt over
                // Serveren har avvist selve endringen: ta den ut, så køen ikke låser seg, og si fra i banneret.
                ko.removeAll { $0.id == e.id }
                lagre()
                visAvvist(e, avvist)
            } catch {
                // Ukjent feil: behold endringen og prøv igjen ved neste henting.
                frakoblet = "Får ikke kontakt"; return
            }
        }
    }

    /// Henter lista. Det som venter på å bli sendt, blir stående på skjermen.
    /// `alt`: hent også «Handlet» og tidligere kjøp nå (når lista åpnes eller dras ned). Ellers hentes de høyst hvert
    /// tiende minutt – de endres sjelden – og bare det som faktisk er endret, tegnes og lagres (funn yt-handle-2).
    func last(alt: Bool = false) async {
        guard HandleOppsett.tilgang != nil else { return }
        await sendVentende()
        let nr = endringsNr
        let medAlt = alt || sistAlt.map { Date().timeIntervalSince($0) > 600 } ?? true
        do {
            let felt = "id,tekst,done,done_at,laget_av,created_at,butikk,forslag_butikk,forslag_tid"
            async let aapne: [HandleVare] = hent(Self.tabell, [
                URLQueryItem(name: "select", value: felt),
                URLQueryItem(name: "liste", value: "eq.handle"),
                URLQueryItem(name: "done", value: "eq.false"),
                URLQueryItem(name: "order", value: "created_at"),
            ])
            var f: [HandleVare]?
            var k: [HandleKjent]?
            if medAlt {
                let siden = Self.iso(Date().addingTimeInterval(-30 * 24 * 3600))
                async let ferdige: [HandleVare] = hent(Self.tabell, [
                    URLQueryItem(name: "select", value: felt),
                    URLQueryItem(name: "liste", value: "eq.handle"),
                    URLQueryItem(name: "done", value: "eq.true"),
                    URLQueryItem(name: "done_at", value: "gte.\(siden)"),
                    URLQueryItem(name: "order", value: "done_at.desc"),
                    URLQueryItem(name: "limit", value: "100"),
                ])
                async let kjent: [HandleKjent] = hentKjente()
                f = try await ferdige
                k = try await kjent
            }
            let a = try await aapne
            if utlogget {
                if nr != endringsNr { return }   // logget ut mens hentingen gikk: innloggingen skal fortsatt vises (kontroll 22.12.2026)
                utlogget = false
            }
            if frakoblet != nil { frakoblet = nil }
            var endret = false
            if nr == endringsNr, ko.isEmpty {
                var nye = a
                if let ang = angre, ang.art == .slettet { let borte = Set(ang.alle.map(\.id)); nye.removeAll { borte.contains($0.id) } }
                if nye != varer { withAnimation(.snappy) { varer = nye }; endret = true }
                if let f, f != handlet { handlet = f; endret = true }
                if let k, k != kjente { kjente = k; endret = true }
                if medAlt { sistAlt = Date() }
            }
            oppdatert = Date()
            if !lastet { lastet = true }
            if endret { lagre(); HandleOppsett.etterEndring?() }
            #if os(iOS)
            if medAlt { await hentButikker() }
            merkNye()
            brukForfalte()
            await sorter()
            #endif
        } catch HandleNettFeil.ikkeInnlogget {
            utlogget = true
        } catch is CancellationError {
        } catch let u as URLError where u.code == .cancelled {
        } catch let u as URLError {
            frakoblet = Self.frakobletTekst(u)
        } catch {
            frakoblet = "Får ikke kontakt med serveren"
            if !lastet { visFeil("Henting av handlelista", "Lista kunne ikke hentes.", error, sted: "handle-henting") }
            else { Feillogg.logg("handle-henting", "Henting av handlelista feilet (\(Self.kode(error)))", feil: error) }
        }
    }

    /// Hvor mange endringer som ikke er sendt (en sletting i angre-boblen er med) – til valgboksen før utlogging.
    var antallVenter: Int { ko.count + (angre.map { $0.art == .slettet ? $0.alle.count : 0 } ?? 0) }

    /// Sender det som venter (også en sletting i angre-boblen) og sier om køen ble tom. Brukes før utlogging i Hjem og Gjøreliste.
    func sendForUtlogging() async -> Bool {
        fullforAngre()
        #if os(iOS)
        HandleEkstra.felles.fullforSvar()
        #endif
        while sender { try? await Task.sleep(for: .milliseconds(100)) }
        await sendVentende()
        return ko.isEmpty
    }

    /// Tømmer alt på enheten (når appen logger ut).
    func tomAlt() {
        endringsNr += 1   // en henting som er underveis, skal ikke fylle lista igjen etterpå
        varer = []; kjente = []; handlet = []; ko = []; oppdatert = nil; butikker = []; sortering = HandleSortering(); slettetButikk = nil; forsokt = []; nye = []; sett = nil; sistAlt = nil; lastet = false; angre = nil; feil = nil
        try? FileManager.default.removeItem(at: Self.fil)
        #if os(iOS)
        HandleEkstra.felles.tom()
        #endif
    }

    // MARK: Kontoer (Gjøreliste, 29.12.2026)

    private static func sidefil(_ konto: String) -> URL {
        let navn = Data(konto.lowercased().utf8).map { String(format: "%02x", $0) }.joined()
        return fil.deletingLastPathComponent().appendingPathComponent("handle-lager-\(navn).json")
    }

    /// Kontoen må logge inn igjen, og en annen tar over: lista og køen legges til side. Kall `tomAlt` etterpå.
    func leggTilSide(_ konto: String) {
        fullforAngre()
        lagre()
        try? FileManager.default.removeItem(at: Self.sidefil(konto))
        try? FileManager.default.moveItem(at: Self.fil, to: Self.sidefil(konto))
    }

    /// Kontoen er inne igjen: det som ble lagt til side, tas fram, og køen sendes ved neste henting.
    func taFram(_ konto: String) {
        let side = Self.sidefil(konto)
        guard let d = try? Data(contentsOf: side) else { return }
        endringsNr += 1
        if let b = try? JSONDecoder().decode(HandleBuffer.self, from: d) {
            varer = b.varer; kjente = b.kjente; handlet = b.handlet; ko = b.ko
            butikker = b.butikker ?? []; sortering = b.sortering ?? HandleSortering()
        } else { ko = Lagringsko.reddKo(fra: d, nokkel: "ko", app: "Handle") ?? [] }
        lagre()
        try? FileManager.default.removeItem(at: side)
    }

    /// Har han gjort noe nytt med varen etterpå (angret, krysset av på nytt eller slettet), gjelder ikke den avviste endringen lenger.
    private static func foreldet(_ gammel: VentendeOp, av ny: VentendeOp) -> Bool {
        gammel.radId == ny.radId && (ny.art == .slett || (ny.art == .oppdater && gammel.art == .oppdater))
    }

    /// «Prøv igjen» skal ikke gjøre om det han har gjort siden: avviste endringer som er foreldet, tas ut av banneret.
    private func glemAvvist(_ ny: VentendeOp) {
        guard var f = feil, f.avvist.contains(where: { Self.foreldet($0, av: ny) }) else { return }
        f.avvist.removeAll { Self.foreldet($0, av: ny) }
        f.varenavn = navneliste(f.avvist)
        f.tekst = Self.avvistTekst(f.varenavn)
        withAnimation(.snappy) { feil = f.avvist.isEmpty ? nil : f }
    }

    private func navneliste(_ ops: [VentendeOp]) -> [String] {
        ops.compactMap { varenavn($0) }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }

    private static func avvistTekst(_ navn: [String]) -> String {
        navn.isEmpty ? "En endring i handlelista ble avvist."
            : "Serveren avviste endringen av " + navn.map { "«\(HandleLenke.kortnavn($0))»" }.joined(separator: ", ") + "."
    }

    /// Banneret etter en avvist endring: sier hvilken vare, og tar vare på endringen til «Prøv igjen».
    private func visAvvist(_ op: VentendeOp, _ error: Error) {
        // Angret eller slettet mens den ble sendt: det nyeste ligger i køen og sendes etterpå
        if ko.contains(where: { Self.foreldet(op, av: $0) }) {
            Feillogg.logg("handle-sending", "Lagring på serveren feilet (\(Self.kode(error))), men endringen var alt erstattet", feil: error)
            return
        }
        let forrige = feil.flatMap { $0.avvist.isEmpty ? nil : $0 }
        var navn = forrige?.varenavn ?? []
        if let n = varenavn(op), !navn.contains(n) { navn.append(n) }
        visFeil("Lagring på serveren", Self.avvistTekst(navn), error, sted: "handle-sending",
                avvist: (forrige?.avvist ?? []) + [op], varenavn: navn)
    }

    private func varenavn(_ op: VentendeOp) -> String? {
        if let d = op.felter, let f = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let t = f["tekst"] as? String { return t }
        return (varer + handlet).first { $0.id == op.radId }?.tekst ?? navnPaaRad[op.radId]
    }

    /// «Prøv igjen» i banneret: det serveren avviste, legges i køen igjen og sendes, og lista hentes på nytt.
    func provIgjen() {
        fullforAngre()   // en sletting i angre-boblen gjelder: den tar varen ut av det som prøves igjen
        let avvist = feil?.avvist ?? []
        withAnimation(.snappy) { feil = nil }
        for var op in avvist {
            // Har han lagt varen inn på nytt i mellomtiden, skal den ikke stå to ganger
            if op.art == .settInn, let n = varenavn(op)?.lowercased(),
               varer.contains(where: { $0.id != op.radId && $0.tekst.lowercased() == n }) { continue }
            op.forsokt = nil
            endringsNr += 1
            Lagringsko.leggTil(op, i: &ko, sender: sender)
            // Krysset av etter at innleggingen ble avvist: varen skal ikke komme tilbake på lista
            if op.art == .settInn, let v = handlet.first(where: { $0.id == op.radId }), let naar = v.done_at {
                Lagringsko.leggTil(.oppdater(Self.tabell, v.id, ["done": true, "done_at": naar, "updated_at": naar]), i: &ko, sender: sender)
            }
        }
        if !avvist.isEmpty { lagre(); HandleOppsett.etterEndring?() }
        Task { await last(alt: true) }
    }

    private func visFeil(_ tjeneste: String, _ tekst: String, _ error: Error, sted: String,
                         avvist: [VentendeOp] = [], varenavn: [String] = []) {
        let f = HandleFeil(tjeneste: tjeneste, kode: Self.kode(error), tekst: tekst, avvist: avvist, varenavn: varenavn)
        withAnimation(.snappy) { feil = f }
        Feillogg.logg(sted, "\(tjeneste) feilet (\(f.kode)): \(tekst)", feil: error)
    }

    private func hentKjente() async throws -> [HandleKjent] {
        let d = try await rest("POST", "rpc/handle_varer", query: [], body: Data("{\"antall\":200}".utf8), prefer: nil)
        return try JSONDecoder().decode([HandleKjent].self, from: d)
    }

    func hent<T: Decodable>(_ tabell: String, _ query: [URLQueryItem]) async throws -> T {
        let d = try await rest("GET", tabell, query: query, body: nil, prefer: nil)
        return try JSONDecoder().decode(T.self, from: d)
    }

    @discardableResult
    func rest(_ metode: String, _ sti: String, query: [URLQueryItem], body: Data?, prefer: String?) async throws -> Data {
        guard let hentTilgang = HandleOppsett.tilgang, let nokkel = await hentTilgang() else { throw HandleNettFeil.ikkeInnlogget }
        var deler = URLComponents(url: Supabase.url.appendingPathComponent("rest/v1/" + sti), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { deler.queryItems = query }
        var req = URLRequest(url: deler.url!)
        req.httpMethod = metode
        req.timeoutInterval = 30
        req.setValue(Supabase.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(nokkel)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let prefer { req.setValue(prefer, forHTTPHeaderField: "Prefer") }
        req.httpBody = body
        var (data, svar) = try await URLSession.shared.data(for: req)
        var kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        if kode == 401, let ny = await HandleOppsett.etterAvslag?(nokkel) {
            req.setValue("Bearer \(ny)", forHTTPHeaderField: "Authorization")
            (data, svar) = try await URLSession.shared.data(for: req)
            kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        }
        if kode == 401 { throw HandleNettFeil.ikkeInnlogget }
        guard (200..<300).contains(kode) else { throw HandleNettFeil.http(kode, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

    // MARK: Hjelpere

    private static func frakobletTekst(_ e: URLError) -> String {
        switch e.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff: return "Uten nett"
        default: return "Får ikke kontakt"
        }
    }

    private static func kode(_ error: Error) -> String {
        if let u = error as? URLError { return "nett \(u.code.rawValue)" }
        if let h = error as? HandleNettFeil, case .http(let k, _) = h { return "HTTP \(k)" }
        let n = error as NSError
        return "\(n.domain.split(separator: ".").last.map(String.init) ?? n.domain) \(n.code)"
    }

    private static let isoFormat: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    static func iso(_ d: Date = Date()) -> String { isoFormat.string(from: d) }
    static func dato(_ s: String?) -> Date? {
        guard let s else { return nil }
        if let d = isoFormat.date(from: s) { return d }
        let uten = ISO8601DateFormatter()
        return uten.date(from: s)
    }
}

extension HandleLager {
    /// Aldri hentet noe og ikke logget inn: hele vinduet er innloggingen. Er lista hentet før, blir den stående.
    var maaLoggeInnForst: Bool { utlogget && !lastet && varer.isEmpty && ko.isEmpty }
}
