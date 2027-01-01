import Felles
import Foundation
import Network
import Observation

struct Visningsfeil: Equatable, Sendable {
    var tjeneste: String, kode: String, tekst: String
    var kanProves: Bool
}

/// Hele appen bak skjermene: kontakten med PC-en, modellene, samtalene og det som venter. Skjermene leser feltene og kaller
/// funksjonene, og vet ikke noe om nett eller filer.
///   Motor.swift            kontakt, modeller og feil
///   Motor+Samtaler.swift   samtaler, utkast, synk og søk
///   Motor+Svar.swift       sende, svare, stoppe og lyd
///   Motor+Varsel.swift     det han skal få varsel om
@MainActor @Observable
final class Motor {
    enum Kontakt: Equatable { case ikkeKoblet, kobler, koblet, borte(Borte) }
    enum Vekking: Equatable { case ingen, vekker(Date), vaaknetIkke }
    struct Tider: Sendable {
        /// Sekunder før nytt forsøk på kontakt. Den siste gjentas.
        var pauser = [0.8, 1.5, 3, 5, 10, 20]
        var stillhet = 45.0
        var tegning = 0.06
        var ventendeMaks = 900.0
        var vekk = 180.0
        var nettvakt = true
    }

    // Kontakt og modeller
    var kontakt = Kontakt.kobler
    var tilstand: Tilstand?
    private(set) var adresse: URL?
    /// Appens egen feil. Skjermene viser `feil`, som også har den fra tjenesten.
    var lokalFeil: Visningsfeil?
    private(set) var vekking = Vekking.ingen
    /// Tilkoblingen (Sunshine, Parsec) han har lukket varselet om
    var stromLukket: String?

    // Samtaler
    var liste: [Samtalehode] = []
    var apen: Samtale?
    /// Det som står i skrivefeltet. Lagres mens det skrives.
    var utkast = Utkast() { didSet { if utkast != oldValue { utkastEndret() } } }
    /// Samtalen som får svar nå
    /// Samtalene det skrives svar i akkurat nå. Flere kan gå samtidig, ett om gangen i hver.
    var kjorende: [String: Kjorende] = [:]
    struct Kjorende { var jobb: Task<Void, Never>?; var svarId: String? }
    func svarer(_ id: String?) -> Bool { id.map { kjorende[$0] != nil } ?? false }
    var svarerNoen: Bool { !kjorende.isEmpty }
    // Køen (Motor+Ko.swift) og ryddingen (Motor+Rydd.swift)
    var ko: [String: [Koet]] = [:]
    /// Samtalene som ryddes nå. De står også i `kjorende`, så meldinger legger seg i kø
    var rydder: Set<String> = []
    /// Køen til en samtale som nettopp ble slettet, til angre
    @ObservationIgnored var koSlettet: [String: [Koet]] = [:]
    /// «Send nå» stoppet svaret i disse
    @ObservationIgnored var koTvang: Set<String> = []
    /// Samtalen der den siste meldingen kom fra køen av seg selv
    @ObservationIgnored var fraKoen: String?
    /// Tor har bedt PC-en starte tjenesten på nytt. nil når den svarer igjen
    var omstart: Date?
    /// Øker når et svar er ferdig, til animasjonen
    var ferdige = 0
    var valg = Skjermvalg() { didSet { if valg != oldValue { lager.lagre(valg, som: "valg") } } }

    // Modellene som er huket av (Utvalg.swift)
    var huk = Huk()
    var proevet: (utvalg: Utvalg, svar: Proev)?
    var proevfeil: Motorfeil?
    var radplass: [String: Proev] = [:]
    var senderUtvalg = false
    var gammelTjeneste = false
    /// Siden Modeller er framme
    @ObservationIgnored var serModeller = false { didSet { if serModeller, !oldValue { radsjekk = nil; sjekkUtvalg() } } }
    @ObservationIgnored var proevd: (utvalg: Utvalg, minnet: String)?
    @ObservationIgnored var radsjekk: (utvalg: Utvalg, minnet: String, tid: Date)?
    @ObservationIgnored var sjekkerRader = false
    @ObservationIgnored var proevnr = 0
    @ObservationIgnored var proevTatt = 0

