import Foundation
import Felles
import Observation
import UniformTypeIdentifiers

/// All data appen viser. Henter fra Supabase-tabellene mote_moter, mote_saker, mote_dokumenter og mote_samtaler.
@MainActor @Observable
final class Store {
    var moter: [Mote] = []
    var saker: [String: [Sak]] = [:]        // mote_id → saker
    var dokumenter: [String: [Dokument]] = [:]
    /// Feil fra lageret vises som banner øverst med Prøv igjen og lagres i app_feil (gk-mote-1-02) – ikke rød tekst i lista.
    var feil: String? {
        didSet {
            guard feil != oldValue else { return }
            if let f = feil {
                Feilbanner.shared.vis(tjeneste: "Møter (Supabase)", feil: nil, melding: f, sted: "Store") { [weak self] in
                    Task { await self?.oppfriskAlt(tving: true) }
                }
            } else if let gammel = oldValue, Feilbanner.shared.feil?.tekst.hasSuffix(gammel) == true {
                Feilbanner.shared.lukk()
            }
        }
    }
    var laster = false
    /// Møter som lastes nå (viser «Laster …» i stedet for «Ingen saksliste»).
    var lasterMote: Set<String> = []
    @ObservationIgnored private var moteOppgaver: [String: Task<Void, Never>] = [:]
    var angre: Angre?

    struct Angre: Identifiable {
        let id = UUID()
        let tekst: String
        let handling: () -> Void
    }

    private let api = API.shared
    private let json = JSONDecoder()

    // MARK: Uten nett (0.4, Tor 2.12.2026)
    // Møtene, sakene og dokumentlisten lagres på enheten og vises med en gang, også uten dekning.
    // Originalene til møter de neste 14 dagene lastes ned i bakgrunnen og ligger i Application Support,
    // så sakspapirene kan leses på toget eller i et møterom uten nett.

    /// Satt når tallene vises fra enheten fordi serveren ikke svarte
    var utenNett: Date?

    private struct Lager: Codable {
        var moter: [Mote]
        var saker: [String: [Sak]]
        var dokumenter: [String: [Dokument]]
        var lagret: Date
    }

