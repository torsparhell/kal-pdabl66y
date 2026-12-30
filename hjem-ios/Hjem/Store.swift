import Foundation
import Felles
import SwiftUI
import Security
#if os(iOS)
import GjorelisteKjerne
import UIKit
import WidgetKit
#else
import AppKit
#endif

@MainActor
final class Store: ObservableObject {
    /// Én felles Store for appen og Siri/Snarveier.
    static let shared = Store()
    @Published var innlogget = API.shared.isLoggedIn
    @Published var liste: [ListeRad] = [] { didSet { publiserWidget() } }
    @Published var beskjeder: [Beskjed] = [] { didSet { publiserWidget() } }
    @Published var sted: Sted?
    @Published var vaer: Vaer?
    /// Feilkoden når været ikke lot seg hente (vises i stedet for «Henter været» når det ikke er noe å vise)
    @Published var vaerFeil: String?
    /// Feilbanneret øverst (designreglene 7b, Tor 13.12.2026) – aldri en «Noe gikk galt»-popup.
    @Published var feil: HjemFeil?
    @Published var lastet = false
    /// Når siste vellykkede henting var (vises når enheten er uten nett).
    @Published var oppdatert: Date?
    /// Satt når siste forsøk på å hente feilet (uten nett eller får ikke kontakt).
    @Published var frakoblet: String?
    /// Endringer som venter på nett.
    @Published private(set) var ventende: [VentendeEndring] = []

    /// Hvem som bruker denne enheten («Tor» eller «Elisabeth»).
    @Published var hvem: String = UserDefaults.standard.string(forKey: "hvem") ?? "Tor" {
        didSet {
            UserDefaults.standard.set(hvem, forKey: "hvem")
            Task { await Varsler.shared.oppdater() }   // varslene følger den som bruker enheten
        }
    }
    /// «auto» eller «vegg». Veggskjerm holder skjermen på.
    /// Standard er «vegg» på iPad (den henger på veggen), ellers «auto» (Tor 12.12.2026).
    @Published var visning: String = UserDefaults.standard.string(forKey: "visning") ?? "auto" {
        didSet { UserDefaults.standard.set(visning, forKey: "visning"); oppdaterSkjermlas() }
    }
    /// Selve veggskjermen (iPaden): Bluetooth og skjermen alltid på
    var erFastVegg: Bool { visning == "vegg" }
    /// Den indre skjermen på iPhone Duo er åpen og viser iPad-veggen (Tor 28.12.2026, VeggSpeil.swift)
    @Published var speiler = false
    /// Veggen vises, på iPaden eller speilet på iPhone Duo
    var erVegg: Bool { erFastVegg || speiler }
    /// Før 12.12.2026 valgte skjermbredden veggvisningen, så iPaden viste den uten at «Visning» var satt.
    /// Står den på standardverdien, blir standarden «vegg» der, så veggskjermen ikke bytter visning av seg selv.
    private static var standardVisning: String {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? "vegg" : "auto"
        #else
        "auto"
        #endif
    }

    init() {
        if UserDefaults.standard.string(forKey: "visning") == nil { visning = Store.standardVisning }
        if let d = UserDefaults.standard.data(forKey: "vaer"), let v = try? JSONDecoder().decode(Vaer.self, from: d) { vaer = v }
        if let c = HjemCache.les() {
            liste = c.liste; beskjeder = c.beskjeder; sted = c.sted; oppdatert = c.oppdatert; ventende = c.ventende
            // Bare køen ble reddet ut av en fil som ikke lot seg lese (HjemCache.les): da er ingenting lastet ennå
            lastet = !(c.liste.isEmpty && c.beskjeder.isEmpty && c.sted == nil && c.oppdatert == .distantPast)
        }
    }

    /// Gir handlelista (felles/Handle) Hjems innlogging. Når den har lagret noe, henter Hjem sine egne tall på nytt,
    /// så widgeten, Siri og flisene viser det samme (Tor 21.12.2026, skisse 3A). Kalles én gang ved oppstart.
    static func koblHandle() {
        // Uten nett kan nøkkelen ikke fornyes: da brukes den gamle, så lista sier «Uten nett» (kontroll 22.12.2026)
        // Må han logge inn eller skrive koden, er svaret nil: køen i handlelista venter
        HandleOppsett.tilgang = { if let t = try? await API.shared.token() { return t }; return API.shared.isLoggedIn ? API.shared.session?.access_token : nil }
        HandleOppsett.etterEndring = { Store.shared.handleFraFelles() }
        Store.shared.handleFraFelles()
    }

    /// Handlelista i Hjem (veggflisa, oversikten på Mac, menylinjevinduet, widgeten og Siri) kommer fra den felles
    /// datakoden (`HandleLager`): radene med liste = "handle" i `liste` er et speil av den, og endringer går dit.
    /// Ingenting er endret på skjermen (Tor 21.12.2026: samme liste i Hjem).
    func handleFraFelles() {
        let ny = liste.filter { $0.liste != "handle" } + handleRaderNaa()
        guard ny != liste else { return }
        withAnimation(.snappy) { liste = ny }
        lagreCache()   // widgeten leser lista herfra
    }