    // Inkognito (Inkognito.swift). Bare i minnet, aldri i `valg` eller `lager`
    var ink: Inkhode?
    var inkliste: [Inkhode] = []
    var inklagret: [Inkhode] = []
    /// Teksten i inkognito venter på en modell
    var inkVenter = false
    var inkModell: String?
    /// En usensurert han har valgt i velgeren over skrivefeltet: neste melding går til den, i inkognito
    var inkValgt: String?
    /// Nettforespørsler han har svart på, så kortet ikke blir stående til PC-en har tatt dem bort
    var nettBesvart: Set<String> = []
    /// Bilder laget i inkognito. Bare her, aldri på disk.
    @ObservationIgnored var inkbilder: [String: Data] = [:]
    /// Meldingen er på vei inn i en ny inkognito
    @ObservationIgnored var gaarTilInk = false
    var inkLagretAntall = 0
    /// Øker når samtalen som var framme, er slettet
    var inkBorte = 0
    @ObservationIgnored var inkutkast: [String: Utkast] = [:]
    @ObservationIgnored var inkko: Task<Void, Never>?
    /// Utgavenummeret hver inkognitosamtale bygger på, det som sist ble hentet, og det som ikke kom fram
    @ObservationIgnored var inkrev: [String: Int] = [:]
    @ObservationIgnored var inkMerke = ""
    @ObservationIgnored var henterInk = false
    @ObservationIgnored var inkUsendt: Set<String> = []
    @ObservationIgnored var inkslett: Task<Void, Never>?
    /// Sist slettet inkognito-samtale, i minnet her, til angre. Aldri i `Lager`.
    @ObservationIgnored var slettetInk: Task<Samtale?, Never>?

    // Lyd
    var ventelyd: [Ventelyd] = []
    var skriverUtLyd = false
    /// Øker når tale til PC-en er skrevet ut og skal sendes
    var sendTale = 0
    /// Modellene som må lastes ut før lyden kan bli tekst. Tom = ingenting å spørre om
    var lydTrengerBytte: [String] = []

    @ObservationIgnored let lager: Lager
    @ObservationIgnored let tider: Tider
    @ObservationIgnored let nett: URLSession
    @ObservationIgnored let utsatt = UtsattLagring(sekunder: 1)
    @ObservationIgnored private let lagretAdresse: () -> URL?
    /// Vekker PC-en. nil til vekkingen er satt opp
    @ObservationIgnored var vekkekall: (@Sendable () async throws -> Void)?
    /// Kalles når tilstanden, kontakten eller et svar endrer seg (widget og låseskjerm)
    @ObservationIgnored var vedEndring: ((Motor) -> Void)?

    @ObservationIgnored var poster: [String: Lagret] = [:]
    @ObservationIgnored var lokale: [String: Lokalt] = [:]
    @ObservationIgnored var fjerne: [String: Samtalehode] = [:]
    @ObservationIgnored var synker = false
    @ObservationIgnored var synkIgjen = false
    @ObservationIgnored var bytterUtkast = false
    @ObservationIgnored var stoppgrunner: [String: Motorfeil] = [:]
    /// Kalles når et svar eller en kodejobb er ferdig (varsler, Motor+Varsel.swift)
    @ObservationIgnored var vedFerdig: ((Ferdig) -> Void)?
    /// Øker hver gang iOS vekker appen for å se etter. Et brutt svar får da ett nytt forsøk.
    @ObservationIgnored var bakSjekk = 0
    /// Svaret som kan hentes igjen fra PC-en
    @ObservationIgnored var iBakgrunnen = false
    /// «Snakk sammen» er på: svarene skal være korte og muntlige
    @ObservationIgnored var muntlig = false
    @ObservationIgnored private var velger = false
    @ObservationIgnored private var sistValgt: Date?

    @ObservationIgnored private var lokke: Task<Void, Never>?
    @ObservationIgnored private var vekkejobb: Task<Void, Never>?
    @ObservationIgnored private var vakt: NWPathMonitor?
    @ObservationIgnored private var igjen: (() -> Void)?
    @ObservationIgnored private var forsok = 0