    private static var lagerFil: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("mote-lager.json")
    }

    static var filmappe: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var dir = base.appendingPathComponent("mote-filer", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? dir.setResourceValues(v)
        return dir
    }

    init() {
        if let d = try? Data(contentsOf: Self.lagerFil), let l = try? JSONDecoder().decode(Lager.self, from: d) {
            moter = l.moter; saker = l.saker; dokumenter = l.dokumenter
        }
    }

    // Lageret ryddes ikke for gamle møter (prøvd 22.12.2026, feiljakt yt-mote-1, og tatt ut igjen samme natt):
    // da sto gamle møter uten saksliste når han var uten nett. Alt han har åpnet, skal kunne leses på toget.

    /// Skriver lageret på enheten et halvt sekund etter siste endring, og koder og skriver det utenfor hovedtråden.
    /// Før ble hele lageret (alle møter, saker og dokumenter) kodet og skrevet på hovedtråden ved hver endring,
    /// hvert sekund mens Tor skrev et notat (feiljakt gk-mote-12). Kopien tas her (billig – verdityper).
    @ObservationIgnored private var lagerSkriving: Task<Void, Never>?

    private func lagre() { skrivLager(etter: 0.5) }

    private func skrivLager(etter vent: Double) {
        let forrige = lagerSkriving
        forrige?.cancel()
        let l = Lager(moter: moter, saker: saker, dokumenter: dokumenter, lagret: Date())
        let fil = Self.lagerFil
        lagerSkriving = Task.detached(priority: .utility) {
            if vent > 0 {
                try? await Task.sleep(for: .seconds(vent))
                if Task.isCancelled { return }
            }
            await forrige?.value   // eldre skriving først, så en gammel kopi aldri havner sist
            if let d = try? JSONEncoder().encode(l) { try? d.write(to: fil, options: .atomic) }
        }
    }

    // MARK: Autolagring av notater (feiljakt gk-mote-13)
    // Notatfeltene lagrer ett sekund etter siste tastetrykk. Ventetiden ligger her, ikke i hver skjerm, så det som
    // venter kan lagres med en gang når appen går i bakgrunnen eller avsluttes (⌘Q) – før kunne siste ord bli borte.

    /// Tidtakeren er felles fra 21.12.2026 (`UtsattLagring` i felles/Sources/Felles/Autolagring.swift) – samme oppførsel.
    private let utsatt = UtsattLagring(sekunder: 1)

    /// Kjører `lagre` ett sekund etter siste kall med samme nøkkel (for eksempel «sak-<id>»)
    func lagreSnart(_ nokkel: String, _ lagre: @escaping () -> Void) { utsatt.snart(nokkel, lagre) }

    /// Lagrer det som venter for én nøkkel med en gang. Brukes når et notatfelt forsvinner (på iPhone kan raden i
    /// møtelista rulles ut av bildet og lages på nytt) – ellers hentet det nye feltet forrige lagrede tekst, og de
    /// siste tegnene Tor skrev forsvant (13.12.2026).
    func lagreNa(_ nokkel: String) { utsatt.na(nokkel) }

    /// Glemmer det som venter (skjermen lagret det selv)
    func avbrytLagring(_ nokkel: String) { utsatt.avbryt(nokkel) }

    // MARK: Hovedpunkter fra møtenotatene (Tor 10.12.2026)
    // Tidtakeren ligger her, ikke i MoteNotater: på iPhone lages visningen på nytt når raden rulles bort og tilbake,
    // og da ble tidtakeren startet på nytt eller punktene laget for tidlig (13.12.2026).

    @ObservationIgnored private var punktTidtakere: [String: Task<Void, Never>] = [:]
    /// Møter der Claude rydder notatene nå
    var rydderPunkter: Set<String> = []
    /// Siste feil per møte da hovedpunktene skulle lages
    var punktFeil: [String: String] = [:]

    /// Notatet har tekst som ikke har hovedpunkter ennå
    func notatUtdatert(_ moteId: String, tekst: String? = nil) -> Bool {
        guard let m = mote(moteId) else { return false }
        let t = (tekst ?? m.mine_notater).trimmingCharacters(in: .whitespacesAndNewlines)
        return !t.isEmpty && m.notat_punkter?.fra != t
    }

    /// Lager hovedpunktene om `sekunder` – et nytt kall for samme møte starter tiden på nytt
    func lagPunkterSnart(_ moteId: String, om sekunder: Double) {
        punktTidtakere[moteId]?.cancel()
        punktTidtakere[moteId] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(sekunder))
            guard !Task.isCancelled, let self else { return }
            self.punktTidtakere[moteId] = nil
            await self.lagPunkter(moteId)
        }
    }

    /// Lager hovedpunktene nå (knappen «Oppdater hovedpunktene nå», eller når tiden er ute)
    func lagPunkter(_ moteId: String) async {
        punktTidtakere.removeValue(forKey: moteId)?.cancel()
        guard !rydderPunkter.contains(moteId) else { return }
        // Notatet må være lagret først, ellers lager Claude punkter av den gamle teksten
        let forLagring = mote(moteId)?.mine_notater
        lagreNa("mote-\(moteId)")
        guard notatUtdatert(moteId) else { return }
        rydderPunkter.insert(moteId); punktFeil[moteId] = nil
        defer { rydderPunkter.remove(moteId) }
        if mote(moteId)?.mine_notater != forLagring { try? await Task.sleep(for: .seconds(2)) }
        guard let body = try? JSONSerialization.data(withJSONObject: ["mote_id": moteId]) else { return }
        do {
            _ = try await API.shared.raw("functions/v1/mote-notatpunkter", body: body, timeout: 60)
            await lastMoter(stille: true)
        } catch {
            punktFeil[moteId] = Feiltekst.tekst(error)
            // Banner øverst med Prøv igjen, ikke rød tekst under notatene (gk-mote-1-02)
            Feilbanner.shared.vis(tjeneste: "Claude (hovedpunkter av notatene)", feil: error, sted: "lagPunkter") { [weak self] in
                Task { await self?.lagPunkter(moteId) }
            }
        }
    }

    /// Lagrer alt som venter, med en gang – appen går i bakgrunnen eller avsluttes. Køen til serveren ligger i
    /// UserDefaults og sendes ved neste oppstart hvis appen lukkes før den er sendt.
    /// `straks: false` (Mac mister fokus, iPhone blir inaktiv): det som venter sendes, men lageret skrives
    /// i bakgrunnen – ikke hele lageret kodet på hovedtråden ved hvert fokusbytte (gk-mote-2-12).
    func lagreAltNa(straks: Bool = true) {
        utsatt.altNa()
        guard straks else { skrivLager(etter: 0); return }
        lagerSkriving?.cancel()
        lagerSkriving = nil
        let l = Lager(moter: moter, saker: saker, dokumenter: dokumenter, lagret: Date())
        if let d = try? JSONEncoder().encode(l) { try? d.write(to: Self.lagerFil, options: .atomic) }
        UserDefaults.standard.synchronize()
    }

    // MARK: Endringer som ikke nådde serveren (gjennomgangen 7.12.2026)
    // Notater, standpunkt, status og program lagres på enheten med en gang. Uten nett legges endringen i en kø
    // som sendes før neste henting, så det Tor skrev på toget ikke forsvinner.

    /// `basis`: for fritekstfelt (notater) teksten endringen bygger på, så serveren kan flette i stedet for å skrive over
    private struct Ventende: Codable { var tabell: String; var id: String; var felt: Data; var forsok: Int? = nil; var basis: [String: String]? = nil
        /// Kontoen endringen er gjort med. Sendes bare med den (29.12.2026). nil i køer fra før.
        var konto: String? = nil
    }
    private static let venteNokkel = "mote-ventende-endringer"
    static func fletteNokkel(_ tabell: String, _ id: String, _ felt: String) -> String { "\(tabell):\(id):\(felt)" }
    @ObservationIgnored private var ventende: [Ventende] = {
        guard let d = UserDefaults.standard.data(forKey: Store.venteNokkel) else { return [] }
        return (try? JSONDecoder().decode([Ventende].self, from: d)) ?? []
    }()
    @ObservationIgnored private var senderVentende = false
    /// Endringer gjort med en annen konto, som må logge inn igjen. De venter til den er tilbake.
    @ObservationIgnored private var andresVentende: [Ventende] = []

    /// Skiller ut det som hører til en annen konto enn den som er inne, og henter tilbake det som hører til denne
    private func sorterKoen() {
        guard let konto = api.email else { return }
        let alle = andresVentende + ventende
        let andres = alle.filter { $0.konto != nil && $0.konto != konto }
        guard !andres.isEmpty || !andresVentende.isEmpty else { return }
        andresVentende = andres
        ventende = alle.filter { $0.konto == nil || $0.konto == konto }
        lagreVentende()
    }

    /// Endringer som ikke er sendt ennå (Logg ut spør når noe venter, gk-mote-1-25)
    var antallVentende: Int { ventende.count }
    /// «Logg ut og kast N endringer»: køen tømmes, så den ikke sendes med neste konto
    func kastVentende() { ventende = []; lagreVentende() }

    private func lagreVentende() {
        UserDefaults.standard.set(try? JSONEncoder().encode(andresVentende + ventende), forKey: Self.venteNokkel)
    }

    /// Lagrer lokalt med en gang og sender til serveren. Feiler det på grunn av nettet, legges endringen i køen.
    private func skriv(_ tabell: String, _ id: String, _ felt: [String: Any], basis: [String: String] = [:]) {
        lokaleSkriv[id] = Date()
        lagre()
        // Alt går gjennom køen, så rekkefølgen er fast: to raske endringer på samme felt kunne ellers ende med den
        // eldste på serveren (gjennomgang 12.12.2026).
        // Uten nett ble det én oppføring per autolagring (hvert sekund under skriving). Nå slås en ny endring sammen
        // med siste oppføring for samme rad, så bare siste verdi per felt sendes (feiljakt gk-mote-12). Oppføringen
        // som sendes akkurat nå (først i køen), røres ikke.
        if let i = ventende.lastIndex(where: { $0.tabell == tabell && $0.id == id }), !(i == 0 && senderVentende),
           var gamle = (try? JSONSerialization.jsonObject(with: ventende[i].felt)) as? [String: Any] {
            // Venter feltet alt usendt, gjelder basisen fra første endring – den nye bygger på tekst serveren aldri har sett
            var b = ventende[i].basis ?? [:]
            for (k, v) in basis where gamle[k] == nil { b[k] = v }
            gamle.merge(felt) { _, ny in ny }
            guard let data = try? JSONSerialization.data(withJSONObject: gamle) else { return }
            ventende[i].felt = data
            ventende[i].basis = b.isEmpty ? nil : b
        } else {
            guard let data = try? JSONSerialization.data(withJSONObject: felt) else { return }
            ventende.append(Ventende(tabell: tabell, id: id, felt: data, basis: basis.isEmpty ? nil : basis, konto: api.email))
        }
        lagreVentende()
        Task { await sendVentende() }
    }

    /// Serveren flettet notatet med noe som var skrevet på en annen enhet: vis den flettede teksten, men bare når
    /// ingenting nyere er skrevet her (da flettes det ved neste sending).
    private func taImotFlettet(_ e: Ventende, _ felt: String, sendt: String, svar: String) {
        guard svar != sendt, felt == "mine_notater" else { return }
        let nyere = ventende.dropFirst().contains { v in
            v.tabell == e.tabell && v.id == e.id && ((try? JSONSerialization.jsonObject(with: v.felt)) as? [String: Any])?[felt] != nil
        }
        guard !nyere else { return }
        if e.tabell == "mote_moter", let i = moter.firstIndex(where: { $0.id == e.id }), moter[i].mine_notater == sendt {
            moter[i].mine_notater = svar; lagre()
        } else if e.tabell == "mote_saker" {
            for (m, liste) in saker {
                guard let i = liste.firstIndex(where: { $0.id == e.id }) else { continue }
                if liste[i].mine_notater == sendt { saker[m]?[i].mine_notater = svar; lagre() }
                break
            }
        }
    }

    /// Sender køen i rekkefølge. Stopper ved første nettfeil.
    func sendVentende() async {
        guard !senderVentende else { return }
        sorterKoen()
        guard !ventende.isEmpty else { return }
        senderVentende = true
        defer { senderVentende = false }
        while let e = ventende.first {
            var felt = (try? JSONSerialization.jsonObject(with: e.felt) as? [String: Any]) ?? [:]
            // Endringen kastes bare når serveren avviser selve endringen (4xx). Alt annet – nett, avbrutt kall,
            // innlogging, serverfeil – beholder den og prøver senere (gjennomgang 12.12.2026)
            do {
                // Notater flettes på serveren mot teksten de bygde på (26.12.2026). Et nytt forsøk gir samme svar.
                var flettet: [(felt: String, sendt: String, svar: String)] = []
                for (k, b) in (e.basis ?? [:]).sorted(by: { $0.key < $1.key }) {
                    guard let ny = felt[k] as? String else { continue }
                    do {
                        if let svar = try await api.flett(e.tabell, id: e.id, felt: k, basis: b, ny: ny) { flettet.append((k, ny, svar)) }
                        // Tomt svar er ikke «lagret»: bare når raden sikkert er slettet, slippes endringen (29.12.2026)
                        else if try await !api.radenErBorte(e.tabell, id: e.id) { throw IkkeLagret() }
                        felt[k] = nil
                    } catch APIError.http(404, _) {}   // funksjonen finnes ikke i databasen: lagres som før
                }
                if !felt.isEmpty { try await api.update(e.tabell, id: e.id, felt, stamp: false) }
                for f in flettet { taImotFlettet(e, f.felt, sendt: f.sendt, svar: f.svar) }
                lokaleSkriv[e.id] = Date()   // 30 s regnes fra endringen er på serveren, ikke fra tastetrykket
            } catch where Self.erAvvist(error) { feil = "En endring kunne ikke lagres: \(Feiltekst.norsk(error))" }
            catch {
                // En rad som får serverfeil igjen og igjen, skal ikke holde igjen alt bak seg (gk-mote-2-06):
                // etter tre forsøk legges den bakerst, og resten sendes. Nettfeil stopper køen som før.
                guard case APIError.http(let kode, _) = error, kode >= 500, ventende.count > 1,
                      let f = ventende.first, f.tabell == e.tabell, f.id == e.id else { return }
                var e = ventende.removeFirst()
                e.forsok = (e.forsok ?? 0) + 1
                if e.forsok! < 3 { ventende.insert(e, at: 0); lagreVentende(); return }
                e.forsok = 0
                Feillogg.logg("Store sendVentende", "Endring i \(e.tabell) får serverfeil \(kode) – lagt bakerst i køen", feil: error)
                // Ligger det en nyere endring av samme rad bak i køen, slås den gamle inn i den (nyeste verdi per felt
                // vinner) i stedet for å legges bakerst – ellers ble den gamle teksten sendt sist og sto igjen på
                // serveren (feiljakt 2026-12-22-fe-mote-4).
                if let j = ventende.firstIndex(where: { $0.tabell == e.tabell && $0.id == e.id }),
                   var samlet = (try? JSONSerialization.jsonObject(with: e.felt)) as? [String: Any],
                   let nyere = (try? JSONSerialization.jsonObject(with: ventende[j].felt)) as? [String: Any] {
                    // Basisen følger den eldste usendte teksten: den nyere bygde på tekst serveren aldri fikk
                    var b = ventende[j].basis ?? [:]
                    for k in samlet.keys where samlet[k] is String { b[k] = e.basis?[k] }
                    ventende[j].basis = b.isEmpty ? nil : b
                    samlet.merge(nyere) { _, ny in ny }
                    if let data = try? JSONSerialization.data(withJSONObject: samlet) { ventende[j].felt = data }
                } else {
                    ventende.append(e)
                }
                lagreVentende()
                continue
            }
            // «Logg ut og kast N endringer» kan ha tømt køen mens kallet gikk: ta bare bort den som ble sendt
            // (removeFirst på en tom kø stopper appen, kontroll 2026-12-22-ko-mote-2)
            guard let f = ventende.first, f.tabell == e.tabell, f.id == e.id, f.felt == e.felt else { continue }
            ventende.removeFirst(); lagreVentende()
        }
    }

    private static func erAvvist(_ e: Error) -> Bool {
        if case APIError.http(let kode, _) = e { return (400..<500).contains(kode) && ![401, 408, 429].contains(kode) }
        return false
    }

    private static func erNett(_ e: Error) -> Bool {
        guard let u = e as? URLError else { return false }
        return [.notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost,
                .cannotConnectToHost, .dataNotAllowed, .internationalRoamingOff].contains(u.code)
    }

    /// Henter sakene og originalene til møter de neste 14 dagene, så de kan leses uten nett
    @ObservationIgnored private var forbereder = false
    private func forbered() async {
        guard !forbereder else { return }
        forbereder = true
        defer { forbereder = false }
        let snart = kommende.filter { ($0.startDato ?? .distantFuture) < Date().addingTimeInterval(14 * 86400) }
        for m in snart {
            if saker[m.id] == nil || dokumenter[m.id] == nil { await lastMote(m.id) }
            for d in dokumenter[m.id] ?? [] {
                if let sti = d.sti { _ = try? await apneFil(sti: sti, filnavn: d.filnavn, mappe: d.id, sjekk: false) }
            }
        }
        ryddFiler()
    }

    /// Originaler til møter som var for mer enn 60 dager siden, slettes fra enheten (de ligger fortsatt på serveren)
    private func ryddFiler() {
        let gamle = Set(moter.filter { ($0.startDato ?? .distantFuture) < Date().addingTimeInterval(-60 * 86400) }.map(\.id))
        for (mid, docs) in dokumenter where gamle.contains(mid) {
            for d in docs { try? FileManager.default.removeItem(at: Self.filmappe.appendingPathComponent(d.id, isDirectory: true)) }
        }
    }

    // MARK: Møter

    /// Møtene som står i møtelista. Arkiverte møter (skisse 7, 12.12.2026) ligger fortsatt i `moter`, så de kan
    /// åpnes fra søk og fra «Arkiverte møter», men de er ikke med i noen av listene under.
    var synlige: [Mote] { moter.filter { !$0.erArkivert } }
    var arkiverte: [Mote] { moter.filter(\.erArkivert).sorted { ($0.startDato ?? .distantPast) > ($1.startDato ?? .distantPast) } }
    var kommende: [Mote] { synlige.filter(\.erKommende).sorted { ($0.startDato ?? .distantFuture) < ($1.startDato ?? .distantFuture) } }
    var tidligere: [Mote] { synlige.filter { !$0.erKommende && !$0.erUtsatt } }
    /// Møter utsatt på ubestemt tid (Tor 6.12.2026)
    var utsatte: [Mote] { synlige.filter(\.erUtsatt).sorted { ($0.startDato ?? .distantPast) > ($1.startDato ?? .distantPast) } }

    /// Etter «Logg ut» skal møtene ikke ligge igjen utenfor appen: widgeten «Neste møte» (også på låseskjermen),
    /// Spotlight og varslene «Møtet starter om 15 minutter» tømmes (feiljakt 2026-12-22-fe-mote-7).
    /// De fylles igjen ved neste henting etter innlogging.
    @ObservationIgnored private var sistLagtUt: Date?

    func ryddEtterUtlogging() {
        sistLagtUt = nil
        Varsler.shared.planlegg([])
        NesteMoter.skriv([])
        MoteSpotlight.tom()
    }

    /// `stille`: hentet fordi noe endret seg (Live) – ingen «Laster …» og ingen forberedelse av filer.
    func lastMoter(stille: Bool = false) async {
        if !stille { laster = true }
        defer { if !stille { laster = false } }
        await sendVentende()   // det som ble skrevet uten nett, først – ellers overskrives det av serverens utgave
        do {
            let nye: [Mote] = try await api.select("mote_moter", [URLQueryItem(name: "order", value: "start.desc.nullsfirst")])
            // En tom liste kan være en innlogging som ikke er bekreftet: møtene her beholdes til det er avklart (29.12.2026)
            if nye.isEmpty, !moter.isEmpty { try await api.sikreBekreftet() }
            let flettet = nye.map { flett($0) }
            let endret = flettet != moter
            if endret { moter = flettet; lagre() }
            // Varsler, widget og Spotlight legges ut når møtelista er endret, og ellers høyst hvert 10. minutt
            // (tiden går, så «kommende» endrer seg) – før ved hver henting, også Lives (feiljakt yt-mote-8)
            if endret || sistLagtUt.map({ Date().timeIntervalSince($0) > 600 }) ?? true {
                sistLagtUt = Date()
                Varsler.shared.planlegg(kommende)   // varsel 15 min før møtet starter (Tor: ja 20.12.2026)
                NesteMoter.skriv(kommende)          // widgeten og Snarveier (Snarveier.swift)
                MoteSpotlight.indekser(synlige)     // møtene i Spotlight
            }
            feil = nil
            utenNett = nil
            if !stille { Task { await forbered() } }
        } catch {
            if Self.erNett(error), !moter.isEmpty {
                utenNett = (try? Self.lagerFil.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
            } else if !erAvbrutt(error) {
                feil = Feiltekst.norsk(error)
            }
        }
    }

    /// Henter sakene og dokumentene til et møte. Kjøres som egen oppgave, så den ikke avbrytes når SwiftUI bygger
    /// visningen på nytt (det ga tom saksliste). Flere kall for samme møte samtidig deler én henting.
    func lastMote(_ id: String) async {
        if let t = moteOppgaver[id] { await t.value; return }
        lasterMote.insert(id)
        let t = Task { await self.hentMote(id) }
        moteOppgaver[id] = t
        await t.value
        moteOppgaver[id] = nil
        lasterMote.remove(id)
    }

    private func erAvbrutt(_ e: Error) -> Bool {
        e is CancellationError || (e as? URLError)?.code == .cancelled
    }

    /// Saker og dokumenter hentes hver for seg, så en feil i den ene ikke tømmer den andre.
    private func hentMote(_ id: String) async {
        await sendVentende()
        var noeEndret = false, hentet = true
        do {
            let s: [Sak] = try decode(try await api.rest("GET", "mote_saker", query: [
                URLQueryItem(name: "select", value: Sak.kolonner),
                URLQueryItem(name: "mote_id", value: "eq.\(id)"),
                URLQueryItem(name: "order", value: "rekkefolge")]))
            let gamle = saker[id] ?? []
            if s.isEmpty, !gamle.isEmpty { try await api.sikreBekreftet() }
            let flettet = s.map { ny in flett(ny, gammel: gamle.first { $0.id == ny.id }) }
            if saker[id] != flettet { saker[id] = flettet; noeEndret = true }
        } catch let e where !erAvbrutt(e) && !Self.erNett(e) { hentet = false; feil = "Fikk ikke hentet sakene: \(Feiltekst.norsk(e))" } catch { hentet = false }
        do {
            let d: [Dokument] = try decode(try await api.rest("GET", "mote_dokumenter", query: [
                URLQueryItem(name: "select", value: Dokument.kolonner),
                URLQueryItem(name: "mote_id", value: "eq.\(id)"),
                URLQueryItem(name: "order", value: "mottatt.desc,id.asc")]))
            if taImot(d, i: id) { noeEndret = true }
        } catch let e where !erAvbrutt(e) && !Self.erNett(e) { hentet = false; feil = "Fikk ikke hentet dokumentene: \(Feiltekst.norsk(e))" } catch { hentet = false }
        if let m: [Mote] = try? await api.select("mote_moter", [URLQueryItem(name: "id", value: "eq.\(id)")]),
           let ny = m.first, let i = moter.firstIndex(where: { $0.id == id }) {
            let f = flett(ny)
            if moter[i] != f { moter[i] = f; noeEndret = true }
        }
        if hentet { sistHentet[id] = Date() }   // et kall som feilet, teller ikke som ferskt (kontroll 2026-12-22-ko-mote-3)
        if noeEndret { lagre() }   // før ble hele lageret skrevet til disk etter hver henting, også uten endring
    }

    /// Dokumentlista til et møte er hentet. Svarer om noe var endret.
    private func taImot(_ d: [Dokument], i id: String) -> Bool {
        let forrige = dokumenter[id]
        if forrige != d { dokumenter[id] = d }
        // Forslag: varsel om nye sakspapirer, og last dem ned med en gang så de kan leses uten nett
        Varsler.shared.dokumenterHentet(mote(id), gamle: forrige, nye: d)
        let nyeIder = Set(d.map(\.id)).subtracting((forrige ?? []).map(\.id))
        if forrige != nil, !nyeIder.isEmpty {
            Task { for dok in d where nyeIder.contains(dok.id) && dok.sti != nil { _ = try? await apne(dok) } }
        }
        return forrige != d
    }

    /// Bare id og endringstid: nok til å se om noe i et møte er nytt, endret eller slettet
    private struct Sakstempel: Decodable { let id: String; let mote_id: String; let oppdatert: String? }

    /// Finner møtene der sakene er endret siden sist, med to små kall for alle møtene i stedet for tre store per møte
    /// (feiljakt 2026-12-22-yt-mote-4). Dokumentlistene er små og tas imot her. Møteradene er alt hentet av lastMoter.
    /// En slettet sak gir færre id-er enn på enheten, så møtet hentes da også. Feiler kallene, hentes alle som før.
    private func endredeMoter(_ ider: [String]) async -> [String] {
        guard !ider.isEmpty else { return [] }
        let i = URLQueryItem(name: "mote_id", value: "in.(\(ider.joined(separator: ",")))")
        do {
            let stempler: [Sakstempel] = try await api.select("mote_saker", [i], kolonner: "id,mote_id,oppdatert")
            let dok: [Dokument] = try await api.select("mote_dokumenter", [i, URLQueryItem(name: "order", value: "mottatt.desc")], kolonner: Dokument.kolonner)
            let nyeSaker = Dictionary(grouping: stempler, by: \.mote_id), nyeDok = Dictionary(grouping: dok, by: \.mote_id)
            var endret: [String] = [], noeEndret = false
            for id in ider {
                if dokumenter[id] != nil, taImot(nyeDok[id] ?? [], i: id) { noeEndret = true }
                let paServer = Dictionary((nyeSaker[id] ?? []).map { ($0.id, $0.oppdatert ?? "") }, uniquingKeysWith: { a, _ in a })
                let her = saker[id].map { Dictionary($0.map { ($0.id, $0.oppdatert ?? "–") }, uniquingKeysWith: { a, _ in a }) }
                if her == paServer, dokumenter[id] != nil { sistHentet[id] = Date() } else { endret.append(id) }
            }
            if noeEndret { lagre() }
            return endret
        } catch {
            if Self.erNett(error) || erAvbrutt(error) { sistOppfrisket = nil; return [] }   // prøves igjen når nettet er tilbake
            return ider
        }
    }

    // MARK: Live (Tor 9.12.2026)
    // Supabase sier fra når noe endres (Live.swift). Da hentes bare det møtet på nytt – vanlige databaseoppslag.
    // Det du nettopp har skrevet selv (siste 30 sekunder, eller i køen uten nett) beholdes, så et notat du
    // holder på med ikke byttes ut av en eldre utgave fra serveren.

    @ObservationIgnored private var lokaleSkriv: [String: Date] = [:]

    /// Skrev denne enheten raden selv nå nettopp? (Live bruker den til å vente med å hente sitt eget ekko)
    func skrevHer(_ id: String) -> Bool { endretLokalt(id) }

    /// Når hvert møte sist ble hentet (feiljakt 2026-12-22-yt-mote-8)
    @ObservationIgnored private var sistHentet: [String: Date] = [:]

    /// Møtesiden kommer fram (også hver gang han går tilbake fra en sak): hent ikke på nytt når møtet er hentet
    /// siste minutt og sanntidskanalen står – den sier fra om alt som endres. Dra ned for å oppdatere henter alltid.
    func lastMoteVedVisning(_ id: String) async {
        if saker[id] != nil, let t = sistHentet[id], Date().timeIntervalSince(t) < 60, Live.shared.erTilkoblet { return }
        await lastMote(id)
    }

    private func endretLokalt(_ id: String) -> Bool {
        if ventende.contains(where: { $0.id == id }) { return true }
        if let t = lokaleSkriv[id], Date().timeIntervalSince(t) < 30 { return true }
        return false
    }

    private func flett(_ ny: Sak, gammel: Sak?) -> Sak {
        guard let g = gammel, endretLokalt(ny.id) else { return ny }
        var r = ny
        r.mine_notater = g.mine_notater; r.mitt_standpunkt = g.mitt_standpunkt; r.lest = g.lest; r.status = g.status
        r.oppdatert = g.oppdatert   // enhetens utgave er beholdt, så raden regnes ikke som hentet – neste runde tar den
        return r
    }

    private func flett(_ ny: Mote) -> Mote {
        guard endretLokalt(ny.id), let g = moter.first(where: { $0.id == ny.id }) else { return ny }
        var r = ny
        r.mine_notater = g.mine_notater; r.forberedt = g.forberedt; r.status = g.status; r.tidsplan = g.tidsplan
        // «Endre møtet» og arkivering (skisse 7, 12.12.2026)
        r.tittel = g.tittel; r.organ = g.organ; r.start = g.start; r.slutt = g.slutt; r.sted = g.sted; r.arkivert = g.arkivert; r.heldag = g.heldag
        return r
    }

    /// Henter et møte på nytt i det stille (uten «Henter sakslista …»), men bare hvis det er lastet fra før.
    func oppfrisk(_ id: String) async {
        guard saker[id] != nil || dokumenter[id] != nil, moteOppgaver[id] == nil else { return }
        await hentMote(id)
    }

    /// Etter at forbindelsen har vært borte: hent møtelista og alle åpne møter på nytt.
    @ObservationIgnored private var sistOppfrisket: Date?

    func oppfriskAlt(tving: Bool = false) async {
        // Appen blir aktiv OG Live kobler til igjen like etter: hent bare én gang (gk-mote-1-14). Prøv igjen og slettinger tvinger.
        if !tving, let s = sistOppfrisket, Date().timeIntervalSince(s) < 15 { return }
        sistOppfrisket = Date()
        await lastMoter(stille: true)
        // Uten nett ble ingenting hentet: da skal ikke sperren på 15 s stoppe hentingen når Live kobler til igjen like
        // etter – endringene mens nettet var borte kom ellers aldri fram (kontroll 2026-12-22-ko-mote-3)
        if utenNett != nil { sistOppfrisket = nil }
        // Bare møter som er aktuelle nå (kommende, pågående eller siste uke) – før ble alle møter som noen gang
        // er lastet hentet ett og ett hver gang appen ble åpnet. Eldre møter oppdateres når de åpnes.
        let aktuelle = Set(moter.filter { $0.erKommende || $0.pagar() || ($0.startDato ?? .distantPast) > Date().addingTimeInterval(-7 * 86400) }.map(\.id))
        // Fire møter om gangen i stedet for ett og ett (feiljakt 2026-12-22-yt-mote-4)
        let alle = Set(saker.keys).union(dokumenter.keys).filter { aktuelle.contains($0) }
        // Bare møtene der noe er endret hentes med full tekst. «Prøv igjen» og en slettet rad (tving) henter alle som før.
        let ider = tving ? Array(alle) : await endredeMoter(Array(alle))
        await withTaskGroup(of: Void.self) { g in
            var i = 0
            for id in ider {
                if i >= 4 { await g.next() }
                i += 1
                g.addTask { await self.oppfrisk(id) }
            }
        }
        // Sakspapirene til nye møter de neste 14 dagene lastes ned også når appen kommer fram igjen, ikke bare ved oppstart
        // (falt ut da forgrunnen gikk over til stille henting 21.12, kontroll 2026-12-22-ko-mote-4)
        if utenNett == nil { Task { await forbered() } }
    }

    /// Alle møtene saken har vært eller skal være oppe i, eldst først (tom når saken bare er i ett møte)
    func sakensGang(_ sakId: String) async -> [Gangsteg] {
        let body = try? JSONSerialization.data(withJSONObject: ["p_sak": sakId])
        guard let g: [Gangsteg] = try? decode(try await api.rest("POST", "rpc/mote_sakens_gang", body: body)), g.count > 1 else { return [] }
        for steg in g where saker[steg.mote_id] == nil { await hentMote(steg.mote_id) }
        return g
    }

    func mote(_ id: String) -> Mote? { moter.first { $0.id == id } }

    /// Møtet et dokument hører til (nil til Claude har lest det og funnet møtet)
    func moteFor(dokument id: String) async -> String? {
        let d: [Dokument]? = try? await api.select("mote_dokumenter", [URLQueryItem(name: "id", value: "eq.\(id)")])
        return d?.first?.mote_id
    }
    func sak(_ id: String) -> Sak? { saker.values.lazy.flatMap { $0 }.first { $0.id == id } }

    /// Id-en til et nytt møte/en ny sak som ikke ble bekreftet lagret. Prøver Tor igjen med det samme,
    /// brukes samme id, så et nettglipp rett etter lagringen ikke gir to like (feiljakt gk-mote-10).
    @ObservationIgnored private var forsokId: [String: String] = [:]

    func nyttMote(tittel: String, organ: String, start: Date, sted: String, heldag: Bool = false) async -> Mote? {
        let nokkel = ["mote", tittel, organ, Dato.skriv(start), sted, "\(heldag)"].joined(separator: "|")
        let id = forsokId[nokkel] ?? UUID().uuidString.lowercased()
        forsokId[nokkel] = id
        do {
            try await api.insertEnGang("mote_moter", ["id": id, "tittel": tittel, "organ": organ, "start": Dato.skriv(start),
                                                      "sted": sted, "status": "kommende", "heldag": heldag])
            forsokId[nokkel] = nil
            // Arket lukkes så snart raden er lagret: møtet legges inn her, og lista hentes i bakgrunnen.
            // Før ventet arket på hele møtelista (feiljakt gk-mote-10).
            if mote(id) == nil {
                moter.insert(Mote(id: id, tittel: tittel, organ: organ, start: Dato.skriv(start), sted: sted, status: "kommende",
                                  mine_notater: "", forberedt: false, heldag: heldag), at: 0)
                lagre()
            }
            Task { await lastMoter(stille: true) }
            return mote(id)
        } catch { feil = Feiltekst.norsk(error); return nil }
    }

    /// Programmet flyttet like mange dager som møtet, når det begynner på møtets gamle dato (samme regel som mote_flytt_slutt)
    static func flyttet(_ plan: [Programpunkt]?, fra: Date, til: Date) -> [Programpunkt]? {
        guard let plan, let forste = plan.compactMap({ Dato.les($0.tid) }).min() else { return plan }
        let k = Calendar.current
        let dager = k.dateComponents([.day], from: k.startOfDay(for: fra), to: k.startOfDay(for: til)).day ?? 0
        guard dager != 0, k.isDate(forste, inSameDayAs: fra) else { return plan }
        return plan.map { p in
            guard let d = Dato.les(p.tid), let ny = k.date(byAdding: .day, value: dager, to: d) else { return p }
            var p = p; p.tid = Dato.skriv(ny); return p
        }
    }

    func oppdaterMote(_ id: String, _ felt: [String: Any]) {
        var basis: [String: String] = [:]
        if let i = moter.firstIndex(where: { $0.id == id }) {
            if let v = felt["mine_notater"] as? String {
                let for_ = moter[i].mine_notater
                basis["mine_notater"] = Flettegrunnlag.ta(Self.fletteNokkel("mote_moter", id, "mine_notater"), appenHar: for_) ?? for_
                moter[i].mine_notater = v
            }
            if let v = felt["forberedt"] as? Bool { moter[i].forberedt = v }
            if let v = felt["status"] as? String { moter[i].status = v }
            // «Endre møtet» (skisse 7, 12.12.2026)
            if let v = felt["tittel"] as? String { moter[i].tittel = v }
            if let v = felt["organ"] as? String { moter[i].organ = v }
            if let v = felt["start"] as? String {
                // Slutten flyttes like mye som starten – det samme gjør databasen (mote_flytt_slutt, kontroll 2026-12-22-ko-mote-8)
                if let g = moter[i].startDato, let n = Dato.les(v), let s = moter[i].sluttDato, s >= g {
                    moter[i].slutt = Dato.skriv(s.addingTimeInterval(n.timeIntervalSince(g)))
                }
                // Programmet flyttes like mange dager, som i databasen – ellers viste og lagret «Program og saker» de gamle
                // datoene over de nye (ko-mote-23)
                if let g = moter[i].startDato, let n = Dato.les(v) { moter[i].tidsplan = Self.flyttet(moter[i].tidsplan, fra: g, til: n) }
                moter[i].start = v
            }
            if let v = felt["sted"] as? String { moter[i].sted = v }
            if let v = felt["heldag"] as? Bool { moter[i].heldag = v }
            if felt.keys.contains("arkivert") { moter[i].arkivert = felt["arkivert"] as? String }
        }
        skriv("mote_moter", id, felt, basis: basis)
    }

    /// Arkiverer møtet (skisse 7, Tor 12.12.2026: arkiver i stedet for å slette). Møtet går ut av møtelista, men
    /// sakene, notatene, standpunktene, dokumentene og opptakene er urørt og gir fortsatt treff i søk.
    func arkiver(_ id: String) {
        oppdaterMote(id, ["arkivert": Dato.skriv(.now)])
        angre = Angre(tekst: "Møtet er arkivert") { [weak self] in self?.hentTilbake(id) }
    }

    /// Henter et arkivert møte tilbake i møtelista
    func hentTilbake(_ id: String) {
        oppdaterMote(id, ["arkivert": NSNull()])
    }

    /// Lagrer et endret program (tidsplan) for møtet (Tor 3.12.2026)
    func lagreTidsplan(_ moteId: String, _ plan: [Programpunkt]) {
        if let i = moter.firstIndex(where: { $0.id == moteId }) { moter[i].tidsplan = plan }
        let rader: [[String: Any]] = plan.map { p in
            var r: [String: Any] = ["tid": p.tid, "tekst": p.tekst, "type": p.type ?? "sak"]
            if let s = p.saker { r["saker"] = s }
            return r
        }
        skriv("mote_moter", moteId, ["tidsplan": rader])
    }

    /// Ny sak lagt til i møtet (for eksempel en sak som kommer inn under møtet)
    /// Svarer om saken ble lagret, så skjemaet bare tømmes når den faktisk er lagt inn (feiljakt b30-08)
    @discardableResult
    func nySak(moteId: String, nr: String?, tittel: String, type: String) async -> Bool {
        let rekke = ((saker[moteId] ?? []).map(\.rekkefolge).max() ?? 0) + 1
        let nokkel = ["sak", moteId, nr ?? "", tittel, type].joined(separator: "|")
        let id = forsokId[nokkel] ?? UUID().uuidString.lowercased()
        forsokId[nokkel] = id
        var felt: [String: Any] = ["id": id, "mote_id": moteId, "tittel": tittel, "type": type, "rekkefolge": rekke, "status": "ny"]
        if let nr { felt["nr"] = nr }
        do {
            try await api.insertEnGang("mote_saker", felt)
            forsokId[nokkel] = nil
            // Saken legges inn her med en gang, og møtet hentes i bakgrunnen – skjemaet venter ikke (feiljakt gk-mote-10)
            if !(saker[moteId] ?? []).contains(where: { $0.id == id }) {
                saker[moteId, default: []].append(Sak(id: id, mote_id: moteId, nr: nr, rekkefolge: rekke, tittel: tittel, type: type,
                                                      tekst_md: "", status: "ny", endringer: [], mine_notater: "", lest: false))
                lagre()
            }
            Task { await lastMote(moteId) }
            return true
        }
        catch { feil = "Saken ble ikke lagt til: " + Feiltekst.norsk(error); return false }
    }

    // MARK: Saker

    func oppdaterSak(_ sak: Sak, _ felt: [String: Any]) {
        var basis: [String: String] = [:]
        if var liste = saker[sak.mote_id], let i = liste.firstIndex(where: { $0.id == sak.id }) {
            if felt.keys.contains("mitt_standpunkt") { liste[i].mitt_standpunkt = felt["mitt_standpunkt"] as? String }
            if let v = felt["mine_notater"] as? String {
                let for_ = liste[i].mine_notater
                basis["mine_notater"] = Flettegrunnlag.ta(Self.fletteNokkel("mote_saker", sak.id, "mine_notater"), appenHar: for_) ?? for_
                liste[i].mine_notater = v
            }
            if let v = felt["lest"] as? Bool { liste[i].lest = v }
            if let v = felt["status"] as? String { liste[i].status = v }
            saker[sak.mote_id] = liste
        }
        skriv("mote_saker", sak.id, felt, basis: basis)
    }

    func settStandpunkt(_ sak: Sak, _ s: Standpunkt?) {
        oppdaterSak(sak, ["mitt_standpunkt": s?.rawValue ?? NSNull()])
    }

    /// Saker som skal vedtas i kommende møter.
    func taStilling() async throws -> [SakMedMote] {
        try decode(try await api.rest("GET", "mote_saker", query: [
            URLQueryItem(name: "select", value: "id,mote_id,nr,tittel,type,forslag,sammendrag,status,mitt_standpunkt,mote_moter!inner(tittel,start,status)"),
            URLQueryItem(name: "mote_moter.status", value: "in.(kommende,utsatt)"),
            URLQueryItem(name: "mote_moter.arkivert", value: "is.null"),   // arkiverte møter er ute av «Ta stilling» (skisse 7)
            URLQueryItem(name: "type", value: "in.(vedtak,valg)"),
            URLQueryItem(name: "status", value: "neq.trukket"),
            URLQueryItem(name: "order", value: "rekkefolge")]))
    }

    /// Går gjennom køen som alt annet (gk-mote-2-01): uten nett ble valget borte, nå sendes det når nettet er tilbake.
    func settStandpunkt(sakId: String, _ s: Standpunkt?) async {
        skriv("mote_saker", sakId, ["mitt_standpunkt": s?.rawValue ?? NSNull()])
    }

    // MARK: Søk og KI

    func sok(_ q: String) async throws -> [Sokestreff] {
        let body = try JSONSerialization.data(withJSONObject: ["q": q, "grense": 60])
        return try decode(try await api.rest("POST", "rpc/mote_sok", body: body))
    }

    /// Resten av søket (skisse 12, 12.12.2026): møter, mine notater, dokumenter og opptak/referat. Arkiverte møter er med.
    func sokMer(_ q: String) async throws -> [SokMer] {
        let body = try JSONSerialization.data(withJSONObject: ["q": q, "grense": 15])
        return try decode(try await api.rest("POST", "rpc/mote_sok_mer", body: body))
    }

    func spor(_ sporsmal: String, moteId: String? = nil, sakId: String? = nil, tema: String? = nil) async throws -> Samtale {
        var b: [String: Any] = ["sporsmal": sporsmal]
        if let moteId { b["mote_id"] = moteId }
        if let sakId { b["sak_id"] = sakId }
        if let tema { b["tema"] = tema }
        let data = try await api.raw("functions/v1/mote/spor", body: try JSONSerialization.data(withJSONObject: b), timeout: 180)
        return try json.decode(Samtale.self, from: data)
    }

    func samtaler(moteId: String? = nil, sakId: String? = nil, tema: String? = nil) async -> [Samtale] {
        // De 100 nyeste, vist eldst først (feiljakt b30-03)
        var q = [URLQueryItem(name: "order", value: "opprettet.desc"), URLQueryItem(name: "limit", value: "100")]
        if let tema { q.append(URLQueryItem(name: "tema", value: "eq.\(tema)")) }
        else if let sakId { q.append(URLQueryItem(name: "sak_id", value: "eq.\(sakId)")) }
        else if let moteId { q.append(URLQueryItem(name: "mote_id", value: "eq.\(moteId)")); q.append(URLQueryItem(name: "sak_id", value: "is.null")) }
        else { q.append(URLQueryItem(name: "mote_id", value: "is.null")); q.append(URLQueryItem(name: "tema", value: "is.null")) }
        let s: [Samtale] = (try? await api.select("mote_samtaler", q)) ?? []
        return s.reversed()
    }

    func oppsummer(_ moteId: String) async {
        let b = try? JSONSerialization.data(withJSONObject: ["mote_id": moteId, "vent": true])
        // Feilen vises i møtelista – før skjedde det ingenting når sammendraget ikke ble laget (funksjonsgjennomgang 12.12.2026)
        do { _ = try await api.raw("functions/v1/mote/oppsummer", body: b, timeout: 180) }
        catch { if !erAvbrutt(error) { feil = "Sammendraget ble ikke laget: \(Feiltekst.norsk(error))" } }
        await lastMote(moteId)
    }

    // MARK: Dokumenter

    /// Laster opp en fil (fra «Del» eller Filer), lagrer originalen og lar KI føre den inn i riktig møte og sak.
    /// Etter opplasting: hent møtet på nytt hvert 5. sekund til Claude har lest dokumentene (høyst 2 minutter).
    /// Står Live-forbindelsen, kommer endringen av seg selv – da spørres det bare hvert 20. sekund som reserve (gk-mote-2-14).
    func ventPaaTolking(_ moteId: String) async {
        var brukt = 0.0
        while brukt < 120 {
            let pause = Live.shared.erTilkoblet ? 20.0 : 5.0
            try? await Task.sleep(for: .seconds(pause))
            brukt += pause
            await lastMote(moteId)
            let venter = (dokumenter[moteId] ?? []).contains { $0.status == "ny" || $0.status == "behandles" }
            if !venter { break }
        }
    }

    /// `tekst`: ferdig avlest tekst (fra skanning på telefonen), så serveren slipper å lese den av selv.
    func lastOpp(fil: URL, moteId: String?, sakId: String? = nil, rolle: String = "sakspapir", tekst: String? = nil) async throws {
        // Lesing og krymping skjer utenfor hovedtråden, så appen ikke henger ved store PDF-er og bilder (gk-mote-2-05)
        let (data, navn, mime) = try await Task.detached(priority: .userInitiated) { () throws -> (Data, String, String) in
            let tilgang = fil.startAccessingSecurityScopedResource()
            defer { if tilgang { fil.stopAccessingSecurityScopedResource() } }
            var data = try Data(contentsOf: fil)
            var navn = fil.lastPathComponent
            var mime = UTType(filenameExtension: fil.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            // Bilder krympes på enheten før opplasting (Tor 14.12.2026, ctx dok-komprimering): høyst 1600 px, JPEG
            if UTType(filenameExtension: fil.pathExtension)?.conforms(to: .image) == true, let liten = Komprimering.bilde(data), liten.count < data.count {
                data = liten
                navn = fil.deletingPathExtension().lastPathComponent + ".jpg"
                mime = "image/jpeg"
            }
            return (data, navn, mime)
        }.value
        let trygt = navn.replacingOccurrences(of: "[^A-Za-z0-9._ -]", with: "_", options: .regularExpression)
        let sti = "\(Calendar.current.component(.year, from: .now))/\(UUID().uuidString.lowercased())/\(trygt)"
        // appendingPathComponent i API.raw koder stien selv – ikke kod den to ganger.
        _ = try await api.raw("storage/v1/object/mote/\(sti)", body: data, contentType: mime, timeout: 300)
        let id = UUID().uuidString.lowercased()
        var rad: [String: Any] = ["id": id, "filnavn": navn, "mime": mime, "sti": sti, "storrelse": data.count,
                                  "rolle": rolle, "status": "ny", "mottatt": Dato.skriv(.now)]
        if let moteId { rad["mote_id"] = moteId }
        if let sakId { rad["sak_id"] = sakId }
        if let tekst, !tekst.isEmpty { rad["tekst_md"] = tekst }
        try await api.insert("mote_dokumenter", rad)
        Varsler.shared.merkSett([id])   // ikke varsel «Nytt sakspapir» for det Tor la inn selv (gk-mote-2-02)
        // Det du legger inn selv (skannet, delt eller valgt fil) leses inn med en gang med API-et (Tor 2.12.2026).
        // Dokumenter fra e-post o.l. går fortsatt i køen og leses av de daglige kjøringene.
        var t: [String: Any] = ["dokument_id": id, "api": true]
        if let moteId { t["mote_id"] = moteId }
        // Dokumentet er lagret; feiler bare innlesingen, tar de daglige kjøringene den. Før ga det «fikk ikke lastet
        // opp – legg det til på nytt», og da ble det to dokumenter.
        _ = try? await api.raw("functions/v1/mote/tolk", body: try JSONSerialization.data(withJSONObject: t))
    }

    /// Henter originalen til en lokal fil (for Kvikkvisning), eller gir lenken til e-posten/Drive.
    func apne(_ d: Dokument) async throws -> URL? {
        if let sti = d.sti {
            let fil = try await apneFil(sti: sti, filnavn: d.filnavn, mappe: d.id)
            // En markering som ikke kom fram sist (nettet falt ut, appen ble lukket), sendes nå
            if utenNett == nil, Filmerke.les(fil).usendt { MarkeringLager.sendUsendt(fil: fil, dok: d, store: self) }
            return fil
        }
        // Bare vanlige nettlenker – ikke andre skjema fra e-post o.l. (gk-mote-2-04)
        return d.kilde.flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme?.lowercased() ?? "") ? $0 : nil }
    }

    /// Filnavn og mappe fra serveren (også fra e-post) blir aldri en sti ut av mappa: «/», «\\» og «..» tas bort (gk-mote-2-04)
    nonisolated static func trygtFilnavn(_ navn: String) -> String {
        var n = navn.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "\\", with: "_")
        while n.contains("..") { n = n.replacingOccurrences(of: "..", with: ".") }
        n = n.trimmingCharacters(in: CharacterSet(charactersIn: ". ").union(.whitespacesAndNewlines))
        return n.isEmpty ? "dokument" : n
    }

    /// Henter en fil fra bøtta mote og lagrer den varig (ikke i tmp), så originalen kan åpnes uten nett senere.
    /// Felles for dokumentene i møtene og originalene i Politikk.
    /// Er fila lastet ned før, spørres serveren om den er endret siden: en markering gjort på den andre enheten viste seg
    /// ellers aldri, og neste markering her la den gamle fila over den (kontroll 2026-12-22-slutt-apper-5).
    /// `sjekk: false`: bare sørg for at fila finnes (nedlastingen i bakgrunnen).
    func apneFil(sti: String, filnavn: String, mappe: String, sjekk: Bool = true) async throws -> URL {
        let dir = Self.filmappe.appendingPathComponent(Self.trygtFilnavn(mappe), isDirectory: true)
        let fil = dir.appendingPathComponent(Self.trygtFilnavn(filnavn))
        if FileManager.default.fileExists(atPath: fil.path) {
            let m = Filmerke.les(fil)
            // Uten nett, eller med en markering som ikke er sendt: fila her gjelder
            guard sjekk, !m.usendt, let info = await filinfo(sti), let ny = info.merke else { return fil }
            if m.kopi == nil {
                if m.versjon == ny { return fil }
                if m.versjon == nil, info.size != nil, info.size == Self.storrelse(fil) {   // lastet ned før versjonen ble husket
                    if Filmerke.les(fil) == m { Filmerke(versjon: ny).skriv(fil) }
                    return fil
                }
            }
            guard let data = try? await hentFil(sti, info: info), Filmerke.les(fil) == m else { return fil }   // markert her imens
            // Eldre utgaver husket ikke om en markering var sendt: fila som lå her, spares i samme mappe
            if m.versjon == nil {
                let spart = dir.appendingPathComponent("spart-" + fil.lastPathComponent)
                if !FileManager.default.fileExists(atPath: spart.path) { try? FileManager.default.copyItem(at: fil, to: spart) }
            }
            try data.write(to: fil, options: .atomic)
            Filmerke(versjon: ny).skriv(fil)
            return fil
        }
        let info = await filinfo(sti)
        let data = try await hentFil(sti, info: info)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: fil, options: .atomic)
        Filmerke(versjon: info?.size == data.count ? info?.merke : nil).skriv(fil)
        return fil
    }

    /// Fila fra dokumentlageret. Versjonen er med i adressen, så ikke en gammel kopi på veien svarer.
    private func hentFil(_ sti: String, info: Filinfo?) async throws -> Data {
        try await api.raw("storage/v1/object/mote/\(sti)", method: "GET", timeout: 300,
                          query: info?.merke.map { [URLQueryItem(name: "cacheNonce", value: $0)] } ?? [])
    }

    struct Filinfo: Decodable { var version: String?; var etag: String?; var size: Int?; var merke: String? { version ?? etag } }
    /// Versjonen av fila i dokumentlageret. nil uten nett eller når serveren ikke svarer på fem sekunder.
    func filinfo(_ sti: String) async -> Filinfo? {
        guard let d = try? await api.raw("storage/v1/object/info/mote/\(sti)", method: "GET", timeout: 5) else { return nil }
        return try? JSONDecoder().decode(Filinfo.self, from: d)
    }
    private static func storrelse(_ fil: URL) -> Int? {
        (try? FileManager.default.attributesOfItem(atPath: fil.path))?[.size] as? Int
    }

    func slett(_ d: Dokument) {
        guard let mid = d.mote_id else { return }
        let for_ = dokumenter[mid] ?? []
        dokumenter[mid]?.removeAll { $0.id == d.id }
        var angret = false
        angre = Angre(tekst: "Dokumentet er slettet") { [weak self] in
            angret = true
            self?.leggTilbake(d, i: mid, for_: for_)
        }
        Task {
            try? await Task.sleep(for: .seconds(6))
            guard !angret else { return }
            // Gikk ikke slettingen gjennom, kommer dokumentet tilbake med en gang og feilen vises i møtelista –
            // før dukket det bare opp igjen senere uten et ord (funksjonsgjennomgang 12.12.2026)
            do {
                try await api.delete("mote_dokumenter", id: d.id)
                // Hentet møtet seg på nytt i angrefristen, kom raden tilbake fra serveren: ta den bort igjen
                dokumenter[mid]?.removeAll { $0.id == d.id }
            }
            catch {
                leggTilbake(d, i: mid, for_: for_)
                feil = "Dokumentet ble ikke slettet: \(Feiltekst.norsk(error))"
            }
        }
    }

    /// Legger bare dette dokumentet tilbake på sin gamle plass – resten av lista beholdes som den er nå
    /// (feiljakt 2026-12-13-mote-dok-slett: før ble hele den gamle lista satt tilbake, også over endringer gjort i mellomtiden)
    private func leggTilbake(_ d: Dokument, i mid: String, for_: [Dokument]) {
        var liste = dokumenter[mid] ?? []
        guard !liste.contains(where: { $0.id == d.id }) else { return }
        let plass = for_.firstIndex { $0.id == d.id }
        let etter = plass.flatMap { p in for_[..<p].last { x in liste.contains { $0.id == x.id } } }
        if let etter, let j = liste.firstIndex(where: { $0.id == etter.id }) { liste.insert(d, at: j + 1) }
        else { liste.insert(d, at: 0) }
        dokumenter[mid] = liste
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T { try json.decode(T.self, from: data) }
}