    /// Handleradene som skal vises: de som står i en samlet sletting (angre-vinduet), er tatt ut.
    private func handleRaderNaa() -> [ListeRad] {
        angreBunke.isEmpty ? Self.handleRader() : Self.handleRader().filter { r in !angreBunke.contains { $0.rad.id == r.id } }
    }

    private static func handleRader() -> [ListeRad] {
        HandleLager.felles.varer.map {
            ListeRad(id: $0.id, liste: "handle", tekst: $0.tekst, frist: nil, hvem: nil, done: false, done_at: nil,
                     laget_av: $0.laget_av, created_at: $0.created_at)
        }
    }

    private func lagreCache() {
        HjemCache(liste: liste, beskjeder: beskjeder, sted: sted, oppdatert: oppdatert ?? .distantPast, ventende: ventende).skriv()
    }

    // MARK: Uten nett

    /// Legger endringen i køen (på disk) og prøver å sende den med en gang.
    private func iKo(_ e: VentendeEndring) async {
        endringsNr += 1
        ventende.append(e)
        lagreCache()
        await sendVentende()
    }

    /// Som iKo, men venter ikke på nettkallet: endringen ligger trygt i køen på disk, og sendingen går i bakgrunnen
    /// (feiljakt gj-b22-02: «Ny beskjed» skal lukkes med en gang også på dårlig dekning).
    private func iKoIBakgrunnen(_ e: VentendeEndring) {
        endringsNr += 1
        ventende.append(e)
        lagreCache()
        Task { await sendVentende() }
    }

    /// Sender det som venter og sier om køen ble tom. Brukes av valgboksen før «Logg ut» (samme mønster som Gjøreliste).
    func sendForUtlogging() async -> Bool {
        leggSlettingIKo()   // det som er slettet mens spørsmålet sto, skal også med
        while sender { try? await Task.sleep(for: .milliseconds(200)) }
        await sendVentende()
        let handleSendt = await HandleLager.felles.sendForUtlogging()
        let gjoremalSendt = await MacData.shared.sendForUtlogging()
        #if os(iOS)
        let flisaSendt = await GjorelisteUtlogging.send()
        #else
        let flisaSendt = true
        #endif
        return ventende.isEmpty && handleSendt && gjoremalSendt && flisaSendt
    }
    /// Handlelista har sin egen kø (felles/Handle), som også tømmes ved utlogging (kontroll 22.12.2026)
    private var antallVentende: Int { ventende.count + HandleLager.felles.antallVenter + MacData.shared.antallVenter + flisaVenter }
    /// Endringer gjort i Gjøreliste-flisa på veggen
    private var flisaVenter: Int {
        #if os(iOS)
        GjorelisteUtlogging.antallVenter
        #else
        0
        #endif
    }
    var harVentende: Bool { antallVentende > 0 }
    /// «1 endring» / «3 endringer» – til knappene i valgboksen
    var ventendeTekst: String { antallVentende == 1 ? "1 endring" : "\(antallVentende) endringer" }

    /// Sender det som venter, i rekkefølge. Stopper ved første feil som skyldes nett.
    private var sender = false
    func sendVentende() async {
        guard !sender else { return }
        sender = true
        defer { sender = false }
        while let e = ventende.first {
            do {
                let felter = e.felter.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                switch e.art {
                case .settInn:
                    let body = try JSONSerialization.data(withJSONObject: felter)
                    try await API.shared.rest("POST", e.tabell, query: [URLQueryItem(name: "on_conflict", value: "id")], body: body,
                                              prefer: "resolution=ignore-duplicates,return=minimal")
                case .oppdater:
                    try await API.shared.oppdater(e.tabell, id: e.radId, felter)
                case .slett:
                    try await API.shared.slett(e.tabell, id: e.radId)
                }
                ventende.removeAll { $0.id == e.id }
                endringsNr += 1   // en henting som gikk samtidig, kan ha lest før denne endringen: svaret brukes ikke (kontroll 22.12.2026)
                lagreCache()
            } catch APIError.notLoggedIn {
                innlogget = false; return
            } catch where erAvbrutt(error) {
                return   // sendingen ble avbrutt: endringen blir liggende og sendes ved neste oppdatering
            } catch let u as URLError {
                frakoblet = Self.frakobletTekst(u); return
            } catch APIError.http(let code, _) where code == 408 || code == 429 || code >= 500 {
                // Supabase nede et øyeblikk: behold endringen og prøv igjen (gjennomgangen 7.12.2026)
                frakoblet = "Får ikke kontakt med serveren. Endringene sendes når den svarer igjen."; return
            } catch APIError.http(let code, _) where code == 401 {
                // Innloggingen gikk ut også etter fornying: behold endringen, den sendes når Tor er logget inn igjen (feiljakten 27.12.2026)
                frakoblet = "Innloggingen har gått ut. Endringene sendes når du er logget inn igjen."; return
            } catch is SupabaseFeil {
                frakoblet = "Får ikke kontakt med serveren. Endringene sendes når den svarer igjen."; return
            } catch {
                // Feil som ikke skyldes nett (f.eks. raden er slettet et annet sted): hopp over, så køen ikke låser seg.
                ventende.removeAll { $0.id == e.id }
                lagreCache()
                visFeil("Lagring på serveren", "En endring kunne ikke lagres. \(hjemFeiltekst(error))", error, sted: "sending")
            }
        }
    }