    init(lager: Lager = Lager(), nett: URLSession = Tjeneste.nyttNett(), tider: Tider = Tider(), adresse: @escaping () -> URL? = Tilkobling.lagret) {
        self.lager = lager; self.nett = nett; self.tider = tider
        lagretAdresse = adresse
        valg = lager.les("valg") ?? Skjermvalg()
        self.adresse = adresse()
        if self.adresse == nil { kontakt = .ikkeKoblet }
        startSamtaler()
    }

    var tjeneste: Tjeneste? { adresse.map { Tjeneste(grunn: $0, nett: nett, stillhet: tider.stillhet) } }
    var koblet: Bool { kontakt == .koblet }

    // MARK: Kontakt

    /// Appen er framme
    func start() {
        guard lokke == nil else { return }
        adresse = lagretAdresse()
        if tider.nettvakt, vakt == nil {
            let v = NWPathMonitor()
            v.pathUpdateHandler = { [weak self] p in
                let paa = p.status == .satisfied
                Task { @MainActor [weak self] in if paa, let self, !self.koblet { self.nyttForsok() } }
            }
            v.start(queue: .global(qos: .utility))
            vakt = v
        }
        forsok = 0
        lokke = Task { [weak self] in await self?.holdKontakt() }
    }
    /// Appen er lagt bort. Et svar som er i gang, holdes av skallet rundt (Bakgrunnstid).
    func pause() {
        lagreAlt()
        lokke?.cancel(); lokke = nil
        vakt?.cancel(); vakt = nil
    }
    func nyttForsok() {
        guard lokke != nil else { return start() }
        lokke?.cancel(); lokke = nil
        start()
    }
    func kobleTil(_ u: URL?) {
        adresse = u
        tilstand = nil
        kontakt = u == nil ? .ikkeKoblet : .kobler
        nyttForsok()
    }

    private func holdKontakt() async {
        while !Task.isCancelled {
            guard let t = tjeneste else {
                kontakt = .ikkeKoblet
                try? await Task.sleep(for: .seconds(15))
                if Task.isCancelled { return }
                adresse = lagretAdresse()   // kan ha kommet fra den andre enheten
                continue
            }
            do {
                // Et kort spørsmål først: en PC som sover, skal ikke holde oss i 45 sekunder
                let forste = try await t.tilstand()
                if Task.isCancelled { return }
                motta(forste)
                for try await ny in t.hendelser() { motta(ny) }
                if Task.isCancelled { return }
                mistet(.brudd)
            } catch {
                if Task.isCancelled { return }
                mistet(Motorfeil.av(error))
            }
            let p = vekker ? min(3, tider.pauser.last ?? 3) : tider.pauser[min(forsok, tider.pauser.count - 1)]
            forsok += 1
            try? await Task.sleep(for: .seconds(p))
        }
    }

    func kodejobber(_ samtale: String) -> [Kodejobb] { tilstand?.kodejobber.filter { $0.samtale == samtale } ?? [] }
    /// Ny milepæl i en samtale som ligger lukket: blå prikk, som etter et svar
    private func merkJobber(_ jobber: [Kodejobb]) {
        for j in jobber where j.milepaler.count > valg.jobbSett[j.id, default: 0] {
            valg.jobbSett[j.id] = j.milepaler.count
            if j.samtale != valg.samtale, !valg.ulest.contains(j.samtale) { valg.ulest.append(j.samtale) }
        }
    }

    /// Henter tilstanden nå, i tillegg til det PC-en sender av seg selv
    func friskTilstand() async {
        guard koblet, let t = tjeneste, let ny = try? await t.tilstand(), koblet, !Task.isCancelled else { return }
        motta(ny)
    }

    private func motta(_ ny: Tilstand) {
        let varBorte = !koblet
        let samtalerEndret = !varBorte && tilstand?.samtalerStand != ny.samtalerStand
        if tilstand != ny { tilstand = ny }
        if samtalerEndret { Task { await synk() } }
        // Huskes, så appen i bakgrunnen vet om PC-en selv varsler (da gir den ikke et lokalt varsel i tillegg)
        let pcVarsler = ny.varsler?.klar == true
        if UserDefaults.standard.bool(forKey: "pushKlar") != pcVarsler { UserDefaults.standard.set(pcVarsler, forKey: "pushKlar") }
        merkJobber(ny.kodejobber)
        folgJobber(ny.kodejobber)
        if varBorte {
            omstart = nil
            forsok = 0
            kontakt = .koblet
            vekking = .ingen
            gammelTjeneste = false   // tjenesten kan være oppdatert mens vi var borte
            Task { await synk() }
            sjekkInk()
            // Han åpnet appen: finn den beste modellen for en ny samtale. En åpen samtale beholder sin hvis det går.
            velg(nySamtale: valg.samtale == nil)
        }
        sjekkInkStand(ny.inkStand)
        sjekkUtvalg()
        sjekkVentende()
        sjekkLyd()
        vedEndring?(self)
    }
    /// Et kort brudd vises som «kobler til», ikke som at PC-en er borte
    private func mistet(_ f: Motorfeil) {
        let ny: Kontakt = koblet ? .kobler : .borte(f.borte ?? .tjenestenNede)
        if kontakt != ny { kontakt = ny; vedEndring?(self) }
    }

    /// Et kall fikk ikke kontakt. Spør på nytt med en gang, i stedet for å vente på at strømmen av hendelser merker det.
    func sjekkKontakt() {
        guard koblet, lokke != nil else { return }
        kontakt = .kobler
        nyttForsok()
    }

    // MARK: Vekking

    var vekker: Bool { if case .vekker = vekking { true } else { false } }
    /// Bare når det er PC-en som er borte, aldri når det er telefonen som mangler nett eller Tailscale
    var kanVekke: Bool { vekkekall != nil && kontakt == .borte(.pcSvarerIkke) }

    func vekk() {
        guard let vekkekall, !vekker, !koblet else { return }
        vekking = .vekker(Date())
        vekkejobb?.cancel()
        vekkejobb = Task { [weak self, tider] in
            do { try await vekkekall() } catch {
                guard let self, !Task.isCancelled else { return }
                let f = Motorfeil.av(error)
                self.vekking = .vaaknetIkke
                self.vis(f, .vekking) { [weak self] in self?.vekk() }
                return
            }
            self?.nyttForsok()
            try? await Task.sleep(for: .seconds(tider.vekk))
            guard let self, !Task.isCancelled, self.vekker else { return }
            self.vekking = .vaaknetIkke
            self.vedFerdig?(.vekking)
        }
    }

    // MARK: Feil

    var feil: Visningsfeil? {
        lokalFeil ?? tilstand?.feil.map { Visningsfeil(tjeneste: $0.tjeneste, kode: $0.kode, tekst: $0.tekst, kanProves: handling($0) != nil) } ?? stromvarsel
    }
    /// Sunshine eller Parsec er tilkoblet: samme faste linje som Skrivevakt, til han lukker den
    private var stromvarsel: Visningsfeil? {
        guard let s = tilstand?.strom, s.tilkoblet == true, stromLukket != s.siden ?? s.navn else { return nil }
        return Visningsfeil(tjeneste: s.navn, kode: "TILKOBLET", tekst: "\(s.navn) er koblet til PC-en.", kanProves: false)
    }
    func vis(_ f: Motorfeil, _ sted: Feilsted, igjen: (() -> Void)? = nil) {
        if f.borte != nil, !koblet, sted != .vekking { return }   // linja om kontakten sier det alt
        f.logg(sted)
        self.igjen = igjen
        lokalFeil = Visningsfeil(tjeneste: f.tjeneste, kode: f.kode, tekst: f.tekst, kanProves: igjen != nil)
        if f.borte != nil { sjekkKontakt() }
    }
    func provIgjen() {
        if lokalFeil != nil {
            let i = igjen
            lokalFeil = nil; igjen = nil
            i?()
        } else if let f = tilstand?.feil, let h = handling(f) { lukkFeil(); h() }
    }
    func lukkFeil() {
        if lokalFeil != nil { lokalFeil = nil; igjen = nil; return }
        guard tilstand?.feil != nil else { stromLukket = tilstand?.strom.map { $0.siden ?? $0.navn }; return }
        tilstand?.feil = nil
        gjor("feil-lukk", [:], .modeller)
    }
    /// Bare handlingene appen kjenner, og bare med en modell som står i lista
    private func handling(_ f: Tjenestefeil) -> (() -> Void)? {
        if let h = f.handling, h.sti == "/api/last-flere", let u = h.kropp?.utvalg, let t = tilstand {
            let ider = u.modeller.map(\.id) + u.uten
            guard !ider.isEmpty, ider.allSatisfy({ t.modell($0) != nil }) else { return nil }
            return { [weak self] in self?.lastFlere(u) }
        }
        guard let h = f.handling, let id = h.kropp?.id, tilstand?.modell(id) != nil else { return nil }
        switch h.sti {
        case "/api/last": return { [weak self] in self?.lastInn(id, kontekst: h.kropp?.kontekst) }
        case "/api/last-ned": return { [weak self] in self?.lastNed(id) }
        default: return nil
        }
    }