    private static func frakobletTekst(_ e: URLError) -> String {
        switch e.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff: return "Uten nett"
        default: return "Får ikke kontakt"
        }
    }

    private static func json(_ v: some Encodable) -> Data? { try? JSONEncoder().encode(v) }
    private static func jsonFelter(_ d: [String: Any]) -> Data? { try? JSONSerialization.data(withJSONObject: d) }

    func oppdaterSkjermlas() {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = erFastVegg
        #endif
    }

    /// Om appen er i forgrunnen (beskjeder merkes som sett bare da)
    private var appAktiv: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState == .active
        #else
        NSApplication.shared.isActive
        #endif
    }

    // MARK: Lasting

    /// Skriver handlelista, «husk i dag» og siste beskjed til widgeten når noe endrer seg.
    private func publiserWidget() {
        #if os(iOS)
        let idag = Dato.idag
        var d = HjemWidgetData()
        d.handle = liste.filter { $0.liste == "handle" && !$0.done }.sorted { $0.created_at < $1.created_at }.map(\.tekst)
        d.huske = liste.filter { $0.liste == "huske" && !$0.done && ($0.frist ?? "9") <= idag }.map(\.tekst)
        d.huskeFrist = liste.filter { $0.liste == "huske" && !$0.done }.compactMap { r in r.frist.map { HjemWidgetData.Husk(tekst: r.tekst, frist: $0) } }
        if let b = beskjeder.first { d.beskjed = b.tekst?.isEmpty == false ? b.tekst : b.lyd != nil ? "Talebeskjed" : b.bilde != nil ? "Bilde" : "Tegning"; d.beskjedFra = b.fra }
        guard d != HjemWidgetData.les(), let data = try? JSONEncoder().encode(d) else { return }
        HjemWidgetData.skriv(data)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Teller lokale endringer: et svar som ble hentet før en endring, er eldre enn skjermen og skal ikke legges over den
    /// (ny vare eller avkryssing hoppet tilbake til neste henting – feiljakt 13.12.2026)
    private var endringsNr = 0

    func last() async {
        guard innlogget else { return }
        await sendVentende()
        await HandleLager.felles.last()   // handlelista hentes av den felles koden
        let nr = endringsNr
        do {
            async let l: [ListeRad] = API.shared.hent([ListeRad].self, "hjem_liste", query: [
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "liste", value: "neq.handle"),
                URLQueryItem(name: "or", value: "(done.eq.false,done_at.gte.\(Dato.iso(Date().addingTimeInterval(-6 * 3600))))"),
                URLQueryItem(name: "order", value: "created_at"),
            ])
            async let b: [Beskjed] = API.shared.hent([Beskjed].self, "hjem_beskjed", query: [
                URLQueryItem(name: "select", value: "*"),
                URLQueryItem(name: "arkivert", value: "eq.false"),
                URLQueryItem(name: "order", value: "created_at.desc"),
                URLQueryItem(name: "limit", value: "20"),
            ])
            // Bare raden «sted» brukes her. Før ble alle innstillingene (73 kB) hentet hver runde – hvert 30. sekund på
            // veggen (ytelsesgjennomgang 22.12.2026).
            async let i: [Innstilling] = API.shared.hent([Innstilling].self, "hjem_innstillinger", query: [
                URLQueryItem(name: "select", value: "*"), URLQueryItem(name: "id", value: "eq.sted")])
            let (nyL0, nyB0, nyI) = try await (l, b, i)
            guard nr == endringsNr, innlogget else { return }   // logget ut mens hentingen gikk: svaret brukes ikke
            // Det som fortsatt venter på å bli sendt, skal ikke forsvinne fra skjermen.
            let (nyL1, nyB) = medVentende(nyL0, nyB0)
            let nyL = nyL1.filter { $0.liste != "handle" } + handleRaderNaa()   // handlelista kommer fra den felles koden
            // Skriv og tegn bare når noe faktisk er endret. Før ble fila skrevet og alt tegnet på nytt hver runde.
            var endret = false
            if nyL != liste { withAnimation(.snappy) { liste = nyL }; endret = true }
            if nyB != beskjeder { withAnimation(.snappy) { beskjeder = nyB }; endret = true }
            if let nyttSted = nyI.first(where: { $0.id == "sted" })?.data.som(Sted.self), nyttSted != sted { sted = nyttSted; endret = true }
            if !lastet { lastet = true; endret = true }
            // «Sist oppdatert» vises bare når enheten er uten nett: holdes fersk innenfor fem minutter
            if endret || frakoblet != nil || oppdatert.map({ Date().timeIntervalSince($0) > 300 }) ?? true {
                oppdatert = Date()
                endret = true
            }
            if frakoblet != nil { frakoblet = nil }
            if endret { lagreCache() }
            await hentVaer()
            await markerSett()
        } catch APIError.notLoggedIn {
            innlogget = false
        } catch is CancellationError {
        } catch let e as URLError where e.code == .cancelled {
        } catch let e as URLError {
            frakoblet = Self.frakobletTekst(e) + " (\(hjemFeilkode(e)))"
        } catch {
            // Serverfeil etter første innlasting: koden vises i linja øverst og lagres i app_feil (gk-hjem-18).
            frakoblet = "Får ikke kontakt med serveren (\(hjemFeilkode(error)))"
            if !lastet { visFeil("Henting fra serveren", hjemFeiltekst(error), error, sted: "henting") { await Store.shared.last() } }
            else { Feillogg.logg("henting", "Henting fra serveren feilet (\(hjemFeilkode(error))): \(hjemFeiltekst(error))", feil: error) }
        }
    }

    private func medVentende(_ l: [ListeRad], _ b: [Beskjed]) -> ([ListeRad], [Beskjed]) {
        var l = l, b = b
        for e in ventende {
            switch (e.art, e.tabell) {
            case (.settInn, "hjem_liste"): if !l.contains(where: { $0.id == e.radId }), let r = liste.first(where: { $0.id == e.radId }) { l.append(r) }
            case (.settInn, "hjem_beskjed"): if !b.contains(where: { $0.id == e.radId }), let r = beskjeder.first(where: { $0.id == e.radId }) { b.insert(r, at: 0) }
            case (.oppdater, "hjem_liste"): if let i = l.firstIndex(where: { $0.id == e.radId }), let r = liste.first(where: { $0.id == e.radId }) { l[i] = r }
            case (.slett, "hjem_liste"): l.removeAll { $0.id == e.radId }
            case (.oppdater, "hjem_beskjed"): b.removeAll { $0.id == e.radId }   // eneste oppdatering er arkivering
            default: break
            }
        }
        // Raden som står i angre-vinduet, skal ikke komme tilbake når appen henter på nytt (gj-b22-01).
        if let a = angreRad { l.removeAll { $0.id == a.id } }
        for s in angreBunke { l.removeAll { $0.id == s.rad.id } }   // flere slettet samlet (slett3-2)
        // Det samme for beskjeden som nettopp er fjernet (fe-hjem-01): den spratt tilbake hvis appen hentet mens
        // angre-boblen sto. Android gjør det slik fra før.
        if let a = angreBeskjed { b.removeAll { $0.id == a.id } }
        for v in ventetid.alle { switch v { case .rad(let r): l.removeAll { $0.id == r.id }; case .beskjed(let x): b.removeAll { $0.id == x.id } } }
        return (l, b)
    }

    func hentVaer(tving: Bool = false) async {
        guard let sted else { return }
        if !tving, let v = vaer, abs(v.lat - sted.lat) < 0.001, abs(v.lon - sted.lon) < 0.001, Date().timeIntervalSince(v.hentet) < 15 * 60 { return }
        do {
            let v = try await VaerTjeneste.hent(lat: sted.lat, lon: sted.lon)
            vaer = v
            vaerFeil = nil
            if let d = try? JSONEncoder().encode(v) { UserDefaults.standard.set(d, forKey: "vaer") }
        } catch where erAvbrutt(error) {
        } catch {
            vaerFeil = hjemFeilkode(error)
            Feillogg.logg("vaer", "Fikk ikke hentet været (\(hjemFeilkode(error)))", feil: error)
        }
    }

    func settPosisjon() async {
        do {
            let l = try await Posisjon().hent()
            let s = Sted(lat: (l.coordinate.latitude * 10000).rounded() / 10000, lon: (l.coordinate.longitude * 10000).rounded() / 10000, navn: "Hjemme")
            let body = try JSONSerialization.data(withJSONObject: ["id": "sted", "data": ["lat": s.lat, "lon": s.lon, "navn": s.navn ?? "Hjemme"], "updated_at": Dato.iso()])
            try await API.shared.rest("POST", "hjem_innstillinger", query: [URLQueryItem(name: "on_conflict", value: "id")], body: body, prefer: "resolution=merge-duplicates,return=minimal")
            sted = s
            await hentVaer(tving: true)
        } catch {
            visFeil("Posisjon", hjemFeiltekst(error), error, sted: "posisjon") { await Store.shared.settPosisjon() }
        }
    }

    /// Viser feilen i banneret øverst og lagrer den i `app_feil`, så Claude finner den igjen (Tor 8.12 og 13.12.2026).
    func visFeil(_ tjeneste: String, _ tekst: String, _ error: Error, sted: String, prov: (@MainActor () async -> Void)? = nil) {
        // «Noe gikk galt» alene sier ingenting – vis det tjenesten faktisk svarte.
        let t = tekst.contains("Noe gikk galt") ? String(error.localizedDescription.prefix(200)) : tekst
        let f = HjemFeil(tjeneste: tjeneste, kode: hjemFeilkode(error), tekst: t, prov: prov)
        withAnimation(.snappy) { feil = f }
        Feillogg.logg(sted, "\(tjeneste) feilet (\(f.kode)): \(t)", feil: error)
    }

    // MARK: Lister

    func leggTil(_ tekst: String, liste type: String, frist: String?) async {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        if type == "handle" { HandleLager.felles.leggTil(t); await HandleLager.felles.sendVentende(); return }   // sendt før Siri er ferdig
        let ny = NyListeRad(liste: type, tekst: t, frist: type == "huske" ? frist : nil, laget_av: hvem)
        let rad = ListeRad(id: ny.id, liste: ny.liste, tekst: ny.tekst, frist: ny.frist, hvem: nil, done: false, done_at: nil,
                           laget_av: ny.laget_av, created_at: Dato.iso())
        withAnimation(.snappy) { liste.append(rad) }
        await iKo(VentendeEndring(art: .settInn, tabell: "hjem_liste", radId: ny.id, felter: Self.json(ny)))
    }

    func veksle(_ r: ListeRad) async {
        guard let i = liste.firstIndex(where: { $0.id == r.id }) else { return }
        if r.liste == "handle" {
            if let v = HandleLager.felles.varer.first(where: { $0.id == r.id }) { HandleLager.felles.kryssAv(v) }
            return
        }
        let ny = !liste[i].done
        let tid = ny ? Dato.iso() : nil
        withAnimation(.snappy) { liste[i].done = ny; liste[i].done_at = tid }
        await iKo(VentendeEndring(art: .oppdater, tabell: "hjem_liste", radId: r.id,
                                  felter: Self.jsonFelter(["done": ny, "done_at": tid.map { $0 as Any } ?? NSNull(), "updated_at": Dato.iso()])))
    }

    /// Krysset av på veggens huskeliste, der raden forsvinner med en gang: angre-boblen vises så lenge den står her
    @Published private(set) var angreHusk: ListeRad?

    func kryssAvHusk(_ r: ListeRad) async {
        guard let nå = liste.first(where: { $0.id == r.id }), !nå.done else { return }
        withAnimation(.snappy) { angreHusk = nå }
        await veksle(nå)
        try? await Task.sleep(for: .seconds(6))
        if angreHusk?.id == r.id { withAnimation(.snappy) { angreHusk = nil } }
    }

    func angreKryss() async {
        guard let r = angreHusk else { return }
        withAnimation(.snappy) { angreHusk = nil }
        if let nå = liste.first(where: { $0.id == r.id }), nå.done { await veksle(nå) }
    }

    /// Raden som nettopp ble slettet; angre-boblen vises mens den står her (Tor 1.12.2026: angre-boble, ikke risting)
    @Published var angreRad: ListeRad?

    /// Radene i angre-vinduet når flere ble slettet samlet (flere valgt på Mac), med plassen hver sto på. Tom når én rad
    /// slettes: da gjelder `angreRad` alene, som før. Med en bunke er `angreRad` den siste raden i den (boblen vises).
    @Published private(set) var angreBunke: [Angrebunke.Slettet<ListeRad>] = []
    private var bunkeNr = 0

    /// Sletter flere rader samlet (kontroll 26.12.2026, slett3-2). Alle står i samme angre-vindu, og ett trykk på Angre
    /// henter alle tilbake der de sto. Før tok hver rad over boblen fra den forrige, og Angre hentet bare den siste.
    /// Ingenting sendes før fristen er ute, appen legges bort eller en ny sletting tar over.
    func slett(_ rader: [ListeRad]) async {
        let ut = Angrebunke.taUt(rader.map(\.id), fra: liste)
        guard let siste = ut.slettet.last?.rad else { return }
        if ut.slettet.count == 1 { await slett(siste); return }   // én rad: akkurat som før
        fullforForrigeSletting()
        bunkeNr += 1
        let nr = bunkeNr
        withAnimation(.snappy) { liste = ut.igjen; angreBunke = ut.slettet; angreRad = siste }
        try? await Task.sleep(for: .seconds(6))
        guard bunkeNr == nr, !angreBunke.isEmpty else { return }   // angret, eller en ny sletting har tatt over
        await fullforSletting()
    }

    /// En ny sletting tar over angre-boblen: det som sto der, legges i køen nå og sendes i bakgrunnen.
    private func fullforForrigeSletting() {
        if leggBunkeIKo() { Task { await sendVentende() }; return }
        guard let forrige = angreRad else { return }
        angreRad = nil
        if forrige.liste == "handle" { HandleLager.felles.fullforAngre() }
        else { iKoIBakgrunnen(VentendeEndring(art: .slett, tabell: "hjem_liste", radId: forrige.id)) }
    }

    /// Legger en samlet sletting i køen på disk uten å vente på nett. Sier om det sto en bunke i angre-vinduet.
    private func leggBunkeIKo() -> Bool {
        guard !angreBunke.isEmpty else { return false }
        let bunke = angreBunke
        withAnimation(.snappy) { angreBunke = []; angreRad = nil }
        endringsNr += 1
        for s in bunke {
            if s.rad.liste == "handle" {
                // Varene står urørt i den felles handlelista til nå: slettes der, og legges rett i dens egen kø
                if let v = HandleLager.felles.varer.first(where: { $0.id == s.rad.id }) { HandleLager.felles.slett(v); HandleLager.felles.fullforAngre() }
            } else {
                ventende.append(VentendeEndring(art: .slett, tabell: "hjem_liste", radId: s.rad.id))
            }
        }
        lagreCache()
        return true
    }

    func slett(_ r: ListeRad) async {
        if leggBunkeIKo() { Task { await sendVentende() } }   // en samlet sletting i angre-vinduet fullføres først
        let forrige = angreRad
        // En ny sletting tar over angre-boblen: den forrige slettingen legges i køen nå, så den ikke går tapt (gj-b22-01).
        // (En vare fra handlelista fullføres av den felles koden.)
        if let forrige, forrige.id != r.id {
            if forrige.liste == "handle" { HandleLager.felles.fullforAngre() }
            // Uten å vente på nettet: slettet han tre rader på rad, tok den tredje over før den andre sto i boblen, og den
            // andre ble aldri slettet (kontroll 22.12.2026)
            else { iKoIBakgrunnen(VentendeEndring(art: .slett, tabell: "hjem_liste", radId: forrige.id)) }
        }
        if r.liste == "handle", let v = HandleLager.felles.varer.first(where: { $0.id == r.id }) { HandleLager.felles.slett(v) }
        withAnimation(.snappy) { liste.removeAll { $0.id == r.id }; angreRad = r }
        try? await Task.sleep(for: .seconds(6))
        guard angreRad?.id == r.id else { return }   // angret, eller en ny sletting har tatt over
        await fullforSletting()
    }

    /// Legger slettingen som står i angre-vinduet i køen med en gang. Kalles når tiden er ute og når appen går i bakgrunnen,
    /// så slettingen ikke går tapt om appen lukkes innen 6 sekunder (gj-b22-01).
    func fullforSletting() async {
        guard leggSlettingIKo() else { return }
        await sendVentende()
    }

    /// Legger slettingen i angre-vinduet i køen på disk uten å vente på nett (brukes også når Mac-appen avsluttes).
    @discardableResult
    func leggSlettingIKo() -> Bool {
        let flere = ventetid.tøm()
        flere.forEach(fullfør)
        return leggDenSisteIKo() || !flere.isEmpty
    }
    private func leggDenSisteIKo() -> Bool {
        if let b = angreBeskjed { angreBeskjed = nil; leggFjerningIKo(b) }   // fjernet beskjed i angre-vinduet også (gk-hjem-10)
        if leggBunkeIKo() { return true }   // flere slettet samlet
        guard let r = angreRad else { return false }
        withAnimation(.snappy) { angreRad = nil }
        if r.liste == "handle" {
            if HandleLager.felles.angre?.vare.id == r.id { HandleLager.felles.fullforAngre() }
            return true
        }
        ventende.append(VentendeEndring(art: .slett, tabell: "hjem_liste", radId: r.id))
        lagreCache()
        return true
    }

    func angreSletting() {
        if !angreBunke.isEmpty {
            // Flere slettet samlet: alle tilbake der de sto. Ingenting er sendt, så det trengs ikke noe nettkall.
            let bunke = angreBunke
            withAnimation(.snappy) { angreBunke = []; angreRad = nil; liste = Angrebunke.settTilbake(bunke, i: liste) }
            return
        }
        guard let r = angreRad else { return }
        if r.liste == "handle" {
            withAnimation(.snappy) { angreRad = nil }
            if HandleLager.felles.angre?.vare.id == r.id { HandleLager.felles.angreSiste() }
            // Er en annen vare krysset av imens, er slettingen alt på vei: da legges varen på lista på nytt. Før gjorde
            // «Angre» ingenting (kontroll 22.12.2026).
            else { HandleLager.felles.leggTil(r.tekst) }
            return
        }
        withAnimation(.snappy) { angreRad = nil; if !liste.contains(where: { $0.id == r.id }) { liste.append(r) } }
    }

    // MARK: Fra React Native

    /// Slettet på veggen i React Native: hver for seg, med sin egen angretid, så Angre på den ene aldri tar en annen.
    private enum Ventende { case rad(ListeRad), beskjed(Beskjed) }
    private var ventetid = Angrefrister<Ventende>()
    func slettMedFrist(_ r: ListeRad, _ sekunder: Double) {
        withAnimation(.snappy) { liste.removeAll { $0.id == r.id } }
        vent(r.id, .rad(r), sekunder)
    }
    func fjernMedFrist(_ b: Beskjed, _ sekunder: Double) {
        withAnimation(.snappy) { beskjeder.removeAll { $0.id == b.id } }
        vent(b.id, .beskjed(b), sekunder)
    }
    private func vent(_ id: String, _ v: Ventende, _ sekunder: Double) {
        let nr = ventetid.legg(id, v)
        Task {
            try? await Task.sleep(for: .seconds(sekunder))
            guard let v = ventetid.utløp(nr) else { return }   // angret, eller utført da appen ble lagt bort
            fullfør(v)
            await sendVentende()
        }
    }
    /// Tiden er ute, eller appen legges bort: nå gjøres det
    private func fullfør(_ v: Ventende) {
        switch v {
        case .rad(let r): ventende.append(VentendeEndring(art: .slett, tabell: "hjem_liste", radId: r.id)); lagreCache()
        case .beskjed(let b): leggFjerningIKo(b)
        }
    }
    /// false: for sent
    func angreVentende(_ id: String) -> Bool {
        switch ventetid.angre(id) {
        case .rad(let r): withAnimation(.snappy) { if !liste.contains(where: { $0.id == r.id }) { liste.append(r) } }
        case .beskjed(let b): withAnimation(.snappy) { if !beskjeder.contains(where: { $0.id == b.id }) { beskjeder.append(b); beskjeder.sort { $0.created_at > $1.created_at } } }
        case nil: return false
        }
        return true
    }

    // MARK: Beskjeder

    func erTilMeg(_ b: Beskjed) -> Bool {
        if erVegg { return false }
        return b.til == hvem || (b.til == "Alle" && b.fra != hvem)
    }

    func send(fra: String, til: String, tekst: String?, tegning: Tegning?, lyd: String? = nil, bilde: String? = nil) async -> Bool {
        let ny = NyBeskjed(fra: fra, til: til, tekst: tekst, tegning: tegning, lyd: lyd, bilde: bilde)
        let b = Beskjed(id: ny.id, fra: fra, til: til, tekst: tekst, tegning: tegning, sett_at: nil, lyd: lyd, bilde: bilde, arkivert: false, created_at: Dato.iso())
        withAnimation(.snappy) { beskjeder.insert(b, at: 0) }
        iKoIBakgrunnen(VentendeEndring(art: .settInn, tabell: "hjem_beskjed", radId: ny.id, felter: Self.json(ny)))
        return true
    }

    /// Beskjeden som nettopp ble fjernet; angre-boblen vises mens den står her (kodegjennomgang 21.12.2026, gk-hjem-10).
    @Published var angreBeskjed: Beskjed?

    func fjern(_ b: Beskjed) async {
        if let forrige = angreBeskjed, forrige.id != b.id { leggFjerningIKo(forrige) }
        withAnimation(.snappy) { beskjeder.removeAll { $0.id == b.id }; angreBeskjed = b }
        try? await Task.sleep(for: .seconds(6))
        guard angreBeskjed?.id == b.id else { return }   // angret, eller en ny fjerning har tatt over
        withAnimation(.snappy) { angreBeskjed = nil }
        leggFjerningIKo(b)
        await sendVentende()
    }

    private func leggFjerningIKo(_ b: Beskjed) {
        ventende.append(VentendeEndring(art: .oppdater, tabell: "hjem_beskjed", radId: b.id,
                                        felter: Self.jsonFelter(["arkivert": true, "updated_at": Dato.iso()])))
        lagreCache()
    }

    func angreFjern() {
        guard let b = angreBeskjed else { return }
        withAnimation(.snappy) {
            angreBeskjed = nil
            if !beskjeder.contains(where: { $0.id == b.id }) {
                beskjeder.append(b)
                beskjeder.sort { $0.created_at > $1.created_at }
            }
        }
    }

    /// Beskjedene som er på skjermen nå. Bare de merkes som sett – ikke de som ligger lenger ned.
    private var synlige = Set<String>()
    private var merketSett = Set<String>()
    private var merker = false

    func beskjedSynes(_ id: String, _ synes: Bool) {
        if synes { synlige.insert(id); Task { await markerSett() } } else { synlige.remove(id) }
    }

    private var ulesteSynlige: [String] {
        beskjeder.filter { $0.sett_at == nil && erTilMeg($0) && synlige.contains($0.id) && !merketSett.contains($0.id) }.map(\.id)
    }

    /// Merker beskjeder til meg som sett etter noen sekunder på skjermen.
    private func markerSett() async {
        guard !merker, appAktiv, !ulesteSynlige.isEmpty else { return }
        merker = true
        defer { merker = false }
        try? await Task.sleep(for: .seconds(4))
        let ids = ulesteSynlige
        guard appAktiv, !ids.isEmpty else { return }
        let naa = Dato.iso()
        // Ett kall for alle (yt-hjem-6)
        guard let kropp = try? JSONSerialization.data(withJSONObject: ["sett_at": naa, "updated_at": naa]) else { return }
        do {
            _ = try await API.shared.rest("PATCH", "hjem_beskjed",
                                          query: [URLQueryItem(name: "id", value: "in.(" + ids.map { "\"\($0)\"" }.joined(separator: ",") + ")")],
                                          body: kropp, prefer: "return=minimal")
            merketSett.formUnion(ids)
        } catch {}
    }

    /// Hjerte på en beskjed, eller en lapp som er festet øverst
    func merk(_ id: String, _ felt: String, _ på: Bool) async -> Bool {
        guard let i = beskjeder.firstIndex(where: { $0.id == id }) else { return false }
        if felt == "hjerte" { beskjeder[i].hjerte = på } else { beskjeder[i].festet = på }
        // Rett til serveren: køen her regner en oppdatert beskjed som arkivert
        do { try await API.shared.oppdater("hjem_beskjed", id: id, [felt: på, "updated_at": Dato.iso()]); return true } catch {
            if let i = beskjeder.firstIndex(where: { $0.id == id }) { if felt == "hjerte" { beskjeder[i].hjerte = !på } else { beskjeder[i].festet = !på } }
            return false
        }
    }

    /// Beskjeden er lest, sagt med et trykk på flisa
    func merkSett(_ b: Beskjed) async {
        guard b.sett_at == nil, !merketSett.contains(b.id) else { return }
        merketSett.insert(b.id)
        let naa = Dato.iso()
        if let i = beskjeder.firstIndex(where: { $0.id == b.id }) { beskjeder[i].sett_at = naa }
        try? await API.shared.oppdater("hjem_beskjed", id: b.id, ["sett_at": naa, "updated_at": naa])
    }

    func loggUt() {
        API.shared.signOut()
        innlogget = false
        endringsNr += 1   // en henting som er underveis, skal ikke legge lista tilbake etterpå
        _ = ventetid.tøm()   // ellers ville det havnet i køen til den neste som logger inn
        synlige = []; merketSett = []
        liste = []; beskjeder = []; ventende = []; oppdatert = nil; angreRad = nil; angreBunke = []; angreBeskjed = nil; angreHusk = nil
        HandleLager.felles.tomAlt()
        #if os(iOS)
        GjorelisteUtlogging.loggUt()   // flisa har egen liste og kø på disken (feiljakt 27.12.2026)
        SpotifyStyrer.shared.loggUt()
        ElisabethOkt.shared.loggUt()
        #endif
        MacData.shared.tom()   // gjøremål, sparing og avkryssingen i angre-boblen hører til kontoen (kontroll 22.12.2026)
        HjemCache.slett()
    }
}