    // MARK: Modeller

    enum Plan: Equatable { case inn, bytt([String]), nei(String) }
    /// Hva «Last inn» vil gjøre med de andre modellene. Tjenesten har regnet det ut.
    func plan(_ m: Modell) -> Plan {
        if m.byttOpptatt { return .nei("Venter til \(navn(m.bytt)) er ferdig med svaret.") }
        if m.passer != .nei { return m.bytt.isEmpty ? .inn : .bytt(m.bytt) }
        let l = tilstand?.lastet ?? []
        let holdt = l.filter(\.holdLastet).map(\.navn)
        if !holdt.isEmpty { return .nei("\(Norsk.liste(holdt)) holdes lastet.") }
        return .nei("Mangler \(Norsk.tall(m.mangler)) GB nå.")
    }
    func navn(_ ider: [String]) -> String { Norsk.liste(ider.map { tilstand?.navn($0) ?? $0 }) }

    var lastetTekst: [LastetModell] { (tilstand?.lastet ?? []).filter { $0.type == .tekst } }
    /// Modellen neste melding går til: den Tor har valgt, ellers den første som er klar
    var mottaker: LastetModell? { mottaker(ink: ink != nil) }
    /// En usensurert modell er aldri mottaker utenfor inkognito. I inkognito går den foran de vanlige.
    func mottaker(ink: Bool) -> LastetModell? {
        // I inkognito kan alle velges, også modellen på MacBooken (Tor 1.1.2027). Av seg selv: usensurert, så PC-en, så Mac-en.
        let l = ink ? lastetTekst.filter { usensurert($0.id) } + lastetTekst.filter { !usensurert($0.id) && !$0.mac } + lastetTekst.filter { !usensurert($0.id) && $0.mac && $0.inkognito } : lastetTekst.filter { !usensurert($0.id) }
        // PC-en (Visning) foran MacBooken, også mens den laster (Tor 1.1.2027)
        let pc = l.filter { !$0.mac }
        return l.first { $0.id == (ink ? inkModell : valg.skrivTil) } ?? pc.first(where: \.erKlar) ?? pc.first ?? l.first(where: \.erKlar) ?? l.first
    }
    /// Bildemodellen når Tor har valgt den, også i inkognito (Tor 1.1.2027). PC-en laster den selv når han spør.
    var bildemodell: Modell? {
        guard let id = ink != nil ? inkModell ?? valg.skrivTil : valg.skrivTil, let m = tilstand?.modell(id), m.type == .bilde, m.status == .nedlastet,
              ink != nil ? m.inkognito : !m.bareInkognito else { return nil }
        return m
    }
    /// Haken på Modeller. Det han velger i inkognito (eller en usensurert) huskes bare i minnet.
    func erValgt(_ id: String) -> Bool { ink != nil ? (inkModell ?? valg.skrivTil) == id : valg.skrivTil == id || (inkModell == id && usensurert(id)) }
    func velgModell(_ id: String, _ paa: Bool) {
        if ink == nil, !usensurert(id) { valg.skrivTil = paa ? id : nil; valg.valgtSelv = valg.skrivTil; inkValgt = nil; return }
        inkModell = paa ? id : nil
        if !paa, valg.skrivTil == id { valg.skrivTil = nil }
    }
    /// Dit neste melding går, slik velgeren over skrivefeltet viser det
    var gaarTil: LastetModell? { tilInkognito ?? mottaker }
    /// Valgt i velgeren over skrivefeltet
    func velgMaal(_ id: String) {
        guard ink == nil, usensurert(id) else { return velgModell(id, true) }
        inkValgt = id; inkModell = id; valg.skrivTil = nil; valg.valgtSelv = nil
    }
    /// En som ikke er lastet, valgt i velgeren: den lastes inn først
    func lastInnMaal(_ id: String) {
        if ink == nil, usensurert(id) { inkValgt = id; valg.skrivTil = nil; valg.valgtSelv = nil }
        lastInn(id)
    }
    /// Bare en usensurert på PC-en: da skal Automatisk ikke finne en annen maskin
    private var kunUsensurert: Bool {
        let pc = lastetTekst.filter { !$0.mac }
        return !pc.isEmpty && pc.allSatisfy { usensurert($0.id) }
    }
    /// Det han selv valgte, står så lenge den er lastet
    private var egetValg: Bool { valg.valgtSelv.map { $0 == valg.skrivTil && tilstand?.lastet($0) != nil } ?? false }
    /// Modellen ser selv, eller bildehjelperen kan lese bildet for den nå. Hjelperen brukes aldri i inkognito.
    func serBilder(_ id: String) -> Bool { serSelv(id) || (ink == nil && !usensurert(id) && tilstand?.bildehjelper?.klar == true) }
    /// Bildene skal være med i meldingen. PC-en husker det som er lest, også når Mac-en er borte.
    private func serSelv(_ id: String) -> Bool {
        if let m = tilstand?.modell(id) { return m.kanSeBilder }
        return tilstand?.lastet(id)?.bilder == true   // modellen på Mac-en står ikke i lista over PC-ens modeller
    }
    func senderBilder(_ id: String) -> Bool { tilstand?.modell(id)?.type != .bilde && (serSelv(id) || (ink == nil && !usensurert(id) && tilstand?.bildehjelper != nil)) }

    func settAutomatisk(_ paa: Bool) {
        valg.automatisk = paa
        sistValgt = nil
        if paa { velg(nySamtale: valg.samtale == nil) }
    }
    /// Bare i automatisk modus: ber PC-en velge modell og maskin ut fra det som er ledig nå (Tor 29.12.2026).
    /// Aldri i inkognito, og aldri mens et svar skrives.
    func velg(tale: Bool = false, nySamtale: Bool) {
        guard valg.automatisk, ink == nil, !gaarTilInk, !egetValg, !kunUsensurert, bildemodell == nil, !svarerNoen, tilstand?.kanVelge == true, let t = tjeneste, !velger else { return }
        if !tale, let s = sistValgt, Date().timeIntervalSince(s) < 20, mottaker != nil { return }
        velger = true; sistValgt = Date()
        struct Behov: Encodable { var tale: Bool; var bilde = false }
        struct Kall: Encodable { var behov: Behov; var nySamtale: Bool }
        struct Svar: Decodable { var modell: String? }
        Task { [weak self] in
            defer { self?.velger = false }
            do {
                let d = try await t.post("velg", Kall(behov: Behov(tale: tale), nySamtale: nySamtale), frist: 30)
                if let id = (try? JSONDecoder().decode(Svar.self, from: d))?.modell, let self, self.bildemodell == nil, !self.usensurert(id), self.tilstand?.modell(id)?.type != .bilde { self.valg.skrivTil = id }
            } catch { Motorfeil.av(error).logg(.modeller) }   // han kan fortsatt velge selv
        }
    }

    func forslag(bilder: Bool) -> [Modell] {
        guard let t = tilstand else { return [] }
        let iInk = ink != nil
        func vekt(_ m: Modell) -> Int { (iInk && !m.bareInkognito ? 4 : 0) + (m.bytt.isEmpty ? 0 : 2) + (m.passer == .ja ? 0 : 1) }
        return t.modeller.filter { (iInk || !$0.bareInkognito) && $0.type == .tekst && $0.status == .nedlastet && t.lastet($0.id) == nil && (!bilder || $0.kanSeBilder) }
            .filter { if case .nei = plan($0) { false } else { true } }
            .enumerated().sorted { (vekt($0.element), $0.offset) < (vekt($1.element), $1.offset) }.map(\.element)
    }