// HjemWidgetData (det widgeten viser) ligger i Delt/HjemWidgetData.swift, felles for appen og widgeten (gk-hjem-27).

// MARK: - Feilbanner (designreglene 7b, Tor 13.12.2026)

/// Én feil i banneret øverst: hvilken tjeneste, feilkoden, hva som skjedde og «Prøv igjen».
struct HjemFeil: Identifiable, Equatable {
    let id = UUID()
    var tjeneste: String
    var kode: String
    var tekst: String
    var prov: (@MainActor () async -> Void)?
    static func == (a: HjemFeil, b: HjemFeil) -> Bool { a.id == b.id }
}

/// Kort feilkode til banneret og feilloggen («HTTP 503», «nett -1009»).
func hjemFeilkode(_ error: Error) -> String {
    if let u = error as? URLError { return "nett \(u.code.rawValue)" }
    if let a = error as? APIError, case .http(let k, _) = a, k != 0 { return "HTTP \(k)" }
    if let f = error as? SupabaseFeil, case .http(let k, _) = f { return "HTTP \(k)" }
    let n = error as NSError
    return "\(n.domain.split(separator: ".").last.map(String.init) ?? n.domain) \(n.code)"
}

/// Banneret øverst i vinduet, felles for iPhone og Mac. Står til det lukkes med × eller «Prøv igjen».
struct Feilbanner: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let f = store.feil {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(f.tjeneste) feilet (\(f.kode))").font(.subheadline.weight(.semibold))
                    Text(f.tekst).font(.caption).foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let prov = f.prov {
                    Button("Prøv igjen") { withAnimation(.snappy) { store.feil = nil }; Task { await prov() } }
                        .font(.subheadline.weight(.semibold))
                }
                Button { withAnimation(.snappy) { store.feil = nil } } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Skjul feilmeldingen")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