    func lastInn(_ id: String, kontekst: Int? = nil) {
        guard let m = tilstand?.modell(id) else { return }
        var k: [String: JSONVerdi] = ["id": .tekst(id)]
        if let n = kontekst ?? valg.kontekst[id] { k["kontekst"] = .tall(Double(n)) }
        if !m.bytt.isEmpty { k["bytt"] = .liste(m.bytt.map(JSONVerdi.tekst)) }
        if m.type == .tekst { if ink != nil || m.bareInkognito { inkModell = id } else { valg.skrivTil = id; valg.valgtSelv = id; inkValgt = nil } }
        if m.type == .bilde { velgModell(id, true) }
        gjor("last", k, .modeller)
    }
    func lastUt(_ id: String) { gjor("last-ut", ["id": .tekst(id)], .modeller) }
    func hold(_ id: String, _ paa: Bool) { gjor("hold", ["id": .tekst(id), "paa": .bool(paa)], .modeller) }
    func tilpass(_ id: String) { gjor("tilpass", ["id": .tekst(id)], .modeller) }
    func lastNed(_ id: String) { gjor("last-ned", ["id": .tekst(id)], .modeller) }
    func avbrytNedlasting(_ id: String) { gjor("avbryt-nedlasting", ["id": .tekst(id)], .modeller) }
    func slettModell(_ id: String) { gjor("slett-modell", ["id": .tekst(id)], .modeller) }
    func angreSlettModell(_ id: String) { gjor("angre-slett", ["id": .tekst(id)], .modeller) }
    func sett(utlastMin: Int? = nil, tilpass: Bool? = nil, inkognitoTimer: Int? = nil) {
        var k: [String: JSONVerdi] = [:]
        if let utlastMin { k["utlastMin"] = .tall(Double(utlastMin)); tilstand?.innstillinger.utlastMin = utlastMin }
        if let tilpass { k["tilpass"] = .bool(tilpass); tilstand?.innstillinger.tilpass = tilpass }
        if let inkognitoTimer { k["inkognitoTimer"] = .tall(Double(inkognitoTimer)); tilstand?.innstillinger.inkognitoTimer = inkognitoTimer }
        gjor("innstillinger", k, .innstillinger)
    }
    /// Starter Lokal KI på PC-en på nytt. Virker også utenfra, over Tailscale.
    func startPaaNytt() {
        guard let t = tjeneste, koblet, omstart == nil else { return }
        let naa = Date()
        omstart = naa
        Task { [weak self] in
            do { try await t.post("omstart", JSONVerdi.objekt([:])) } catch {
                self?.omstart = nil
                self?.vis(Motorfeil.av(error), .innstillinger) { [weak self] in self?.startPaaNytt() }
                return
            }
            // Den går ned med en gang og er oppe igjen etter noen sekunder. Spør ofte, så han slipper å vente på pausene i holdKontakt.
            for _ in 0..<20 {
                try? await Task.sleep(for: .seconds(3))
                guard let self, self.omstart == naa else { return }
                if !self.koblet { self.nyttForsok() }
            }
            if self?.omstart == naa { self?.omstart = nil }
        }
    }
    /// Lukker programmet vennlig. Å tvinge det går bare på selve PC-en.
    func lukkProgram(_ navn: String) { gjor("lukk-program", ["navn": .tekst(navn)], .program, frist: 30) }
    func aapneProgram(_ navn: String) { gjor("apne-program", ["navn": .tekst(navn)], .program) }

    func gjor(_ sti: String, _ k: [String: JSONVerdi], _ sted: Feilsted, frist: Double = 20) {
        guard let t = tjeneste else { return }
        Task { [weak self] in
            do { try await t.post(sti, JSONVerdi.objekt(k), frist: frist) } catch {
                self?.vis(Motorfeil.av(error), sted) { [weak self] in self?.gjor(sti, k, sted, frist: frist) }
            }
        }
    }
}
