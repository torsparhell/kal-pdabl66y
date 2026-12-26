import Foundation
import Network
#if os(iOS)
import UIKit
import AudioToolbox
#endif
import SwiftMail
import SwiftUI
import Combine
import os
import Felles

/// Felles innboks for alle kontoer. Det skjermene leser fra.
@MainActor
final class MailStore: ObservableObject {
    @Published private(set) var items: [MailItem] = []
    #if DEBUG
    /// Bare til Lesertest i simulatoren
    func settTestposter(_ poster: [MailItem]) { items = poster }
    #endif
    @Published private(set) var isLoading = false
    /// Feil per konto, vises som et banner øverst i innboksen
    @Published private(set) var accountErrors: [UUID: String] = [:]
    /// Antall henteforsøk på rad som har feilet per konto. Korte nettbrudd vises ikke (Tor 30.11).
    private var failureCounts: [UUID: Int] = [:]
    /// Siste feil fra en handling (arkiver, slett, send …)
    /// Alle feilmeldinger som vises, lagres også i app_feil (Tor 8.12.2026)
    /// Vises i feilbanneret øverst (Feilbanner), ikke som popup (designgjennomgang 20.12.2026, regel 13.12).
    @Published var actionError: String? {
        didSet {
            // Hver ny melding starter uten eget «Prøv igjen»; `meldFeil` setter det etterpå
            feilProv = .standard
            feilProvEier = nil
            guard let actionError, actionError != oldValue else { return }
            let (tjeneste, kode) = Self.feilKilde(for: actionError)
            feilTjeneste = tjeneste
            feilKode = kode
            Feillogg.logg("melding", actionError, detaljer: ["tjeneste": tjeneste, "kode": kode])
        }
    }
    /// Hva «Prøv igjen» i feilbanneret skal gjøre for akkurat denne feilen (25.12.2026: før hentet knappen bare
    /// innboksen på nytt, også når det var et vedlegg som feilet)
    enum FeilProv {
        /// Sending: utboksen. Alt annet: hent fra serverne
        case standard
        /// Ingenting å prøve igjen: ingen knapp
        case ingen
        case egen(@MainActor () async -> Void)
    }
    @Published private(set) var feilProv: FeilProv = .standard

    /// Skrivevinduet «Prøv igjen» hører til, når handlingen bare virker så lenge det er åpent
    private var feilProvEier: UUID?

    /// Feil med sitt eget «Prøv igjen» (nil = ingen knapp)
    func meldFeil(_ melding: String, eier: UUID? = nil, provIgjen: (@MainActor () async -> Void)? = nil) {
        actionError = melding
        feilProv = provIgjen.map { .egen($0) } ?? .ingen
        feilProvEier = eier
    }

    /// Skrivevinduet er lukket: meldingen blir stående, men knappen hadde ikke gjort noe
    func glemProv(eier: UUID) {
        guard feilProvEier == eier else { return }
        feilProvEier = nil
        feilProv = .ingen
    }

    var kanProveIgjen: Bool {
        switch feilProv {
        case .egen: return true
        case .ingen: return false
        // Å hente innboksen på nytt hjelper ikke mot et vedlegg
        case .standard: return feilTjeneste != "Vedlegg"
        }
    }

    /// Tjenesten og feilkoden til siste feil, til feilbanneret
    @Published private(set) var feilTjeneste = "Brev"
    @Published private(set) var feilKode = "BREV"
    /// Hvilken postkasse som vises (alle innbokser, ulest, en konto, et filter …)
    @Published var scope: MailboxScope = .all {
        // Ut av Søppelpost: radene som ble merket «Ikke spam» tas ut av lista nå (Tor 7.12.2026)
        didSet { if oldValue == .folder(.junk), scope != .folder(.junk) { ryddIkkeSpamMerket() } }
    }
    /// Vis bare én konto (velges i menyen øverst til venstre). nil = alle innbokser
    @Published var accountFilter: UUID?
    /// E-post i spesialmappene (Kladd, Sendt, Arkiv, Søppelpost), hentet når mappen åpnes
    @Published private(set) var folderItems: [SpecialFolder: [MailItem]] = [:]
    /// Innholdet i kontoenes egne mapper, nøkkel «<konto-id>|<mappenavn>» (forslag 20.12.2026)
    @Published private(set) var egneMappeItems: [String: [MailItem]] = [:]
    @Published private(set) var loadingFolder: SpecialFolder?
    /// Utsatte e-poster: MailItem.id → når den skal tilbake i innboksen (lagres på telefonen)
    @Published private(set) var snoozed: [String: Date] = MailStore.loadSnoozed()

    typealias FetchResult = (UUID, Result<[MailItem], Error>)

    let accounts: AccountStore
    let settings: SettingsStore
    private var services: [UUID: MailService] = [:]
    private var bodies: [String: Message] = [:]
    /// Rekkefølgen e-postene ble lagt i `bodies`, eldste først. Høyst 150 i minnet; resten leses fra disk
    /// (BodyDisk) når de trengs igjen. Før vokste den til iOS kunne avslutte appen (gk-brev-1-10).
    private var bodyRekkefølge: [String] = []
    private func huskBody(_ m: Message, _ id: String) {
        if bodies[id] == nil { bodyRekkefølge.append(id) }
        bodies[id] = m
        if bodyRekkefølge.count > 150 {
            let ut = bodyRekkefølge.prefix(bodyRekkefølge.count - 120)
            for gammel in ut { bodies[gammel] = nil }
            bodyRekkefølge.removeFirst(ut.count)
        }
    }

    private var folderCache: [UUID: [String]] = [:]

    /// Hendelser Brev har funnet i e-post (nøkkel: MailItem.id)
    @Published private(set) var suggestions: [String: EventSuggestion] = [:]
    /// E-post Claude leser for møter akkurat nå – leseren viser «Ser etter møter» øverst (Tor 21.12.2026)
    @Published private(set) var leserForMote: Set<String> = []
    private var scanCache = ScanCache.load()
    private var scanning = false

    init(accounts: AccountStore, settings: SettingsStore) {
        self.accounts = accounts
        self.settings = settings
        Self.aktiv = self
        Unsubscriber.sendMailto = { [weak self] item, url in await self?.avmeldViaEpost(item, url) ?? false }
        let dismissed = Set(scanCache.dismissed)
        suggestions = scanCache.found.filter { !dismissed.contains($0.key) && $0.value.end > Date() }
        // Vis lista slik den var sist med en gang; synk erstatter den når den er ferdig
        // Innboksen og mappene ligger i hver sin fil (yt-brev-05): innboksen leses med en gang, så lista står der
        // når første skjerm vises. På iPhone (som alltid åpner i innboksen) leses og dekodes mappene – Sendt, Arkiv
        // og de andre, ofte mye større enn innboksen – i bakgrunnen rett etterpå. Mac kan åpne rett i en mappe og
        // leser dem derfor med en gang, som før.
        if let innboks = Self.lesInnboksCache() {
            items = innboks
            #if os(iOS)
            mapperLest = false
            Task.detached(priority: .userInitiated) { [weak self] in
                let mapper = MailStore.lesMappeCache() ?? [:]
                await self?.leggInnLagredeMapper(mapper)
            }
            #else
            folderItems = Self.lesMappeCache() ?? [:]
            #endif
        } else if let cached = Self.loadCache() {
            // Fila fra før 0.231 (innboks og mapper samlet)
            items = cached.items
            folderItems = cached.folders
        }
        // Innboks-lista har bare e-post fra innboksen (rydder bort det en feil la der 2.12.2026)
        items.removeAll { $0.folder != "INBOX" }
        // «Arkiver» på e-post som ikke ligger i innboksen (f.eks. Sendt) kan aldri lykkes – ta dem ut av køen
        if pendingActions.contains(where: { $0.kind == .archive && $0.folder != "INBOX" }) {
            pendingActions.removeAll { $0.kind == .archive && $0.folder != "INBOX" }
            PendingAction.saveAll(pendingActions)
        }
        hiddenByRule = ruleRemovals(items)   // ikke vis det en regel skal ta ut, mens lista åpnes
        BodyDisk.prune()
        // Kladdfila leses én gang ved oppstart, ikke to (yt-brev-05)
        let alleKladder = LocalDrafts.all()
        if !outbox.isEmpty || !pendingActions.isEmpty || !utboksAvbrytes.isEmpty || !liveSlettes.isEmpty
            || alleKladder.contains(where: { $0.saveToServer == true }) { startNetworkWatch() }
        #if os(iOS)
        // Ble appen lukket mens et skrivevindu var åpent? Åpne kladden igjen (som Apple Mail).
        // Kladder som var lagt til side (minimert), kommer tilbake som knapp i søylen – de åpnes ikke
        // av seg selv (Tor 13.12.2026: en minimert videresending åpnet seg ved oppstart).
        // Utkast som er lagt til side, tas med uansett alder: de eldre enn ett døgn flyttes til Kladd (leggGamleIKladd).
        // Før ble de over 14 dager liggende på enheten uten at de var å se noe sted
        let lokale = alleKladder.filter {
            $0.saveToServer != true && ($0.minimert == true || $0.updated > Date().addingTimeInterval(-14 * 86400))
        }
            .sorted { $0.updated < $1.updated }
        minimizedDrafts = lokale.filter { $0.minimert == true }.map(\.context)
        if let open = lokale.last(where: { $0.minimert != true }) {
            reopenCompose = open.context
        }
        #endif
        cacheSaver = Publishers.CombineLatest($items, $folderItems)
            .dropFirst()
            .debounce(for: .seconds(5), scheduler: RunLoop.main)
            .sink { [weak self] items, folders in
                // Mappene skrives ikke før de er lest inn – ellers ville en tom liste skrevet over fila
                Self.saveCache(items: items, folders: self?.mapperLest == false ? nil : folders)
            }
        endringsTeller = objectWillChange.sink { [weak self] _ in self?.endringer &+= 1 }
        // Tallene i menyene avhenger også av kontoer, filtre og VIP-lista (yt-brev-15/23)
        ytreTellere = [
            settings.objectWillChange.sink { [weak self] _ in self?.ytreEndringer &+= 1 },
            accounts.objectWillChange.sink { [weak self] _ in self?.ytreEndringer &+= 1 },
            VipDemp.shared.objectWillChange.sink { [weak self] _ in self?.ytreEndringer &+= 1 },
        ]
        PreviewDisk.forvarm()
        Nettilstand.start()
        lagringsfeil = NotificationCenter.default.publisher(for: .brevLagringFeilet)
            .receive(on: RunLoop.main)
            .sink { [weak self] n in if let m = n.object as? String { self?.actionError = m } }
    }
    private var lagringsfeil: AnyCancellable?

    /// Øker ved hver endring i MailStore. Visninger som mellomlagrer tunge utregninger (samtalen på Mac)
    /// bruker den i .task(id:) og regner ut på nytt litt etter siste endring (gj-b14-02)
    private(set) var endringer = 0
    private var endringsTeller: AnyCancellable?
    private var ytreEndringer = 0
    private var ytreTellere: [AnyCancellable] = []

    // MARK: Tall og liste til visningene, regnet ut én gang per endring (yt-brev-15/23)
    // Menyene (☰ og «Innboks ⌄» på iPhone, sidemenyen og Magasin-menyen på Mac) bygges ved hver tegning. Før
    // gikk hver av dem gjennom hele innboksen for hvert tall, hver gang. Nå huskes svaret til noe i MailStore,
    // kontoene, innstillingene eller VIP-lista endres (og høyst 30 s, så utsatt e-post som våkner kommer med).
    private struct TallNøkkel: Hashable {
        let scope: MailboxScope?
        let konto: UUID?
        let slag: Int
    }
    private var tallLager: [TallNøkkel: Int] = [:]
    private var synligLager: [MailItem]?
    private var lagerStempel = (-1, -1, -1)

    private func friskLager() {
        let nå = (endringer, ytreEndringer, Int(Date().timeIntervalSinceReferenceDate / 30))
        if nå != lagerStempel {
            tallLager.removeAll(keepingCapacity: true)
            synligLager = nil
            lagerStempel = nå
        }
    }

    private func husketTall(_ nøkkel: TallNøkkel, _ regn: () -> Int) -> Int {
        friskLager()
        if let tall = tallLager[nøkkel] { return tall }
        let tall = regn()
        tallLager[nøkkel] = tall
        return tall
    }

    /// Som `unreadInbox`, husket til neste endring
    func tallUlesteInnboks(_ konto: UUID?) -> Int {
        husketTall(TallNøkkel(scope: nil, konto: konto, slag: 0)) { unreadInbox(konto) }
    }

    /// Antall (eller antall uleste) i en postkasse for én konto (nil = alle) – som `items(in:konto:)`, husket
    func tall(i scope: MailboxScope, konto: UUID?, bareUleste: Bool) -> Int {
        husketTall(TallNøkkel(scope: scope, konto: konto, slag: bareUleste ? 1 : 2)) {
            let rader = items(in: scope, konto: konto)
            return bareUleste ? rader.filter { !$0.isSeen }.count : rader.count
        }
    }

    /// Antall (eller antall uleste) i en postkasse med kontoen som er valgt nå – som `items(in:)`, husket
    func tallValgt(i scope: MailboxScope, bareUleste: Bool) -> Int {
        husketTall(TallNøkkel(scope: scope, konto: accountFilter, slag: bareUleste ? 3 : 4)) {
            let rader = items(in: scope)
            return bareUleste ? rader.filter { !$0.isSeen }.count : rader.count
        }
    }

    /// Som `visibleItems`, husket til neste endring. Til visninger som leser lista flere ganger per tegning.
    var synligeHusket: [MailItem] {
        friskLager()
        if let liste = synligLager { return liste }
        let liste = visibleItems
        synligLager = liste
        return liste
    }

    // MARK: Hurtigbuffer på disk

    private var cacheSaver: AnyCancellable?

    private struct MailCache: Codable {
        var items: [MailItem]
        var folders: [SpecialFolder: [MailItem]]
    }

    nonisolated private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("brev-epostliste.json")
    }

    nonisolated private static func loadCache() -> MailCache? {
        guard let data = try? Data(contentsOf: cacheURL) else { return nil }
        return try? JSONDecoder().decode(MailCache.self, from: data)
    }

    nonisolated private static var innboksCacheURL: URL {
        cacheURL.deletingLastPathComponent().appendingPathComponent("brev-epostliste-innboks.json")
    }
    nonisolated private static var mappeCacheURL: URL {
        cacheURL.deletingLastPathComponent().appendingPathComponent("brev-epostliste-mapper.json")
    }
    nonisolated private static func lesInnboksCache() -> [MailItem]? {
        guard let data = try? Data(contentsOf: innboksCacheURL) else { return nil }
        return try? JSONDecoder().decode([MailItem].self, from: data)
    }
    nonisolated private static func lesMappeCache() -> [SpecialFolder: [MailItem]]? {
        guard let data = try? Data(contentsOf: mappeCacheURL) else { return nil }
        return try? JSONDecoder().decode([SpecialFolder: [MailItem]].self, from: data)
    }

    /// False bare mens de lagrede mappene leses i bakgrunnen ved oppstart (iPhone)
    private var mapperLest = true

    /// Mappene fra disken er lest: de legges inn der ingenting nyere er hentet i mellomtiden
    private func leggInnLagredeMapper(_ lagret: [SpecialFolder: [MailItem]]) {
        var ny = folderItems
        var endret = false
        for (mappe, liste) in lagret where ny[mappe] == nil {
            ny[mappe] = liste
            endret = true
        }
        mapperLest = true
        if endret { folderItems = ny }
    }

    /// Det som sist ble skrevet. Brev Mac skrev hele lista på nytt ved hver oppdatering (hvert 30. sekund),
    /// også når ingenting var endret: 2–8,6 GB skriving i døgnet (krasjrapport 0.100 og 0.106, 12.12.2026).
    private static var sistLagretInnboks: Data?
    private static var sistLagretMapper: Data?

    /// `folders` nil = mappene er ikke lest inn ennå og skal ikke skrives
    private static func saveCache(items: [MailItem], folders: [SpecialFolder: [MailItem]]?) {
        // Kodes i bakgrunnen (MailItem er Sendable): før ble hele lista kodet på hovedtråden ved hver endring,
        // og lista hakket, særlig på Mac (gk-brev-1-09). Sammenligningen med forrige utgave skjer der også.
        let innboksURL = innboksCacheURL, mappeURL = mappeCacheURL, gammelURL = cacheURL
        lagreCacheOppgave?.cancel()
        lagreCacheOppgave = Task.detached(priority: .utility) {
            guard let innboks = try? JSONEncoder().encode(items), !Task.isCancelled else { return }
            let mapper = folders.flatMap { try? JSONEncoder().encode($0) }
            guard !Task.isCancelled else { return }
            let (skrivInnboks, skrivMapper) = await MainActor.run { () -> (Bool, Bool) in
                let a = innboks != sistLagretInnboks
                let b = mapper != nil && mapper != sistLagretMapper
                if a { sistLagretInnboks = innboks }
                if b { sistLagretMapper = mapper }
                return (a, b)
            }
            let valg: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            if skrivInnboks { try? innboks.write(to: innboksURL, options: valg) }
            if skrivMapper, let mapper { try? mapper.write(to: mappeURL, options: valg) }
            // Den gamle samlede fila trengs ikke når begge de nye finnes
            if FileManager.default.fileExists(atPath: gammelURL.path),
               FileManager.default.fileExists(atPath: innboksURL.path),
               FileManager.default.fileExists(atPath: mappeURL.path) {
                try? FileManager.default.removeItem(at: gammelURL)
            }
        }
    }
    private static var lagreCacheOppgave: Task<Void, Never>?

    var visibleItems: [MailItem] { items(in: scope) }

    func items(in scope: MailboxScope) -> [MailItem] {
        let active = Set(accounts.active.map(\.id))
        // Det en regel tar ut av innboksen, vises aldri – heller ikke mens serveren jobber (Tor 2.12.2026)
        let skjult = hiddenByRule.union(skjultSendOgArkiver)
        let liste = unfiltered(in: scope).filter { item in
            active.contains(item.accountID) && (accountFilter == nil || item.accountID == accountFilter)
                && !skjult.contains(item.id)
        }
        return scope == .folder(.junk) ? utenKopier(liste) : liste
    }

    /// Det som ligger i en postkasse for én konto (nil = alle), uansett hvilken konto som er valgt nå.
    /// Brukes til tallene i ☰-menyen.
    func items(in scope: MailboxScope, konto: UUID?) -> [MailItem] {
        let active = Set(accounts.active.map(\.id))
        let skjult = hiddenByRule.union(skjultSendOgArkiver)
        let liste = unfiltered(in: scope).filter { item in
            active.contains(item.accountID) && (konto == nil || item.accountID == konto)
                && !skjult.contains(item.id)
        }
        return scope == .folder(.junk) ? utenKopier(liste) : liste
    }

    /// Søppelpost (Tor 7.12.2026): tor@sparhell.no videresender til torsparhell-Gmail, så mye spam ligger
    /// i begge kontoene. Samme e-post (samme Message-ID) vises som én rad – Gmail-kopien foretrekkes.
    /// «Ikke spam» flytter fortsatt alle kopiene.
    private func utenKopier(_ liste: [MailItem]) -> [MailItem] {
        let skjulte = Set(accounts.active.filter(\.inboxHidden).map(\.id))
        var valgt: [String: Int] = [:]
        var ut: [MailItem] = []
        for item in liste {
            guard let mid = item.info.messageId?.description, !mid.isEmpty else { ut.append(item); continue }
            if let i = valgt[mid] {
                // Bytt til denne kopien hvis den forrige lå i en skjult konto (sparhell) og denne ikke gjør det
                if skjulte.contains(ut[i].accountID) && !skjulte.contains(item.accountID) { ut[i] = item }
                continue
            }
            valgt[mid] = ut.count
            ut.append(item)
        }
        return ut
    }

    private func unfiltered(in scope: MailboxScope) -> [MailItem] {
        let now = Date()
        let awake = items.filter { (snoozed[$0.id] ?? .distantPast) <= now }
        switch scope {
        case .all: return awake
        case .unread: return awake.filter { !$0.isSeen }
        case .vip: return awake.filter { VipDemp.shared.erVip($0) }
        case .flagged:
            // Festet utenfor innboksen (arkivert e-post o.l.) vises også her (Tor 17.12.2026)
            let iInnboks = items.filter(\.isFlagged)
            let ider = Set(iInnboks.map(\.id))
            return (iInnboks + festetUtenforInnboks.filter { $0.isFlagged && !ider.contains($0.id) })
                .sorted { $0.date > $1.date }
        case .snoozed:
            return items.filter { (snoozed[$0.id] ?? .distantPast) > now }
                .sorted { (snoozed[$0.id] ?? now) < (snoozed[$1.id] ?? now) }
        case .account(let id): return awake.filter { $0.accountID == id }
        case .filter(let id):
            guard let f = settings.filter(id) else { return [] }
            return awake.filter { f.includes($0) }
        case .folder(let folder): return folderItems[folder] ?? []
        case .egenMappe(let konto, let navn): return egneMappeItems["\(konto.uuidString)|\(navn)"] ?? []
        }
    }

    /// Uleste i innboksen til én konto (for menyen øverst til venstre)
    func unreadInbox(_ accountID: UUID?) -> Int {
        let now = Date()
        let active = Set(accounts.active.map(\.id))
        return items.filter {
            !$0.isSeen && active.contains($0.accountID) && (accountID == nil || $0.accountID == accountID)
                && (snoozed[$0.id] ?? .distantPast) <= now
        }.count
    }

    func unreadCount(in scope: MailboxScope) -> Int {
        items(in: scope).filter { !$0.isSeen }.count
    }

    /// Kontoen nye e-poster skal sendes fra. Standard er alltid kasserer-kontoen (Tor 16.12.2026: «standard avsender
    /// må alltid være kasserer») – også når en annen postkasse er åpen. Svar sendes fortsatt fra kontoen e-posten kom til.
    var defaultAccountID: UUID? {
        if let kasserer = accounts.active.first(where: { $0.email.lowercased().hasPrefix("kasserer@") }) {
            return accounts.sendingAccount(for: kasserer.id)?.id ?? kasserer.id
        }
        if case .account(let id) = scope { return id }
        if case .filter(let fid) = scope, let id = settings.filter(fid)?.accountID { return id }
        if let accountFilter { return accountFilter }
        return accounts.active.first?.id
    }

    /// E-posten som kommer etter denne i lista som vises (brukes av «gå til neste»)
    func neighbor(after item: MailItem) -> MailItem? {
        let list = visibleItems
        guard let i = list.firstIndex(where: { $0.id == item.id }) else { return nil }
        if i + 1 < list.count { return list[i + 1] }
        return i > 0 ? list[i - 1] : nil
    }

    func item(_ id: String) -> MailItem? {
        // Delt opp i trinn, ellers rekker ikke kompilatoren å regne ut uttrykket
        if let m = items.first(where: { $0.id == id }) { return m }
        for liste in folderItems.values { if let m = liste.first(where: { $0.id == id }) { return m } }
        for liste in egneMappeItems.values { if let m = liste.first(where: { $0.id == id }) { return m } }
        if let m = searchResults.first(where: { $0.id == id }) { return m }
        return festetUtenforInnboks.first(where: { $0.id == id })
    }

    // MARK: Søk

    /// Treffene for søket som vises nå (lokale treff først, så serverens)
    @Published private(set) var searchResults: [MailItem] = []
    @Published private(set) var isSearching = false
    @Published private(set) var searchedText = ""
    /// Hva som ikke svarte, til linja ved antallet (S8 og S23)
    @Published private(set) var søkestatus = Søkestatus()
    /// Det finnes eldre treff enn dem som vises. De hentes når Tor nærmer seg bunnen (`hentFlere`)
    @Published private(set) var flereTreff = false
    @Published private(set) var henterFlere = false
    /// Teksten rundt treffet, eller «I vedlegg: …», per e-post (V4). Mangler den, vises forhåndsvisningen som vanlig
    @Published private(set) var søkeutdrag: [String: String] = [:]
    private var searchKey = ""

    private var indeks: Epostindeks { .delt }
    /// Egne tilkoblinger til søket, så det aldri står i kø bak en nedlasting på innboksens tilkobling (Tor 22.12.2026)
    private var søkTjenester: [UUID: MailService] = [:]
    private var gmailSøk: [UUID: (konto: Account, søk: GmailSok)] = [:]
    /// Det søket som går nå. Et nytt søk stopper oppslaget i indeksen midt i
    private var søkAvbrudd = Epostindeks.Avbrudd()
    private var oppdrag: Søkeoppdrag?
    private var søkNr = 0
    /// Søk-tasten starter det samme søket en gang til mens det første går: da gjelder bare det siste
    private func erGjeldende(_ o: Søkeoppdrag) -> Bool { oppdrag?.nr == o.nr && searchKey == o.key }
    private var stand = Søkestand()

    /// Alt som bestemmer hva som hører med i treffene for søket som vises
    private struct Søkeoppdrag: Sendable {
        var nr: Int
        var key: String
        var spørring: MailSearchQuery
        var filter: Epostindeks.Filter?
        var egneNavn: [String: [String]]
        var hvor: Søkested
        var konti: [Account]
        var kontoer: Søketreff.Kontoer
        /// Fra innboksen: ikke det som bare ligger i Sendt eller Kladd
        var bareMottatt: Bool
        var bareUlest: Bool
        var bareFestet: Bool
        var iVedlegg: Bool
        /// Servere som også finner deler av ord
        var delstreng: Set<UUID>

        /// Mappeområdet først, så ordene og vedleggene. De usikre avgjøres etterpå, så de sikre ikke venter
        func velg(_ funnet: [MailItem], sammen: [MailItem]) async -> (treff: [MailItem], usikre: [MailItem]) {
            let f = await mottatte(funnet, sammen: sammen)
            let (sikre, usikre) = await Søkeutvalg.riktige(f, spørring, iVedlegg: iVedlegg, delstreng: delstreng, indeks: .delt)
            return (sikre, usikre)
        }
        func mottatte(_ funnet: [MailItem], sammen: [MailItem] = []) async -> [MailItem] {
            guard bareMottatt else { return funnet }
            return await Søkeutvalg.mottatt(funnet, sammen: sammen) { await Epostindeks.delt.poster(messageIDer: $0, kontoer: $1) }
        }
        /// «-ord» når teksten ikke er i indeksen ennå: e-posten kan ha ordet. Den vises først når serveren har svart, eller med en
        /// gang når det ikke er nett å spørre med (kontroll 23.12.2026)
        func utenUavklarte(_ funnet: [MailItem]) async -> [MailItem] {
            guard !spørring.utenOrd.isEmpty, !funnet.isEmpty else { return funnet }
            let u = await Epostindeks.delt.medUtelatte(spørring, funnet), nett = !Nettilstand.uten
            return funnet.filter { !u.har.contains($0.id) && !(nett && u.ukjent.contains($0.id)) }
        }
        func riktigSted(_ funnet: [MailItem]) -> [MailItem] {
            hvor == .innboksOgArkiv ? funnet.filter { $0.folder == "INBOX" || MailStore.isArchived($0) } : funnet
        }
    }

    /// Hvor langt søket er kommet, så resten kan hentes i sider (S9)
    private struct Søkestand: Sendable {
        /// Funnet, men eldre enn det som vises
        var skjulte: [MailItem] = []
        /// Indeksen har flere etter denne. Ingenting eldre vises før siden er hentet, så rader aldri skyves inn over dem Tor ser på
        var neste: Epostindeks.Merke?
        var tak = MailStore.searchLimit
        /// Treff serverne har, som ikke er hentet
        var rest: [Serverrest] = []
        var kilder: [Kildeside] = []
        /// Det Visning sier om treffene (Message-ID → utdrag og vedlegg)
        var ekstern: [String: EksterntTreff] = [:]
        /// Nøklene en kilde har svart med i denne runden
        var bekreftet = Set<String>()
    }
    struct Serverrest: Sendable {
        var konto: UUID
        var mappe: String
        var rolle: String?
        var uider: [UInt32]
    }
    private struct Kildeside: Sendable { var nr: Int; var etter: String }

    /// Svaret fra én av kildene
    private struct Kildesvar: Sendable {
        var treff: [MailItem] = []
        var usikre: [MailItem] = []
        var mangler: [EksterntTreff] = []
        var ekstern: [EksterntTreff] = []
        var rest: [Serverrest] = []
        var neste: Kildeside?
        /// Kontoer og kilder som ikke svarte
        var feilet: Set<UUID> = []
        var kildeUten: String?
    }
    /// Slettet av Tor: vises ikke igjen selv om serveren rekker å svare med e-posten før den er flyttet
    private var slettetFraSøk = Set<String>()

    /// Nettopp arkivert, flyttet eller slettet (i køen eller utført): ligger ikke lenger der indeksen sier til den er oppdatert.
    /// Uten dette sto en arkivert e-post i søket som om den lå i innboksen. Kopien i arkivet vises som vanlig.
    private var borteFraMappa: Set<String> { Set(pendingActions.map(\.itemID)).union(fjernetLokalt.keys) }

    private func søkeTjeneste(for konto: Account) -> MailService {
        if let t = søkTjenester[konto.id], t.account == konto { return t }
        if let gammel = søkTjenester[konto.id] { Task { await gammel.disconnect() } }
        let ny = MailService(account: konto)
        søkTjenester[konto.id] = ny
        return ny
    }

    private func gmailTjeneste(for konto: Account) -> GmailSok? {
        guard konto.kind == .gmail, konto.usesGoogleLogin else { return nil }
        if let g = gmailSøk[konto.id], g.konto == konto { return g.søk }
        if let gammel = gmailSøk[konto.id]?.søk { Task { await gammel.kobleFra() } }
        let id = konto.id
        let ny = GmailSok(epost: konto.email, vert: konto.imapHost, port: konto.imapPort) {
            try await GoogleAuth.shared.accessToken(for: id)
        }
        gmailSøk[konto.id] = (konto, ny)
        return ny
    }

    /// Tor har trykket i søkefeltet: koble til nå, så verken første søk eller første e-post må vente på innloggingen (S12)
    func forberedSøk() {
        let varmLes = Date().timeIntervalSince(sistVarmet) > 60 && !Nettilstand.uten
        if varmLes { sistVarmet = Date() }
        for konto in accounts.active where accountFilter == nil || konto.id == accountFilter {
            if let g = gmailTjeneste(for: konto) { Task { await g.varm() } }
            else if varmLes { let t = søkeTjeneste(for: konto); Task { await t.varm() } }
            if varmLes, let t = service(konto.id) { Task { await t.varm() } }
        }
        Task { await VisningSok.delt.varm() }
        Task { await updateSearchIndex() }
        Task { await oppdaterForslagsfolk() }
    }

    private var sistVarmet = Date.distantPast

    private var søkekontoer: Søketreff.Kontoer {
        Søketreff.Kontoer(skjulte: Set(accounts.active.filter(\.inboxHidden).map(\.id)),
                          adresser: Dictionary(accounts.active.map { ($0.id, $0.email) }, uniquingKeysWith: { a, _ in a }))
    }

    /// Søker på enheten med en gang (søkeindeksen og det som er lastet), og på serverne samtidig i bakgrunnen.
    /// `scope: .current` søker bare i mappen du står i, som i Spark. Treffene fylles på uten å flytte på det som står der,
    /// og samme e-post vises aldri to ganger (Søketreff.slåSammen).
    func search(_ text: String, scope: SearchScope, force: Bool = false) async {
        let egne = scope == .current && (self.scope == .folder(.sent) || self.scope == .folder(.drafts))
        let query = egne ? MailSearchQuery(text).tilMottaker : MailSearchQuery(text)
        // Samme søk som sist (f.eks. tilbake fra en e-post): behold lista, ikke søk på nytt
        let iVedlegg = settings.sokIVedlegg
        let key = "\(text)|\(scope.rawValue)|\(self.scope)|\(accountFilter?.uuidString ?? "alle")|\(iVedlegg)"
        // Fra innboksen: innboks og arkiv, men ikke det som bare ligger i Sendt eller Kladd. Hos Gmail er arkivet «Alle
        // e-poster», som har med begge deler (Tor 23.12.2026). «Alle mapper» og Sendt gir fortsatt sendte
        let bareMottatt = scope == .current && Self.erInnboks(self.scope)
        if !force, key == searchKey, searchedText == text { return }
        let harSammeStart = !searchedText.isEmpty && text.hasPrefix(searchedText)
        searchKey = key
        searchedText = text
        søkAvbrudd.sett()
        let avbrudd = Epostindeks.Avbrudd()
        søkAvbrudd = avbrudd
        utdragKø = []
        utdragSett = []
        if !harSammeStart { søkeutdrag = [:] }
        if søkestatus != Søkestatus() { søkestatus = Søkestatus() }
        stand = Søkestand()
        flereTreff = false
        guard !query.isEmpty else {
            oppdrag = nil
            searchResults = []
            isSearching = false
            return
        }
        isSearching = true

        // Står du i én konto eller en egen mappe, søkes det bare der (kontroll 22.12.2026)
        var wanted = accounts.active.filter { accountFilter == nil || $0.id == accountFilter }
        var hvor: Søkested = scope == .all ? .alt : .innboksOgArkiv
        if scope == .current {
            switch self.scope {
            case .account(let id): wanted = accounts.active.filter { $0.id == id }
            case .egenMappe(let id, let navn): wanted = accounts.active.filter { $0.id == id }; hvor = .mappe(navn)
            case .folder(let f): hvor = .spesial(f)
            default: break
            }
        }
        søkNr += 1
        let o = Søkeoppdrag(nr: søkNr, key: key, spørring: query, filter: indeksfilter(scope), egneNavn: query.egneNavn, hvor: hvor, konti: wanted,
                            kontoer: søkekontoer, bareMottatt: bareMottatt, bareUlest: scope == .current && self.scope == .unread,
                            bareFestet: scope == .current && self.scope == .flagged, iVedlegg: iVedlegg,
                            delstreng: Set(wanted.filter { $0.kind != .gmail }.map(\.id)))
        oppdrag = o
        defer { if erGjeldende(o) { isSearching = false } }

        // 1. Med en gang, også uten nett: det som er lastet, søkeindeksen og svaret fra sist på samme søk
        let lastet: [MailItem] = scope == .current
            ? items(in: self.scope)
            // Søppelpost og Papirkurv er ikke med i «Alle mapper», heller ikke når de tilfeldigvis er lastet (V5)
            : items + folderItems.filter { $0.key != .junk && $0.key != .trash }.values.flatMap { $0 } + egneMappeItems.values.flatMap { $0 }
        // Eldre svar enn fem minutter brukes ikke: e-posten kan være slettet eller flyttet fra en annen enhet (S18)
        let cached = searchCache[key].flatMap { Date().timeIntervalSince($0.date) < 5 * 60 ? $0 : nil }
        let start = Date()
        async let fraIndeks: Epostindeks.Side = {
            guard let filter = o.filter else { return Epostindeks.Side() }
            return await Epostindeks.delt.side(query, i: filter, egneNavn: o.egneNavn, høyst: Self.searchLimit, avbrudd: avbrudd)
        }()
        // Gjennomgangen skjer utenfor hovedtråden, så tastaturet aldri henger mens du skriver (Tor 3.12.2026)
        async let fraLastet = Task.detached(priority: .userInitiated) { () -> [MailItem] in
            lastet.filter { !avbrudd.erSatt && query.matches($0) }
        }.value
        let (a, side) = await (fraLastet, fraIndeks)
        // Et nyere søk har tatt over: dette svaret er halvt, og det nye fyller lista
        guard erGjeldende(o) else { return }
        if Task.isCancelled {
            searchKey = ""   // samme søk igjen skal kjøres helt
            isSearching = false
            return
        }
        let skjult = slettetFraSøk, borte = borteFraMappa
        let lokalt = await Task.detached(priority: .userInitiated) {
            // Det som er lastet først: der er lest og festet ferskest
            let nye = (a + side.treff + (cached?.alle ?? [])).filter { !skjult.contains(Søketreff.nøkkel($0)) && !borte.contains($0.id) }
            return Søketreff.slåSammen(vist: [], nye: await o.mottatte(await o.utenUavklarte(nye)), kontoer: o.kontoer)
        }.value
        guard erGjeldende(o) else { return }
        stand.neste = side.neste
        stand.bekreftet = Set((a + side.treff).map(Søketreff.nøkkel))
        vis(lokalt, tving: true)
        Self.søkelogg.info("lokalt \(Int(Date().timeIntervalSince(start) * 1000)) ms, \(lokalt.count) treff")
        // Fra innboksen siles sendte bort: er det nesten bare dem på den første siden, fylles det på med en gang
        for _ in 0..<12 where stand.neste != nil && searchResults.count < Self.minstNye {
            guard await lokalSide(o) else { break }
        }
        guard erGjeldende(o) else { return }
        // Forhåndsvisning for treffene som mangler den hentes med en gang, ikke først når serveren har svart (Tor 3.12.2026)
        Task { await fillSearchPreviews(text) }
        // Ferskt nok: ikke spør serveren igjen
        if !force, let cached, cached.komplett {
            stand.rest = cached.rest
            stand.kilder = cached.kilder
            stand.ekstern = cached.ekstern
            oppdaterFlere()
            etterSøk(o)
            return
        }
        // Serveren spørres først når du har sluttet å skrive litt
        if !force && cached == nil {
            try? await Task.sleep(for: .milliseconds(300))
            guard erGjeldende(o) else { return }
            if Task.isCancelled { searchKey = ""; isSearching = false; return }
        }
        lagUtdragØverst()

        // 2. Serverne, alle kontoene samtidig
        var feilet = Set<UUID>(), kilderUten: [String] = []
        let perKonto = Dictionary(wanted.map { ($0.id, søkeTjeneste(for: $0)) }, uniquingKeysWith: { a, _ in a })
        let alleredeVist = searchResults
        if force { for kilde in Søkekilder.ekstra { await kilde.nyttForsøk() } }
        await withTaskGroup(of: Kildesvar.self) { group in
            // Uten nett er svaret gitt med en gang, i stedet for etter flere forsøk på å koble til
            if Nettilstand.uten { feilet = Set(wanted.map(\.id)) }
            for konto in wanted where !feilet.contains(konto.id) {
                let svc = søkeTjeneste(for: konto), gmail = gmailTjeneste(for: konto)
                group.addTask {
                    let (mapper, ok) = await Self.serverMapper(hvor, konto: konto, svc)
                    let svar = await Self.søkPåServer(o, mapper, konto: konto, svc, gmail)
                    let valgt = await o.velg(svar.treff, sammen: alleredeVist)
                    return Kildesvar(treff: valgt.treff, usikre: valgt.usikre, rest: svar.rest, feilet: ok && svar.ok ? [] : [konto.id])
                }
                // Egne mapper for seg: de kan være mange, og treffene fra de vanlige skal ikke vente på dem (S17)
                if hvor == .alt, konto.kind != .gmail {
                    group.addTask {
                        guard let egne = try? await svc.egneMapper() else { return Kildesvar(feilet: [konto.id]) }
                        let svar = await Self.søkPåServer(o, egne.map { ($0, Epostindeks.egenRolle) }, konto: konto, svc, nil)
                        let valgt = await o.velg(svar.treff, sammen: alleredeVist)
                        return Kildesvar(treff: valgt.treff, usikre: valgt.usikre, rest: svar.rest, feilet: svar.ok ? [] : [konto.id])
                    }
                }
            }
            // Ekstra søkekilder (e-postkopien på Visning, når Tor har koblet den til)
            if hvor == .alt || hvor == .innboksOgArkiv {
                for nr in Søkekilder.ekstra.indices {
                    group.addTask { await Self.spørKilde(nr, o, etter: nil, sammen: alleredeVist) }
                }
            }
            while let svar = await group.next() {
                guard erGjeldende(o) else { group.cancelAll(); continue }
                feilet.formUnion(svar.feilet)
                if let k = svar.kildeUten { kilderUten.append(k) }
                stand.rest += svar.rest
                if let n = svar.neste { stand.kilder.append(n) }
                for e in svar.ekstern { if let id = Søketreff.messageID(e.messageID) { stand.ekstern[id] = e } }
                stand.bekreftet.formUnion(svar.treff.map(Søketreff.nøkkel))
                leggTil(svar.treff, o)
                guard !Task.isCancelled else { continue }
                // Det som ikke er i indeksen på enheten ennå, finnes på serveren etterpå. De andre treffene venter ikke på det
                if !svar.mangler.isEmpty {
                    for t in perKonto.values {
                        group.addTask {
                            let valgt = await o.velg(o.riktigSted(await t.finnTreff(svar.mangler)), sammen: alleredeVist)
                            return Kildesvar(treff: valgt.treff, usikre: valgt.usikre)
                        }
                    }
                }
                // Sto ordet i teksten eller bare i vedlegget? Teksten hentes, aldri selve vedlegget
                if !svar.usikre.isEmpty {
                    group.addTask {
                        let a = await Søkeutvalg.avgjør(svar.usikre, query, tjenester: perKonto, indeks: .delt)
                        return Kildesvar(treff: a.treff, feilet: a.feilet)
                    }
                }
            }
        }
        guard erGjeldende(o) else { return }
        if Task.isCancelled { searchKey = ""; isSearching = false; return }
        Self.søkelogg.info("med serverne \(Int(Date().timeIntervalSince(start) * 1000)) ms, \(self.searchResults.count) treff")
        let komplett = feilet.isEmpty && kilderUten.isEmpty
        if komplett, let cached {
            // Alle har svart, og ingen har den lenger: slettet et annet sted siden sist (S18)
            let grense = stand.neste?.dato ?? -.greatestFiniteMagnitude   // eldre enn dette er ikke hentet i denne runden
            let borte = Set(cached.alle.filter { $0.date.timeIntervalSince1970 >= grense }.map(Søketreff.nøkkel)).subtracting(stand.bekreftet)
            if !borte.isEmpty, searchResults.contains(where: { borte.contains(Søketreff.nøkkel($0)) }) {
                searchResults.removeAll { borte.contains(Søketreff.nøkkel($0)) }
            }
            stand.skjulte.removeAll { borte.contains(Søketreff.nøkkel($0)) }
        }
        oppdaterFlere()
        if !komplett {
            let bareEnheten = !wanted.isEmpty && feilet.count == wanted.count
            let mangler = bareEnheten ? !(await indeks.ferdig()) : false
            guard erGjeldende(o) else { return }
            søkestatus = .av(kontoer: wanted.filter { feilet.contains($0.id) }.map(\.label), kilder: kilderUten, iVedlegg: iVedlegg,
                             bareEnheten: bareEnheten, indeksMangler: mangler)
        }
        searchCache[key] = Søkesvar(date: Date(), komplett: komplett, alle: searchResults + stand.skjulte, rest: stand.rest,
                                    kilder: stand.kilder, ekstern: stand.ekstern)
        trimSearchCache()
        etterSøk(o)
        await fillSearchPreviews(text)
    }

    /// Så mange nye rader en ny side skal gi før det holder
    private static let minstNye = 40

    /// Viser det som er sikkert komplett ned til bunnen; resten venter i `stand.skjulte`
    private func vis(_ alle: [MailItem], tving: Bool = false) {
        let grense = stand.neste?.dato ?? -.greatestFiniteMagnitude
        let antall = min(stand.tak, alle.firstIndex { $0.date.timeIntervalSince1970 < grense } ?? alle.count)
        let synlige = Array(alle.prefix(antall))
        stand.skjulte = Array(alle.dropFirst(antall))
        // Ingenting nytt: ikke rør lista
        if tving || synlige.map(\.id) != searchResults.map(\.id) { searchResults = withPreviews(synlige) }
        oppdaterFlere()
    }

    private func oppdaterFlere() {
        let flere = stand.neste != nil || !stand.skjulte.isEmpty || !stand.rest.isEmpty || !stand.kilder.isEmpty
        if flere != flereTreff { flereTreff = flere }
    }

    /// Det Tor nettopp har arkivert, flyttet eller slettet, legges ikke tilbake
    private func godta(_ funnet: [MailItem], _ o: Søkeoppdrag) -> [MailItem] {
        let iKø = borteFraMappa
        return funnet.filter {
            (!o.bareUlest || !$0.isSeen) && (!o.bareFestet || $0.isFlagged) && !iKø.contains($0.id) && !slettetFraSøk.contains(Søketreff.nøkkel($0))
        }
    }

    private func leggTil(_ funnet: [MailItem], _ o: Søkeoppdrag) {
        guard erGjeldende(o) else { return }
        let vist = searchResults + stand.skjulte
        let samlet = Søketreff.slåSammen(vist: vist, nye: godta(funnet, o), kontoer: o.kontoer)
        if samlet.count > vist.count { vis(samlet) }
    }

    /// Neste side fra indeksen. Svarer false når søket er byttet
    private func lokalSide(_ o: Søkeoppdrag) async -> Bool {
        guard let fra = stand.neste, let filter = o.filter else { return false }
        let side = await Epostindeks.delt.side(o.spørring, i: filter, egneNavn: o.egneNavn, høyst: Self.searchLimit, etter: fra, avbrudd: søkAvbrudd)
        guard erGjeldende(o) else { return false }
        let nye = await o.mottatte(await o.utenUavklarte(godta(side.treff, o)), sammen: searchResults)
        guard erGjeldende(o) else { return false }
        if stand.neste == fra { stand.neste = side.neste }
        stand.bekreftet.formUnion(side.treff.map(Søketreff.nøkkel))
        vis(Søketreff.slåSammen(vist: searchResults + stand.skjulte, nye: nye, kontoer: o.kontoer))
        return true
    }

    /// Tor nærmer seg bunnen: de neste eldre treffene. Indeksen først (noen millisekunder), så det bare serverne har (S9)
    func hentFlere() async {
        guard flereTreff, !henterFlere, let o = oppdrag, erGjeldende(o) else { return }
        henterFlere = true
        defer { henterFlere = false }
        let før = searchResults.count
        stand.tak = max(stand.tak, før + Self.searchLimit)
        vis(searchResults + godta(stand.skjulte, o))
        while erGjeldende(o), searchResults.count < før + Self.minstNye {
            if stand.neste != nil {
                guard await lokalSide(o) else { return }
            } else {
                // Mens serverne svarer på selve søket, er det ikke klart hva som gjenstår
                guard !isSearching, !stand.rest.isEmpty || !stand.kilder.isEmpty, await serverSide(o) else { return }
            }
        }
    }

    /// Neste side fra serverne. Svarer false når ingen av dem svarte
    private func serverSide(_ o: Søkeoppdrag) async -> Bool {
        let rest = stand.rest, kilder = rest.isEmpty ? stand.kilder : [], vist = searchResults
        let perKonto = Dictionary(o.konti.map { ($0.id, søkeTjeneste(for: $0)) }, uniquingKeysWith: { a, _ in a })
        var svar: [Kildesvar] = []
        await withTaskGroup(of: Kildesvar.self) { group in
            for r in rest {
                guard let svc = perKonto[r.konto] else { continue }
                group.addTask {
                    guard let (funnet, igjen) = try? await Self.hentSide(r, svc) else { return Kildesvar(rest: [r], feilet: [r.konto]) }
                    let valgt = await o.velg(funnet, sammen: vist)
                    return Kildesvar(treff: valgt.treff, usikre: valgt.usikre, rest: igjen.map { [$0] } ?? [])
                }
            }
            for k in kilder {
                group.addTask {
                    var svar = await Self.spørKilde(k.nr, o, etter: k.etter, sammen: vist)
                    if svar.kildeUten != nil, svar.neste == nil { svar.neste = k }
                    for t in perKonto.values where !svar.mangler.isEmpty {
                        let valgt = await o.velg(o.riktigSted(await t.finnTreff(svar.mangler)), sammen: vist)
                        svar.treff += valgt.treff
                        svar.usikre += valgt.usikre
                    }
                    return svar
                }
            }
            for await s in group {
                var s = s
                if !s.usikre.isEmpty { s.treff += await Søkeutvalg.avgjør(s.usikre, o.spørring, tjenester: perKonto, indeks: .delt).treff }
                svar.append(s)
            }
        }
        guard erGjeldende(o) else { return false }
        stand.rest = svar.flatMap(\.rest)
        if rest.isEmpty { stand.kilder = svar.compactMap(\.neste) }
        for e in svar.flatMap(\.ekstern) { if let id = Søketreff.messageID(e.messageID) { stand.ekstern[id] = e } }
        leggTil(svar.flatMap(\.treff), o)
        oppdaterFlere()
        return svar.contains { $0.feilet.isEmpty && $0.kildeUten == nil }
    }

    nonisolated private static func spørKilde(_ nr: Int, _ o: Søkeoppdrag, etter: String?, sammen: [MailItem]) async -> Kildesvar {
        guard Søkekilder.ekstra.indices.contains(nr) else { return Kildesvar() }
        let kilde = Søkekilder.ekstra[nr]
        do {
            let side = try await kilde.søk(o.spørring, kontoer: o.konti.map(\.email), høyst: searchLimit, iVedlegg: o.iVedlegg, etter: etter)
            let funnet = await Epostindeks.delt.poster(messageIDer: side.treff.map(\.messageID), kontoer: Set(o.konti.map(\.id)))
            let valgt = await o.velg(o.riktigSted(funnet), sammen: sammen)
            return Kildesvar(treff: valgt.treff, usikre: valgt.usikre, mangler: EksterntTreff.mangler(side.treff, funnet: funnet), ekstern: side.treff,
                             neste: side.neste.map { Kildeside(nr: nr, etter: $0) }, kildeUten: side.ufullstendig ? kilde.navn : nil)
        } catch {
            // Slått av er som vanlig. Alt annet, også pausen etter at PC-en ikke svarte, betyr at noe kan mangle (S8)
            return Kildesvar(kildeUten: error as? VisningSok.Feil == .av ? nil : kilde.navn)
        }
    }

    // MARK: Etter søket: utdrag og de øverste e-postene

    /// Når treffene står: teksten rundt treffet på de øverste radene, og e-postene hentes, så de åpnes med en gang (S12)
    private func etterSøk(_ o: Søkeoppdrag) {
        lagUtdragØverst()
        for item in searchResults.prefix(20) where Søketreff.messageID(item).map({ stand.ekstern[$0] != nil }) == true { nyttUtdrag(item) }
        Task { await hentØverste(o) }
    }

    private func hentØverste(_ o: Søkeoppdrag) async {
        guard !Nettilstand.spar, !Nettilstand.lavDatamodus, !Nettilstand.uten else { return }
        for item in searchResults.prefix(Nettilstand.dyrt ? 2 : 5) where bodies[item.id] == nil {
            // Store vedlegg hentes først når e-posten åpnes
            guard Self.størrelse(item) < (Nettilstand.dyrt ? 300_000 : 1_500_000) else { continue }
            guard erGjeldende(o), iForgrunn else { return }
            if (try? await message(for: item)) != nil { nyttUtdrag(item) }
        }
    }

    nonisolated private static func størrelse(_ item: MailItem) -> Int { item.info.parts.reduce(0) { $0 + ($1.size ?? 0) } }

    private var utdragKø: [MailItem] = []
    private var utdragSett = Set<String>()
    private var lagerUtdrag = false

    private func lagUtdragØverst() { for item in searchResults.prefix(20).reversed() { ensureUtdrag(item) } }

    /// Raden vises i et søk: finn teksten rundt treffet. Bare fra det som ligger på enheten, noen få om gangen i bakgrunnen
    func ensureUtdrag(_ item: MailItem) {
        guard let o = oppdrag, erGjeldende(o), !(o.spørring.words + o.spørring.phrases + o.spørring.filnavn).isEmpty,
              utdragSett.insert(item.id).inserted else { return }
        utdragKø.insert(item, at: 0)
        guard !lagerUtdrag else { return }
        lagerUtdrag = true
        Task { await lagUtdrag() }
    }

    /// Teksten er hentet etter at utdraget ble laget
    private func nyttUtdrag(_ item: MailItem) {
        guard søkeutdrag[item.id] == nil, utdragSett.remove(item.id) != nil else { return }
        ensureUtdrag(item)
    }

    private func lagUtdrag() async {
        defer { lagerUtdrag = false }
        while !utdragKø.isEmpty, let o = oppdrag {
            let bit = utdragKø.prefix(6).map { i in (item: i, minne: bodies[i.id], ekstern: Søketreff.messageID(i).flatMap { stand.ekstern[$0] }) }
            utdragKø.removeFirst(bit.count)
            let nye = await Task.detached(priority: .utility) {
                bit.map { b -> (id: String, tekst: String?) in
                    var melding = b.minne
                    if melding == nil, Self.størrelse(b.item) < 1_500_000, let id = BodyDisk.lagretId(b.item) { melding = BodyDisk.load(id) }
                    let tekst = melding.map { m in m.textBody ?? m.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) } ?? "" }
                    return (b.item.id, Søkeutdrag.lag(b.item, o.spørring, tekst: tekst, iVedlegg: o.iVedlegg, ekstern: b.ekstern))
                }
            }.value
            guard erGjeldende(o) else { continue }
            var alle = søkeutdrag
            for n in nye { alle[n.id] = n.tekst }
            if alle != søkeutdrag { søkeutdrag = alle }
        }
    }

    /// Bare tid og antall, aldri hva det ble søkt på (Konsoll på Mac)
    nonisolated private static let søkelogg = Logger(subsystem: "no.sparhell.brev", category: "søk")

    enum Søkested: Equatable, Sendable {
        case alt, innboksOgArkiv, mappe(String), spesial(SpecialFolder)
    }

    nonisolated private static func serverMapper(_ hvor: Søkested, konto: Account, _ svc: MailService) async -> (mapper: [(navn: String, rolle: String?)], ok: Bool) {
        switch hvor {
        case .mappe(let navn):
            // En mappe inni Papirkurv eller Søppelpost skal ikke inn i indeksen, for da kom den med i «Alle mapper»
            let egne = (try? await svc.egneMapper()) ?? []   // tom hos Gmail
            return ([(navn, egne.contains(navn) ? Epostindeks.egenRolle : nil)], true)
        case .spesial(let f):
            guard let navn = try? await svc.folderName(f) else { return ([], false) }
            return ([(navn, konto.kind == .gmail && f != .archive ? nil : indeksrolle(f))], true)
        case .alt, .innboksOgArkiv:
            var mapper: [(navn: String, rolle: String?)] = [("INBOX", "inbox")]
            let flere: [SpecialFolder] = konto.kind == .gmail || hvor == .innboksOgArkiv ? [.archive] : [.sent, .archive, .drafts]
            for f in flere {
                if let navn = try? await svc.folderName(f), !mapper.contains(where: { $0.navn == navn }) { mapper.append((navn, f.rawValue)) }
            }
            return (mapper, true)
        }
    }

    /// Søker i mappene til én konto på serveren: Gmail med Gmails egen søkemotor, andre med IMAP SEARCH. Serveren gir bare
    /// UID-er; de nyeste hentes nå, resten når Tor ruller (`Serverrest`).
    nonisolated private static func søkPåServer(_ o: Søkeoppdrag, _ mapper: [(navn: String, rolle: String?)], konto: Account,
                                               _ svc: MailService, _ gmail: GmailSok?) async -> (treff: [MailItem], rest: [Serverrest], ok: Bool) {
        var ut: [MailItem] = [], rest: [Serverrest] = []
        for (navn, rolle) in mapper {
            if Task.isCancelled { return (ut, rest, false) }
            do {
                let uider: [UInt32]
                if let gmail {
                    do { uider = try await gmail.uider(o.spørring.gmail, i: navn) } catch is CancellationError { return (ut, rest, false) } catch {
                        uider = try await svc.søkUIDer(o.spørring.criteria, in: navn)
                    }
                } else {
                    uider = try await svc.søkUIDer(o.spørring.criteria, in: navn)
                }
                let side = try await hentSide(Serverrest(konto: konto.id, mappe: navn, rolle: rolle, uider: uider), svc)
                ut += side.funnet
                var igjen = side.igjen
                // Det indeksen har teksten til, har den alt svart på. Bare ord inne i vedlegg vet den ikke om
                if igjen != nil, rolle != nil, o.filter != nil, !o.iVedlegg {
                    let kjent = await Epostindeks.delt.medTekst(konto: konto.id, mappe: navn)
                    igjen!.uider.removeAll { kjent.contains($0) }
                }
                if let igjen, !igjen.uider.isEmpty { rest.append(igjen) }
            } catch {
                return (ut, rest, false)   // de neste mappene ligger på den samme serveren
            }
        }
        return (ut, rest, true)
    }

    /// De nyeste av treffene serveren har gitt UID-ene til. Overskriftene er i indeksen eller hentes over nettet
    nonisolated private static func hentSide(_ r: Serverrest, _ svc: MailService) async throws -> (funnet: [MailItem], igjen: Serverrest?) {
        let uider = Array(r.uider.suffix(200))
        var ut = await Epostindeks.delt.poster(konto: r.konto, mappe: r.mappe, uider: uider)
        let har = Set(ut.map(\.uid))
        let mangler = uider.filter { !har.contains($0) }
        if !mangler.isEmpty {
            let hentet = try await svc.hoder(mangler, in: r.mappe)
            ut += hentet
            if let rolle = r.rolle { await Epostindeks.delt.leggTil(hentet.map { Epostindeks.Post(item: $0, rolle: rolle) }) }
        }
        guard r.uider.count > uider.count else { return (ut, nil) }
        var igjen = r
        igjen.uider.removeLast(uider.count)
        return (ut, igjen)
    }

    /// Innboksen og visningene av den (ulest, filter, VIP, én konto). Festet, Utsatt og egne mapper viser det som ligger der
    private static func erInnboks(_ s: MailboxScope) -> Bool {
        switch s {
        case .all, .unread, .account, .filter, .vip: return true
        default: return false
        }
    }

    /// Rollen mappa har i indeksen, eller nil når den ikke er med der (Søppelpost, Papirkurv)
    nonisolated private static func indeksrolle(_ f: SpecialFolder) -> String? {
        switch f {
        case .archive, .sent, .drafts: return f.rawValue
        default: return nil
        }
    }

    /// Forhåndsvisning for de øverste treffene som mangler den: fra telefonen hvis e-posten er lagret,
    /// ellers hentes noen få samtidig (ikke én og én). Lagres på telefonen, så neste søk har dem med en gang.
    private var previewLoading = Set<String>()
    private func fillSearchPreviews(_ text: String) async {
        let missing = searchResults.prefix(12).filter { $0.preview == nil && !previewLoading.contains($0.id) }
        guard !missing.isEmpty else { return }
        previewLoading.formUnion(missing.map(\.id))
        defer { previewLoading.subtract(missing.map(\.id)) }
        await withTaskGroup(of: (MailItem, String?).self) { group in
            for item in missing.prefix(8) {
                group.addTask { @MainActor in
                    guard let message = try? await self.message(for: item) else { return (item, nil) }
                    return (item, await Self.lagPreview(message))
                }
            }
            for await (item, preview) in group {
                guard let preview else { continue }
                previewCache[item.id] = preview
                PreviewDisk.set(preview, for: item)
                nyttUtdrag(item)
                guard searchedText == text else { continue }
                if let i = searchResults.firstIndex(where: { $0.id == item.id }) { searchResults[i].preview = preview }
            }
        }
    }

    /// Søkeresultat for de siste søkene (tekst + mappe + konto), så det er der med en gang du bytter tilbake
    private var searchCache: [String: Søkesvar] = [:]
    private struct Søkesvar: Sendable {
        var date: Date
        /// Alle kildene svarte. Ellers spørres de igjen neste gang
        var komplett: Bool
        var alle: [MailItem]
        var rest: [Serverrest] = []
        var kilder: [Kildeside] = []
        var ekstern: [String: EksterntTreff] = [:]
    }
    /// Forhåndsvisninger som er laget i søket (også for e-post som ikke ligger i innboksen)
    private var previewCache: [String: String] = [:]

    private func trimSearchCache() {
        guard searchCache.count > 30 else { return }
        for (k, _) in searchCache.sorted(by: { $0.value.date < $1.value.date }).prefix(searchCache.count - 30) {
            searchCache[k] = nil
        }
    }

    /// Fyller inn forhåndsvisning fra minnet eller fra e-post som er lagret på telefonen
    private func withPreviews(_ list: [MailItem]) -> [MailItem] {
        list.enumerated().map { n, item in
            guard item.preview == nil else { return item }
            var i = item
            if let p = previewCache[item.id] ?? PreviewDisk.get(item) {
                i.preview = p
            } else if n < 40, bodies[item.id] != nil {
                // De øverste lages utenfor hovedtråden og fylles inn når de er klare (Tor 9.12.2026: frøs)
                Task { ensurePreview(item) }
            }
            return i
        }
    }

    // MARK: Søkeindeks (Epostindeks, fylles av Indeksbygger)

    /// Brev-vinduet som er i bruk (Endre navn trenger e-postene uten å få MailStore inn utenfra)
    static weak var aktiv: MailStore?

    /// Navnet i selve e-posten (avsenderens) for hver e-post fra adressen, eldst først.
    /// Brukes til å se når en adresse har skiftet person (Endre navn, Tor 10.12.2026).
    func navnIEpostene(fra adresse: String) async -> [(dato: Date, navn: String)] {
        let nøkkel = adresse.lowercased()
        var sett = Set<String>()
        var ut: [(dato: Date, navn: String)] = []
        let alle = await indeks.poster(fra: nøkkel) + items + folderItems.values.flatMap { $0 } + samtaleTillegg
        for e in alle {
            guard let fra = e.sender, fra.address.lowercased() == nøkkel,
                  let navn = NameBook.headerName(fra), !sett.contains(e.id) else { continue }
            sett.insert(e.id)
            ut.append((dato: e.date, navn: navn))
        }
        return ut.sorted { $0.dato < $1.dato }
    }

    /// Hvor i indeksen søket skal lete: mappen du står i, eller alt. nil = indeksen har ikke den mappa
    private func indeksfilter(_ searchScope: SearchScope) -> Epostindeks.Filter? {
        var f = Epostindeks.Filter(kontoer: Set(accounts.active.map(\.id).filter { accountFilter == nil || $0 == accountFilter }))
        guard searchScope == .current else { return f }
        f.roller = ["inbox", "archive"]
        switch self.scope {
        case .folder(let mappe):
            guard let rolle = Self.indeksrolle(mappe) else { return nil }
            f.roller = [rolle]
            if mappe == .sent || mappe == .drafts {
                f.egne = MailItem.egneAdresser
                f.kladder = mappe == .drafts
            }
        case .egenMappe(let id, let navn):
            // Hos Gmail er mappa en etikett, og indeksen vet ikke hvem som har den
            guard accounts.account(id)?.kind != .gmail else { return nil }
            f.kontoer = [id]
            f.roller = nil
            f.mappe = navn
        case .filter, .snoozed: return nil
        case .account(let id): f.kontoer = [id]
        case .unread: f.bareUlest = true
        case .flagged: f.bareFestet = true
        default: break
        }
        return f
    }

    /// Så mange treff hentes om gangen, de nyeste først. Ett eller to tegn kan treffe nesten all e-post, og tusenvis av rader
    /// på en gang får lista og tastaturet til å henge. De neste kommer når Tor nærmer seg bunnen (`hentFlere`).
    nonisolated static let searchLimit = 250

    private var indeksPlanlagt = false
    /// Noe er arkivert, flyttet eller slettet: la søket få riktig mappe om litt (samles, høyst én gang i minuttet)
    private func indekserSnart() {
        guard !indeksPlanlagt else { return }
        indeksPlanlagt = true
        Task {
            try? await Task.sleep(for: .seconds(60))
            indeksPlanlagt = false
            if iForgrunn, !Nettilstand.spar { await updateSearchIndex(force: true) }   // strømsparing: den vanlige runden hvert 10. minutt holder
        }
    }

    private var indeksKjører = false
    private var sistIndeksert = Date.distantPast

    /// Holder søkeindeksen fersk: det nyeste høyst hvert 10. minutt (med en gang når Tor har arkivert noe), så de hele
    /// e-postene, så alt eldre på wifi. Egne tilkoblinger, så innboksen aldri venter på dette.
    func updateSearchIndex(force: Bool = false) async {
        guard !indeksKjører, force || Date().timeIntervalSince(sistIndeksert) > 10 * 60 else { return }
        let kontoer = accounts.active
        guard !kontoer.isEmpty else { return }
        indeksKjører = true
        defer { indeksKjører = false }
        sistIndeksert = Date()
        // Kontoer som er slettet (også fra den andre enheten) skal ikke ligge igjen i indeksen
        await indeks.behold(kontoer: Set(accounts.accounts.map(\.id)))
        await Indeksbygger.delt.raskt(kontoer)
        guard iForgrunn else { return }
        Task {
            await Indeksbygger.delt.startResten(kontoer)
            await lagreNyesteEposter()
            Task { await gjørAltFerdig() }
        }
    }

    /// Teksten i en e-post som alt er hentet (åpnet eller lagret) legges i indeksen, uten nett
    func husk(tekstFra message: Message, for item: MailItem) {
        guard item.folder == "INBOX" || Self.isArchived(item) || Self.erSendtMappe(item.folder) else { return }
        let indeks = self.indeks
        Task.detached(priority: .utility) {
            guard await !indeks.utenTekst([item]).isEmpty else { return }
            let tekst = message.textBody ?? message.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) }
            await indeks.settTekst([(item, tekst)])
        }
    }

    /// Slettet e-post skal ikke dukke opp i søket fra indeksen
    private func dropFromIndex(_ item: MailItem) {
        let nøkkel = Søketreff.nøkkel(item)
        slettetFraSøk.insert(nøkkel)
        for k in searchCache.keys { searchCache[k]?.alle.removeAll { Søketreff.nøkkel($0) == nøkkel } }
        let indeks = self.indeks
        Task { await indeks.fjern(item) }
    }

    /// «Angre» etter Slett: e-posten kan finnes igjen i søket
    private func tilbakeIIndeks(_ item: MailItem) {
        guard slettetFraSøk.remove(Søketreff.nøkkel(item)) != nil else { return }
        let rolle = item.folder == "INBOX" ? "inbox" : Self.erSendtMappe(item.folder) ? "sent" : item.erKladd ? "drafts" : Self.isArchived(item) ? "archive" : nil
        guard let rolle else { return }
        let indeks = self.indeks
        Task {
            await indeks.leggTil([Epostindeks.Post(item: item, rolle: rolle)])
            if let m = BodyDisk.lagretId(item).flatMap({ BodyDisk.load($0) }) { husk(tekstFra: m, for: item) }
        }
    }

    // MARK: Nylige søk

    @Published private(set) var recentSearches: [String] =
        UserDefaults.standard.stringArray(forKey: "brev.recentSearches") ?? []

    func rememberSearch(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(t) == .orderedSame }
        recentSearches.insert(t, at: 0)
        recentSearches = Array(recentSearches.prefix(12))
        lagreNylige()
    }
    private func lagreNylige() {
        UserDefaults.standard.set(recentSearches, forKey: "brev.recentSearches")
        SokeBobler.lagreNavn(for: recentSearches)
    }

    func forgetSearch(_ text: String) {
        recentSearches.removeAll { $0 == text }
        lagreNylige()
    }

    func clearRecentSearches() {
        recentSearches = []
        lagreNylige()
    }

    func clearSearch() {
        søkAvbrudd.sett()
        searchKey = ""
        searchedText = ""
        searchResults = []
        oppdrag = nil
        stand = Søkestand()
        if flereTreff { flereTreff = false }
        if !søkeutdrag.isEmpty { søkeutdrag = [:] }
        if søkestatus != Søkestatus() { søkestatus = Søkestatus() }
        isSearching = false
    }

    /// Personer som passer med det som er skrevet, til forslag i søket: ordstart først, så de du har mest og nyligst kontakt med
    func contactSuggestions(for text: String, limit: Int = 5) -> [(name: String, address: String)] {
        let needle = text.split(separator: " ").last.map(String.init)?.lowercased() ?? ""
        guard needle.count >= 2, !needle.contains(":") else { return [] }
        if forslagsfolk.isEmpty { forslagsfolk = folkTilForslag([]) }   // indeksen er ikke lest ennå
        // Regnes ut én gang per bokstav, ikke hver gang lista tegnes på nytt
        let cacheKey = "\(needle)|\(limit)|\(forslagsfolk.count)|\(forslagHentet.timeIntervalSince1970)"
        if let hit = contactSuggestionCache, hit.key == cacheKey { return hit.value }
        let egne = Set(accounts.accounts.map { $0.email.lowercased() })
        let value = Kontaktforslag.velg(needle, blant: forslagsfolk, egne: egne, høyst: limit)
        contactSuggestionCache = (cacheKey, value)
        return value
    }

    private var contactSuggestionCache: (key: String, value: [(name: String, address: String)])?
    private var forslagsfolk: [Kontaktforslag.Person] = []
    private var forslagHentet = Date.distantPast
    private var henterForslag = false

    /// Folk fra hele søkeindeksen, Kontakter (telefonen og Google) og dem du har skrevet til. Høyst hvert 10. minutt
    private func oppdaterForslagsfolk() async {
        guard !henterForslag, Date().timeIntervalSince(forslagHentet) > 600 else { return }
        henterForslag = true
        defer { henterForslag = false }
        let avsendere = await indeks.avsendere()
        forslagsfolk = folkTilForslag(avsendere)
        forslagHentet = avsendere.isEmpty ? .distantPast : Date()
        // Kontaktene og mottakerne i Sendt hentes ellers bare når du skriver en e-post
        await ContactDirectory.shared.refresh(accounts: accounts.active)
        await hentSendtMottakere()
        forslagsfolk = folkTilForslag(avsendere)
        if !avsendere.isEmpty { forslagHentet = Date() }
    }

    private func folkTilForslag(_ avsendere: [(adresse: String, navn: String?, antall: Int, sist: Date)]) -> [Kontaktforslag.Person] {
        var folk: [String: Kontaktforslag.Person] = [:]
        func legg(_ adresse: String, _ navn: String?, _ endre: (inout Kontaktforslag.Person) -> Void = { _ in }) {
            let nøkkel = adresse.lowercased()
            guard nøkkel.contains("@") else { return }
            var p = folk[nøkkel] ?? Kontaktforslag.Person(adresse: adresse, navn: [NameBook.name(for: nøkkel)].compactMap { $0 })
            if let n = NameBook.rensetNavn(navn), n.lowercased() != nøkkel, !p.navn.contains(n) { p.navn.append(n) }
            endre(&p)
            folk[nøkkel] = p
        }
        for a in avsendere { legg(a.adresse, a.navn) { $0.fått = a.antall; $0.sist = a.sist } }
        if avsendere.isEmpty {
            for i in items where i.sender != nil { legg(i.senderAddress, i.sender?.name) { $0.fått += 1; $0.sist = max($0.sist ?? i.date, i.date) } }
        }
        for c in ContactDirectory.shared.stored { legg(c.address, c.name) }
        // 5 poeng og oppover: du har skrevet til dem, ett poeng til per e-post
        for k in ContactDirectory.shared.kjenteMedPoeng { legg(k.address, k.name) { $0.sendt = max(0, k.points - 4) } }
        return Array(folk.values)
    }

    /// Alle avsendere og mottakere i e-posten som er lastet (én oppføring per gang, så de du ofte
    /// har e-post med teller mest). Brukes til adresseforslag i skrivevinduet.
    func peopleHistory() -> [(name: String, address: String)] {
        let own = Set(accounts.accounts.map { $0.email.lowercased() })
        let lastet = items + folderItems.filter { $0.key != .junk }.values.flatMap({ $0 })
        let r = Self.folk(lastet: lastet, søppel: folderItems[.junk] ?? [], own: own,
                          skrevetMed: ContactDirectory.shared.skrevetMedAdresser())
        return ferdigHistorikk(r, own: own)
    }

    /// Som `peopleHistory`, men gjennomgangen av all lastet e-post gjøres utenfor hovedtråden, så «Ny e-post»
    /// og «Svar» ikke hakker mens arket glir opp (yt-brev-14)
    func peopleHistoryIBakgrunnen() async -> [(name: String, address: String)] {
        let own = Set(accounts.accounts.map { $0.email.lowercased() })
        let lastet = items + folderItems.filter { $0.key != .junk }.values.flatMap({ $0 })
        let søppel = folderItems[.junk] ?? []
        let skrevetMed = ContactDirectory.shared.skrevetMedAdresser()
        let r = await Task.detached(priority: .userInitiated) {
            MailStore.folk(lastet: lastet, søppel: søppel, own: own, skrevetMed: skrevetMed)
        }.value
        return ferdigHistorikk(r, own: own)
    }

    private struct Folk: Sendable {
        var list: [(name: String, address: String)] = []
        var spam = Set<String>()
        var husk: [(name: String, address: String, points: Int)] = []
    }

    private func ferdigHistorikk(_ r: Folk, own: Set<String>) -> [(name: String, address: String)] {
        ContactDirectory.shared.glemSpam(r.spam)
        ContactDirectory.shared.husk(r.husk)
        // Søppel og egne adresser er alt tatt ut av r.list; her gjelder det bare de huskede
        return r.list + ContactDirectory.shared.kjenteListe.filter {
            !$0.address.isEmpty && !own.contains($0.address.lowercased()) && !r.spam.contains($0.address.lowercased())
        }
    }

    /// Selve gjennomgangen (ren utregning, ingen delt tilstand)
    nonisolated private static func folk(lastet: [MailItem], søppel: [MailItem], own: Set<String>,
                                         skrevetMed: Set<String>) -> Folk {
        var r = Folk()
        // Søppelpost gir ingen forslag, og avsendere derfra glemmes (Tor 15.12.2026) –
        // men ikke dem du selv har skrevet til eller har som kontakt
        var sendtTil = Set<String>()
        for item in lastet where own.contains(item.senderAddress.lowercased()) {
            for a in MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses) { sendtTil.insert(a.address.lowercased()) }
        }
        r.spam = Set(søppel.map { $0.senderAddress.lowercased() })
            .filter { !sendtTil.contains($0) && !($0.contains("@") && skrevetMed.contains($0)) }
        var list: [(name: String, address: String)] = []
        for item in lastet where !r.spam.contains(item.senderAddress.lowercased()) {
            list.append((item.senderName, item.senderAddress))
            for a in MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses) {
                list.append((a.name ?? "", a.address))
            }
        }
        // Husk alle til neste gang; folk du selv har skrevet til, teller mest
        var husk: [(name: String, address: String, points: Int)] = list.map { ($0.name, $0.address, 1) }
        for item in lastet where own.contains(item.senderAddress.lowercased()) {
            for a in MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses) { husk.append((a.name ?? "", a.address, 5)) }
        }
        r.husk = husk.filter { !own.contains($0.address.lowercased()) }
        r.list = list.filter { !$0.address.isEmpty && !own.contains($0.address.lowercased()) && !r.spam.contains($0.address.lowercased()) }
        return r
    }

    /// Alle du har sendt e-post til, hentet fra Sendt-mappen på serveren (ikke bare det som er lastet i appen),
    /// så de blir foreslått i Til/Kopi (Tor 15.12.2026: en kontakt ble ikke foreslått). Høyst én gang i døgnet;
    /// bare toppfeltene hentes, ikke selve e-postene. Jo oftere du har skrevet til noen, jo høyere opp.
    /// Svarer true når det faktisk ble hentet (da er det nye folk å foreslå)
    @discardableResult
    func hentSendtMottakere() async -> Bool {
        let nøkkel = "brev.sendtMottakereHentet"
        if let sist = UserDefaults.standard.object(forKey: nøkkel) as? Date, Date().timeIntervalSince(sist) < 24 * 3600 { return false }
        guard !henterMottakere else { return false }
        henterMottakere = true
        defer { henterMottakere = false }
        let own = Set(accounts.accounts.map { $0.email.lowercased() })
        var antall: [String: (name: String, address: String, n: Int)] = [:]
        var alleOK = true
        for account in accounts.active {
            guard let svc = service(account.id) else { continue }
            guard let sendt = try? await svc.fetchFolder(.sent, limit: 500) else { alleOK = false; continue }
            for item in sendt {
                for a in MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses) {
                    let key = a.address.lowercased()
                    guard key.contains("@"), !own.contains(key) else { continue }
                    var e = antall[key] ?? (a.name ?? "", a.address, 0)
                    e.n += 1
                    if e.name.isEmpty, let navn = a.name { e.name = navn }
                    antall[key] = e
                }
            }
        }
        ContactDirectory.shared.husk(antall.values.map { ($0.name, $0.address, 5 + min($0.n, 50)) })
        if alleOK { UserDefaults.standard.set(Date(), forKey: nøkkel) }
        return true
    }
    private var henterMottakere = false

    /// Søketeksten for «e-post fra denne personen»: adressen, ikke navnet. Navnet kan være ditt eget navn på personen
    /// (eller et annet visningsnavn), og da fant serveren (IMAP FROM) ikke eldre e-post (gk-brev-31, 13.12.2026).
    /// Boblen i søkefeltet viser fortsatt navnet (SokeBobler.husk).
    nonisolated static func fromToken(name: String, address: String) -> String {
        let adresse = address.trimmingCharacters(in: .whitespaces)
        if !adresse.isEmpty, !adresse.contains(where: \.isWhitespace), !adresse.contains("\"") { return "fra:\(adresse)" }
        let clean = name.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        return clean.isEmpty ? "fra:\(adresse)" : "fra:\"\(clean)\""
    }

    // MARK: Egne mapper (forslag 20.12.2026)

    /// Henter de nyeste e-postene i én av kontoens egne mapper. Uten nett beholdes det som alt var hentet.
    func loadEgenMappe(_ konto: UUID, _ navn: String) async {
        guard let svc = service(konto), let hentet = try? await svc.fetchNamed(navn, først: true) else { return }
        if Task.isCancelled { return }
        let iKø = queuedItemIDs
        egneMappeItems["\(konto.uuidString)|\(navn)"] = hentet
            .map { var i = $0; i.preview = PreviewDisk.get(i); return i }
            .filter { !iKø.contains($0.id) }
            .sorted { $0.date > $1.date }
    }

    // MARK: Spesialmapper

    /// Henter Kladd/Sendt/Arkiv/Søppelpost fra alle kontoer
    /// `stille`: oppdatering i bakgrunnen (ingen lastevisning, ikke foran annet arbeid), så mappene er ferske
    /// når Tor åpner dem (Tor 21.12.2026: «oppdater mappene i bakgrunnen … uten å krasje hele klienten»)
    func loadFolder(_ folder: SpecialFolder, stille: Bool = false) async {
        if !stille { loadingFolder = folder }
        defer { if !stille && loadingFolder == folder { loadingFolder = nil } }
        var fetched: [MailItem] = []
        var feilet = Set<UUID>()
        let list = accounts.active.map { ($0.id, service(for: $0)) }
        let først = !stille
        await withTaskGroup(of: FetchResult.self) { group in
            for (id, svc) in list {
                group.addTask {
                    do { return (id, .success(try await svc.fetchFolder(folder, først: først))) }
                    catch { return (id, .failure(error)) }
                }
            }
            for await (id, result) in group {
                switch result {
                case .success(let mails): fetched += mails
                case .failure: feilet.insert(id)
                }
            }
        }
        // Avbrutt (Tor byttet mappe): rør ikke lista – før kunne et avbrutt kall tømme mappen
        if Task.isCancelled { return }
        // Kontoer som ikke svarte (uten nett): det som alt var hentet beholdes, i stedet for at mappen
        // blir tom eller e-posten fra kontoen forsvinner uten beskjed (gj-b08-03)
        if !feilet.isEmpty {
            fetched += (folderItems[folder] ?? []).filter { feilet.contains($0.accountID) }
        }
        let previews = Dictionary((folderItems[folder] ?? []).compactMap { i in i.preview.flatMap { $0.isEmpty || Self.erLagretReservetekst($0) ? nil : (i.id, $0) } },
                                  uniquingKeysWith: { a, _ in a })
        // «Ikke spam»-merkede rader blir liggende til du går ut av Søppelpost, selv om serveren har flyttet dem
        let blir = folder == .junk ? (folderItems[.junk] ?? []).filter { r in ikkeSpamMerket.contains(r.id)
            && !fetched.contains(where: { f in f.id == r.id }) } : []
        // Det som venter på å bli slettet/flyttet (angrefristen eller køen) skal ikke komme tilbake i lista.
        // Søppelpost er unntatt: der blir «Ikke spam»-merkede rader stående med vilje.
        let iKø = folder == .junk ? [] : queuedItemIDs
        folderItems[folder] = (fetched.map { var i = $0; i.preview = previews[i.id] ?? PreviewDisk.get(i); return i } + blir)
            .filter { !iKø.contains($0.id) }
            .sorted { $0.date > $1.date }
        // Forhåndsvisning for de øverste. Byttes mappe før de er hentet, stopper det her (Task avbrutt),
        // og alle legges inn på én gang til slutt: før tegnet lista seg på nytt for hver av dem, og raske
        // bytter mellom mapper fikk Mac-en til å henge en stund (Tor 17.12.2026)
        var nye: [(MailItem, String)] = []
        for item in (folderItems[folder] ?? []).prefix(25) where item.preview == nil {
            if Task.isCancelled { break }
            // Bare tekstdelen, ikke hele e-posten med vedlegg (Tor 21.12.2026: mappene hang)
            guard let svc = service(item.accountID), let message = try? await svc.fetchTekstMelding(item) else { continue }
            nye.append((item, await Self.lagPreview(message)))
        }
        guard !nye.isEmpty else { return }
        let ider = Dictionary(nye.map { ($0.0.id, $0.1) }, uniquingKeysWith: { a, _ in a })
        if var liste = folderItems[folder] {
            for i in liste.indices { if let p = ider[liste[i].id] { liste[i].preview = p } }
            folderItems[folder] = liste
        }
        for (item, p) in nye { PreviewDisk.set(p, for: item) }
    }

    // MARK: Samtaler (som Spark)

    /// Hele samtalen e-posten hører til, eldste først: raden i lista den står i, pluss svarene dine fra
    /// Sendt og e-poster fra Arkiv og søk. Tung (går gjennom all e-post): visningene mellomlagrer den og
    /// regner den ut når e-postene endres, ikke ved hver tegning (gj-b14-02).
    /// Teksten i e-posten hvis den alt er hentet (i minnet eller på disk) – ingen henting fra serveren.
    /// Brukes av Fiken-sjekken (Haiku), som ellers klarer seg med forhåndsvisningen og vedleggsteksten fra innsamleren.
    func lagretTekst(_ item: MailItem) -> String? {
        guard let m = bodies[item.id] ?? BodyDisk.load(item.id) else { return nil }
        if let t = m.textBody, !t.isEmpty { return String(t.prefix(4000)) }
        return m.htmlBody.map { String(HTMLText.plain(String($0.prefix(60_000))).prefix(4000)) }
    }

    /// Hvilke e-poster som finnes (konto, mappe, uid) i alt samtalene bygges av – uavhengig av rekkefølge, flagg og
    /// forhåndsvisning. Leserne regner bare samtalen ut på nytt når denne er endret, ikke for hver «lest» og hver
    /// forhåndsvisning som lastes (yt-brev-09).
    func samtaleSignatur() -> Int {
        // Det som styrer hvilke e-poster lista viser (postkasse, konto, skjult av regel) teller også med
        var valg = Hasher()
        valg.combine(String(describing: scope)); valg.combine(accountFilter)
        valg.combine(hiddenByRule.count); valg.combine(skjultSendOgArkiver.count)
        var sum = valg.finalize() &+ items.count &+ searchResults.count &* 31 &+ samtaleTillegg.count &* 961
        func ta(_ liste: [MailItem]) {
            for i in liste {
                var h = Hasher()
                h.combine(i.accountID); h.combine(i.folder); h.combine(i.uid)
                sum = sum &+ h.finalize()
            }
        }
        ta(items); ta(searchResults); ta(samtaleTillegg)
        for (_, liste) in folderItems { ta(liste) }
        return sum
    }

    /// De samme e-postene slik de står nå (lest, flagg, forhåndsvisning) – billig oppfriskning av en samtale
    /// som alt er regnet ut. E-poster som ikke lenger finnes, beholdes som de var (yt-brev-09).
    func ferske(_ liste: [MailItem]) -> [MailItem] {
        var mangler = Set(liste.map(\.id))
        var funnet: [String: MailItem] = [:]
        func ta(_ kilde: [MailItem]) {
            guard !mangler.isEmpty else { return }
            for i in kilde {
                let id = i.id
                if mangler.remove(id) != nil { funnet[id] = i; if mangler.isEmpty { return } }
            }
        }
        ta(items); ta(samtaleTillegg); ta(searchResults)
        for (_, kilde) in folderItems { ta(kilde) }
        return liste.map { funnet[$0.id] ?? $0 }
    }

    /// Har e-posten en kalenderdel (invitasjon eller møtesvar)? Sees av overskriftene, uten å hente e-posten.
    static func harKalenderdel(_ item: MailItem) -> Bool {
        item.info.parts.contains {
            $0.contentType.lowercased().hasPrefix("text/calendar") || ($0.filename ?? "").lowercased().hasSuffix(".ics")
        }
    }

    /// E-posten hvis den alt ligger i minnet eller på disken – henter aldri fra serveren. Til sammenfoldede kort
    /// i en samtale: de hentes fra serveren først når de åpnes (yt-brev-09).
    func lagretMelding(for item: MailItem) async -> Message? {
        if let cached = bodies[item.id] { return cached }
        let fraDisk: Message? = await Task.detached(priority: .utility) {
            guard let lagret = BodyDisk.lagretId(item) else { return nil }
            return BodyDisk.load(lagret)
        }.value
        guard let fraDisk else { return nil }
        if let cached = bodies[item.id] { return cached }
        huskBody(fraDisk, item.id)
        return fraDisk
    }

    func samtale(for item: MailItem) -> [MailItem] {
        let alle = Self.collapseThreads(visibleItems).members
        // Samme e-post to ganger (f.eks. i Sendt og i «Alle e-poster») vises én gang, og kladder aldri
        // (Tor 21.12.2026: «de to øverste er vel like og trengs ikke å vises begge»)
        var sett = Set<String>()
        var liste: [MailItem] = []
        let medlemmer = alle.values.first(where: { $0.contains { $0.id == item.id } }) ?? [item]
        for t in medlemmer + thread(for: item) where (t.id == item.id || !t.erKladd)
            && sett.insert(t.info.messageId?.description ?? t.id).inserted {
            liste.append(t)
        }
        return liste.sorted { $0.date < $1.date }
    }

    /// Alle e-poster i samme samtale som denne, eldste først: koblet via Message-ID/References/In-Reply-To,
    /// eller samme emne når minst én av dem er et svar (Sv:/Re:). Samme e-post i flere mapper vises én gang.
    func thread(for item: MailItem) -> [MailItem] {
        let pool = items + folderItems.values.flatMap { $0 } + searchResults + samtaleTillegg
        let key = Self.threadSubject(item.subject)
        var ids = Self.threadIDs(item)
        var found: [String: MailItem] = [item.id: item]
        var changed = true
        while changed {
            changed = false
            for c in pool where found[c.id] == nil && c.accountID == item.accountID && !c.erKladd {
                let cids = Self.threadIDs(c)
                let linked = !cids.isDisjoint(with: ids)
                let sameSubject = key.count > 3 && Self.threadSubject(c.subject) == key
                    && Self.emneKobling(c, item)
                if linked || sameSubject {
                    found[c.id] = c
                    ids.formUnion(cids)
                    changed = true
                }
            }
        }
        // Møtesvar fra samme person samme dag er én rad i lista, og da én samtale her (Tor 16.12.2026)
        if found.values.allSatisfy({ Self.kalenderSvar($0) != nil && !$0.fraMeg }) {
            let dag = Calendar.current.startOfDay(for: item.date)
            let fra = item.senderAddress.lowercased()
            for c in pool where found[c.id] == nil && c.accountID == item.accountID && !c.fraMeg
                && c.senderAddress.lowercased() == fra && Calendar.current.startOfDay(for: c.date) == dag
                && Self.kalenderSvar(c) != nil {
                found[c.id] = c
            }
        }
        var seen = Set<String>()
        return found.values
            .sorted { ($0.folder == "INBOX" ? 0 : 1, $0.date) < ($1.folder == "INBOX" ? 0 : 1, $1.date) }
            .filter { seen.insert($0.info.messageId?.description ?? $0.id).inserted }
            .sorted { $0.date < $1.date }
    }

    /// Tidligere e-poster i åpne samtaler, hentet fra arkivet / «Alle e-poster» (Tor 9.12.2026: som i Spark
    /// skal e-postene et svar bygger på stå øverst i samtalen, også når de er arkivert)
    @Published var samtaleTillegg: [MailItem] = []
    private var samtaleSjekket: [String: Date] = [:]

    /// Finner e-poster som hører til samtalen, men ikke er lastet (arkivert, eldre enn det som er hentet),
    /// og legger dem i `samtaleTillegg`, så `thread(for:)` tar dem med. Bare overskrifter; hver samtale
    /// sjekkes høyst hvert annet minutt.
    func hentTidligereISamtale(_ item: MailItem) async {
        let tråd = thread(for: item)
        let eldste = tråd.first ?? item
        let rot = (eldste.info.references ?? []).first?.description
            ?? (Self.isReply(eldste.subject) ? eldste.info.inReplyTo?.description : nil)
            ?? eldste.info.messageId?.description
        let kjente = Set(tråd.compactMap { $0.info.messageId?.description })
        var mangler: [String] = []
        for t in tråd {
            let viserTil = (t.info.references ?? []).map(\.description) + [t.info.inReplyTo?.description].compactMap { $0 }
            for mid in viserTil where !mid.isEmpty && !kjente.contains(mid) && !mangler.contains(mid) { mangler.append(mid) }
        }
        let nøkkel = item.accountID.uuidString + "|" + (rot ?? item.id)
        if let sist = samtaleSjekket[nøkkel], Date().timeIntervalSince(sist) < 120 { return }
        samtaleSjekket[nøkkel] = Date()
        guard let svc = service(item.accountID) else { return }
        let funnet = await svc.finnISamtale(messageIDs: mangler, rot: rot)
        let finnes = Set((items + folderItems.values.flatMap { $0 } + searchResults + samtaleTillegg).map(\.id))
        let nye = funnet.filter { !finnes.contains($0.id) && !$0.erKladd }
        guard !nye.isEmpty else { return }
        samtaleTillegg += nye.map { var i = $0; i.preview = PreviewDisk.get(i); return i }
    }

    /// Tidligere e-poster i samtalen som ligger i søkeindeksen på telefonen, uten å spørre serveren. Da er samtalen hel med en
    /// gang den åpnes, i stedet for at de eldre dyttes inn etterpå (Tor 23.12.2026)
    func eldreFraIndeksen(_ item: MailItem) async {
        for _ in 0..<3 {   // de som blir funnet, kan vise til enda eldre
            let tråd = thread(for: item)
            let kjente = Set(tråd.compactMap { $0.info.messageId?.description })
            var mangler = Set<String>()
            for t in tråd {
                for mid in (t.info.references ?? []).map(\.description) + [t.info.inReplyTo?.description].compactMap({ $0 })
                where !mid.isEmpty && !kjente.contains(mid) { mangler.insert(mid) }
            }
            guard !mangler.isEmpty else { return }
            let funnet = await indeks.posterISamtale(messageIDer: Array(mangler), konto: item.accountID)
            let finnes = Set(samtaleTillegg.map(\.id)), iKø = queuedItemIDs
            var sett = Set<String>()
            let nye = funnet.filter { f in
                guard !finnes.contains(f.id), !iKø.contains(f.id), !f.erKladd else { return false }
                return sett.insert(f.info.messageId?.description ?? f.id).inserted
            }
            guard !nye.isEmpty else { return }
            samtaleTillegg += nye.map { var i = $0; i.preview = PreviewDisk.get(i); return i }
        }
    }

    /// Henter Sendt i bakgrunnen (uten lastevisning), så egne svar kommer med i samtalen
    /// Hentes på nytt når den er over halvannet minutt gammel, så svar du har sendt fra andre
    /// programmer (Spark, Gmail) også kommer med i samtalen (Tor 2.12.2026)
    func preloadSentIfNeeded() async {
        if folderItems[.sent] != nil, Date().timeIntervalSince(sendtHentet) < 90 { return }
        guard !henterSendt else { return }
        henterSendt = true
        defer { henterSendt = false }
        if folderItems[.sent] == nil { folderItems[.sent] = [] }
        var fetched: [MailItem] = []
        var feilet = Set<UUID>()
        for account in accounts.active {
            guard let svc = service(account.id) else { continue }
            do { fetched += try await svc.fetchFolder(.sent, limit: 60) } catch { feilet.insert(account.id) }
        }
        // Feilet en konto, beholdes det som alt var hentet fra den; feilet alle, prøves det igjen neste gang (gj-b08-03)
        if feilet.count < accounts.active.count || accounts.active.isEmpty { sendtHentet = Date() }
        fetched += (folderItems[.sent] ?? []).filter { feilet.contains($0.accountID) }
        // Det som venter på å bli slettet/flyttet (angrefristen eller køen) skal ikke komme tilbake i lista
        let iKø = queuedItemIDs
        folderItems[.sent] = fetched.filter { !iKø.contains($0.id) }.sorted { $0.date > $1.date }
    }
    private var sendtHentet = Date.distantPast
    private var henterSendt = false

    /// Lista med én rad per samtale (Tor 2.12.2026): nyeste e-post vises, med alle i samtalen bak.
    /// Samme regler som `thread(for:)`: Message-ID/References/In-Reply-To, eller samme emne når én av dem er et svar.
    static func collapseThreads(_ list: [MailItem]) -> (rows: [MailItem], members: [String: [MailItem]]) {
        guard list.count > 1 else { return (list, [:]) }
        var parent = Array(0..<list.count)
        func find(_ i: Int) -> Int {
            var i = i
            while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }
            return i
        }
        func union(_ a: Int, _ b: Int) { let ra = find(a), rb = find(b); if ra != rb { parent[rb] = ra } }
        var owner: [String: Int] = [:]
        var bySubject: [String: [Int]] = [:]
        for (i, item) in list.enumerated() {
            let acct = item.accountID.uuidString
            for id in threadIDs(item) {
                let key = acct + "|" + id
                if let j = owner[key] { union(i, j) } else { owner[key] = i }
            }
            let subject = threadSubject(item.subject)
            if subject.count > 3 { bySubject[acct + "|" + subject, default: []].append(i) }
        }
        // Samme emne kobler bare svar som mangler referanser (Outlook o.l.), og aldri en ny e-post som er nyere enn
        // svarene: før ble en ny utsendelse med samme emne lagt nederst i den gamle samtalen (Tor 21.12.2026,
        // «[Test] God jul fra Osloforeningen»). Svar med In-Reply-To/References kobles via ID-ene over.
        for (_, idx) in bySubject where idx.count > 1 && idx.contains(where: { isReply(list[$0].subject) }) {
            for i in idx where isReply(list[i].subject) && utenReferanser(list[i]) {
                // Nærmeste eldre e-post med samme emne (helst den opprinnelige, ikke-svar)
                let eldre = idx.filter { $0 != i && list[$0].date <= list[i].date }
                let mål = eldre.filter { !isReply(list[$0].subject) }.max { list[$0].date < list[$1].date }
                    ?? eldre.max { list[$0].date < list[$1].date }
                    ?? idx.first { $0 != i }
                if let mål { union(mål, i) }
            }
        }
        // Svar på møteinvitasjoner (Tor 16.12.2026: seks «Tentative: Styremøte» fra samme person ble seks rader):
        // alle svar fra samme avsender samme dag blir én rad. Bare samtaler som består av svar alene slås sammen,
        // så et svar i en ekte e-postsamtale blir der det er.
        var bareSvar: [Int: Bool] = [:]
        for (i, item) in list.enumerated() {
            let r = find(i)
            bareSvar[r] = (bareSvar[r] ?? true) && kalenderSvar(item) != nil && !item.fraMeg
        }
        var svarGruppe: [String: Int] = [:]
        for (i, item) in list.enumerated() where bareSvar[find(i)] == true {
            let dag = Calendar.current.startOfDay(for: item.date).timeIntervalSince1970
            let nokkel = item.accountID.uuidString + "|" + item.senderAddress.lowercased() + "|\(Int(dag))"
            if let j = svarGruppe[nokkel] { union(j, i) } else { svarGruppe[nokkel] = i }
        }
        var groups: [Int: [MailItem]] = [:]
        var order: [Int] = []
        for (i, item) in list.enumerated() {
            let r = find(i)
            if groups[r] == nil { order.append(r) }
            groups[r, default: []].append(item)
        }
        var rows: [MailItem] = []
        var members: [String: [MailItem]] = [:]
        for r in order {
            var group = groups[r]!.sorted { $0.date > $1.date }
            // Samme e-post i flere mapper (Gmail) teller én gang
            var seen = Set<String>()
            group = group.filter { seen.insert($0.info.messageId?.description ?? $0.id).inserted }
            // Reaksjoner står ikke øverst – raden viser e-posten det ble reagert på, med reaksjonen
            // som forhåndsvisning (Tor 6.12.2026)
            var top = group.first(where: { !Reaksjon.erReaksjon($0) }) ?? group[0]
            if let nyeste = group.first, nyeste.id != top.id, Reaksjon.erReaksjon(nyeste), nyeste.date > top.date {
                let hvem = MailItem.egneAdresser.contains(nyeste.senderAddress.lowercased()) ? "Du" : nyeste.senderName
                top.preview = hvem + " " + (nyeste.preview.map { $0.prefix(1).lowercased() + $0.dropFirst() } ?? "reagerte")
            }
            // Ulest hvis noe i samtalen er ulest, festet hvis noe er festet
            top.isSeen = group.allSatisfy(\.isSeen)
            top.isFlagged = group.contains(where: \.isFlagged)
            rows.append(top)
            if group.count > 1 { members[top.id] = group }
        }
        return (rows.sorted { $0.date > $1.date }, members)
    }

    /// Svar på en møteinvitasjon: emnet sier svaret, og e-posten har en kalenderdel (.ics / text/calendar).
    /// Bare emnet holdt ikke – vanlige e-poster som begynner med «Godtatt:» ble gruppert som møtesvar.
    static func kalenderSvar(_ item: MailItem) -> (svar: Invitation.Response, tittel: String)? {
        guard let svar = kalenderSvar(item.subject) else { return nil }
        let harKalender = item.info.parts.contains {
            $0.contentType.lowercased().hasPrefix("text/calendar") || ($0.filename ?? "").lowercased().hasSuffix(".ics")
        }
        return harKalender ? svar : nil
    }

    /// Svar på en møteinvitasjon ut fra emnet («Tentative: Styremøte», «Godtatt: …», «Avslått: …»)
    static func kalenderSvar(_ emne: String) -> (svar: Invitation.Response, tittel: String)? {
        let s = emne.trimmingCharacters(in: .whitespaces)
        let l = s.lowercased()
        let prefiks: [(String, Invitation.Response)] = [
            ("accepted:", .accepted), ("godtatt:", .accepted), ("akseptert:", .accepted),
            ("tentatively accepted:", .tentative), ("tentative:", .tentative), ("foreløpig godtatt:", .tentative),
            ("foreløpig:", .tentative), ("kanskje:", .tentative),
            ("declined:", .declined), ("avslått:", .declined), ("avvist:", .declined)
        ]
        for (p, svar) in prefiks where l.hasPrefix(p) {
            let tittel = s.dropFirst(p.count).trimmingCharacters(in: .whitespaces)
            return (svar, tittel.isEmpty ? "møte" : tittel)
        }
        return nil
    }

    /// Raden for flere svar fra samme person (Tor 16.12.2026): «Kanskje på 6 møter» og møtene i linja under.
    /// nil når raden ikke bare er svar på invitasjoner.
    static func svarOppsummering(_ gruppe: [MailItem]) -> (tittel: String, linje: String)? {
        guard gruppe.count > 1 else { return nil }
        let svar = gruppe.compactMap { kalenderSvar($0) }
        guard svar.count == gruppe.count else { return nil }
        let n = svar.count
        var tall: [Invitation.Response: Int] = [:]
        for s in svar { tall[s.svar, default: 0] += 1 }
        let tittel: String
        if tall.count == 1, let eneste = tall.keys.first {
            switch eneste {
            case .accepted: tittel = "Ja til \(n) møter"
            case .tentative: tittel = "Kanskje på \(n) møter"
            case .declined: tittel = "Nei til \(n) møter"
            }
        } else {
            let deler = [(Invitation.Response.accepted, "ja"), (.tentative, "kanskje"), (.declined, "nei")]
                .compactMap { r, ord in tall[r].map { "\($0) \(ord)" } }
            tittel = "Svar på \(n) møter: " + deler.joined(separator: ", ")
        }
        var rekkefolge: [String] = []
        var antall: [String: Int] = [:]
        for s in svar.reversed() {
            if antall[s.tittel] == nil { rekkefolge.append(s.tittel) }
            antall[s.tittel, default: 0] += 1
        }
        let linje = rekkefolge.map { t in antall[t]! > 1 ? "\(t) (\(antall[t]!))" : t }.joined(separator: " · ")
        return (tittel, linje)
    }

    /// Svar uten In-Reply-To/References (Outlook, enkelte mobilprogram) – de kan bare kobles via emnet
    private static func utenReferanser(_ item: MailItem) -> Bool {
        item.info.inReplyTo == nil && (item.info.references ?? []).isEmpty
    }

    /// Hører to e-poster med samme emne til samme samtale? Bare når et svar mangler referanser, og aldri når den
    /// som ikke er et svar, er nyere enn svaret – da er det en ny e-post (Tor 21.12.2026)
    static func emneKobling(_ a: MailItem, _ b: MailItem) -> Bool {
        let ra = isReply(a.subject), rb = isReply(b.subject)
        guard ra || rb else { return false }
        if ra && rb { return utenReferanser(a) || utenReferanser(b) }
        let (svar, ny) = ra ? (a, b) : (b, a)
        return utenReferanser(svar) && ny.date <= svar.date
    }

    private static func threadIDs(_ item: MailItem) -> Set<String> {
        var ids = Set((item.info.references ?? []).map(\.description))
        if let id = item.info.messageId?.description { ids.insert(id) }
        if let id = item.info.inReplyTo?.description { ids.insert(id) }
        return ids
    }

    private static let replyPrefix = try! NSRegularExpression(pattern: "^\\s*((re|sv|svar|aw|vs|fw|fwd|wg)\\s*(\\[\\d+\\])?\\s*:\\s*)+", options: .caseInsensitive)

    static func isForward(_ subject: String) -> Bool {
        let s = subject.trimmingCharacters(in: .whitespaces).lowercased()
        return ["vs:", "fw:", "fwd:", "wg:", "videresend:"].contains { s.hasPrefix($0) }
    }

    /// Begge huskes per emnetekst – samtaleutregningen spør om det samme emnet mange ganger (yt-brev-01)

    static func isReply(_ subject: String) -> Bool {
        erSvarHusk.verdi(subject) {
            replyPrefix.firstMatch(in: subject, range: NSRange(subject.startIndex..., in: subject)) != nil ? "1" : ""
        } == "1"
    }

    static func threadSubject(_ subject: String) -> String {
        samtaleEmneHusk.verdi(subject) {
            let range = NSRange(subject.startIndex..., in: subject)
            return replyPrefix.stringByReplacingMatches(in: subject, range: range, withTemplate: "")
                .trimmingCharacters(in: .whitespaces).lowercased()
        }
    }
    private static let erSvarHusk = Husk()
    private static let samtaleEmneHusk = Husk()

    // MARK: Utsett

    func snooze(_ item: MailItem, until date: Date) {
        for m in utsettGruppe(item) { snoozed[m.id] = date }
        saveSnoozed()
        NotificationManager.shared.scheduleSnoozeReturn(item, at: date)
    }

    func unsnooze(_ item: MailItem) {
        for m in utsettGruppe(item) { snoozed[m.id] = nil }
        snoozed[item.id] = nil
        saveSnoozed()
        NotificationManager.shared.cancelSnoozeReturn(item)
    }

    /// Når én e-post forsvinner (arkivert/slettet): bare den mister utsettelsen, resten av samtalen sover videre
    private func fjernUtsettelse(_ item: MailItem) {
        snoozed[item.id] = nil
        saveSnoozed()
        NotificationManager.shared.cancelSnoozeReturn(item)
    }

    /// Utsett gjelder hele raden (Tor 11.12.2026): samtalen og alle kopier av e-posten med samme
    /// Message-ID, også i andre kontoer og mapper. Før ble bare én kopi utsatt, og en annen kopi
    /// (eller en annen e-post i samtalen) ble liggende i innboksen.
    private func utsettGruppe(_ item: MailItem) -> [MailItem] {
        let samtale = thread(for: item)
        let mids = Set((samtale + [item]).compactMap { $0.info.messageId?.description }.filter { !$0.isEmpty })
        let pool = items + folderItems.values.flatMap { $0 }
        var ut: [String: MailItem] = [item.id: item]
        for m in samtale { ut[m.id] = m }
        for m in pool where ut[m.id] == nil {
            if let mid = m.info.messageId?.description, mids.contains(mid) { ut[m.id] = m }
        }
        return Array(ut.values)
    }

    func snoozeDate(for item: MailItem) -> Date? {
        guard let d = snoozed[item.id], d > Date() else { return nil }
        return d
    }

    /// Fjerner utløpte utsettelser (kalles ved oppdatering)
    private func wakeSnoozed() {
        let now = Date()
        let before = snoozed.count
        // Det som våkner, hentes fortsatt selv om det er eldre enn de 60 nyeste i innboksen (gk-brev-29)
        for (id, når) in snoozed where når <= now { vekket[id] = now }
        snoozed = snoozed.filter { $0.value > now }
        if snoozed.count != before { saveSnoozed(); lagreVekket() }
    }

    /// Utsatt e-post som har våknet (id → når), så den hentes selv om den ikke er blant de 60 nyeste
    private var vekket: [String: Date] = (UserDefaults.standard.dictionary(forKey: "brev.snoozed.vekket") as? [String: Date]) ?? [:]

    private func lagreVekket() { UserDefaults.standard.set(vekket, forKey: "brev.snoozed.vekket") }

    /// UID-ene i innboksen per konto som skal hentes i tillegg til de 60 nyeste: utsatt og nylig vekket e-post
    private func ekstraUIDer() -> [UUID: [UInt32]] {
        var ut: [UUID: [UInt32]] = [:]
        for id in Set(snoozed.keys).union(vekket.keys) {
            // Innboks-ID er «<konto-UUID>-<uid>» (UUID-en har 36 tegn)
            guard id.count > 37, let konto = UUID(uuidString: String(id.prefix(36))),
                  let uid = UInt32(id.dropFirst(37)) else { continue }
            ut[konto, default: []].append(uid)
        }
        return ut
    }

    /// Vekket e-post som ikke lenger ligger i innboksen (arkivert et annet sted), eller som våknet for over
    /// 30 dager siden, hentes ikke lenger ekstra
    private func ryddVekket(_ hentet: [MailItem], kontoer: Set<UUID>) {
        guard !vekket.isEmpty else { return }
        let finnes = Set(hentet.map(\.id))
        let grense = Date().addingTimeInterval(-30 * 24 * 3600)
        let før = vekket.count
        vekket = vekket.filter { id, når in
            guard når > grense else { return false }
            guard let konto = UUID(uuidString: String(id.prefix(36))), kontoer.contains(konto) else { return true }
            return finnes.contains(id)
        }
        if vekket.count != før { lagreVekket() }
    }

    private static let snoozeKey = "brev.snoozed"

    private static func loadSnoozed() -> [String: Date] {
        guard let data = UserDefaults.standard.data(forKey: snoozeKey),
              let map = try? JSONDecoder().decode([String: Date].self, from: data) else { return [:] }
        return map
    }

    private func saveSnoozed() {
        if let data = try? JSONEncoder().encode(snoozed) { UserDefaults.standard.set(data, forKey: Self.snoozeKey) }
    }

    // MARK: Tjenester

    /// Gmail-tråd per e-post i innboksen (nøkkel: MailItem.id), til koblingen mot gjøremål
    private(set) var gmailThreads: [String: String] = [:]

    func loadGmailThreads(for items: [MailItem]) async -> [String: String] {
        let byAccount = Dictionary(grouping: items.filter { $0.folder == "INBOX" && gmailThreads[$0.id] == nil },
                                   by: \.accountID)
        for (accountID, list) in byAccount {
            guard let account = accounts.account(accountID) else { continue }
            if let found = try? await service(for: account).gmailThreadIDs(uids: list.prefix(80).map(\.uid)) {
                for item in list { if let thr = found[item.uid] { gmailThreads[item.id] = thr } }
            }
        }
        return gmailThreads
    }

    /// Mac-en har sovet: forbindelsene er døde selv om de ser åpne ut, og første kall ville hengt til
    /// tidsgrensen. Koble fra alle og hent innboksen med en gang (Tor 7.12.2026: langt bak om morgenen).
    func etterDvale() async {
        for svc in services.values { await svc.disconnect() }
        await refresh()
    }

    func service(for account: Account) -> MailService {
        if let existing = services[account.id], existing.account == account {
            return existing
        }
        if let old = services[account.id] { Task { await old.disconnect() } }
        let fresh = MailService(account: account)
        services[account.id] = fresh
        return fresh
    }

    private func service(_ accountID: UUID) -> MailService? {
        accounts.account(accountID).map { service(for: $0) }
    }

    /// Google-innloggingen til kontoen har gått ut: linja i innboksen får «Logg inn» (25.12.2026)
    func googleUtlopt(_ accountID: UUID) -> Bool {
        accounts.account(accountID)?.usesGoogleLogin == true
            && accountErrors[accountID] == GoogleAuth.oppsett.utgattTekst
    }

    /// «Logg inn» i linja: logger inn riktig konto og henter e-posten igjen
    func loggInnGoogle(_ accountID: UUID) async {
        guard let account = accounts.account(accountID) else { return }
        do {
            let result = try await GoogleAuth.signIn(hint: account.email)
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            reset(account.id)
            await refresh()
        } catch GoogleAuthError.cancelled {
            // lukket vinduet
        } catch {
            meldFeil("Fikk ikke logget inn \(account.label): " + Self.describe(error)) { [weak self] in
                await self?.loggInnGoogle(accountID)
            }
        }
    }

    /// Kalles når en konto er endret eller slettet
    func reset(_ accountID: UUID) {
        if let old = services.removeValue(forKey: accountID) { Task { await old.disconnect() } }
        accountErrors[accountID] = nil
        folderCache[accountID] = nil
        glemSøk(accountID)
        if accounts.account(accountID) == nil {
            // Kontoen er slettet: alt den hadde i søkeindeksen slettes også
            let igjen = Set(accounts.accounts.map(\.id)), indeks = self.indeks
            Task { await indeks.behold(kontoer: igjen) }
            searchCache = [:]
            searchResults.removeAll { $0.accountID == accountID }
            stand = Søkestand()
            oppdaterFlere()
            items.removeAll { $0.accountID == accountID }
            if scope == .account(accountID) { scope = .all }
        }
    }

    /// Søkets og indeksens egne tilkoblinger til kontoen
    private func glemSøk(_ accountID: UUID) {
        if let t = søkTjenester.removeValue(forKey: accountID) { Task { await t.disconnect() } }
        if let g = gmailSøk.removeValue(forKey: accountID)?.søk { Task { await g.kobleFra() } }
        Task { await Indeksbygger.delt.glem(accountID) }
    }

    /// Pauser en konto: kobler fra og fjerner e-posten fra appen (ingenting slettes på serveren)
    func pause(_ accountID: UUID) {
        items.removeAll { $0.accountID == accountID }
        for folder in folderItems.keys { folderItems[folder]?.removeAll { $0.accountID == accountID } }
        bodies = bodies.filter { !$0.key.hasPrefix(accountID.uuidString) }
        accountErrors[accountID] = nil
        if accountFilter == accountID { accountFilter = nil }
        glemSøk(accountID)
        if let old = services.removeValue(forKey: accountID) { Task { await old.disconnect() } }
    }

    /// Skjuler innboksen til en konto (e-posten fjernes fra lista, Sendt/Kladd beholdes)
    /// (Fra 2.12.2026 skjules bare dubletter, så lista hentes på nytt i stedet for å tømmes)
    func hideInbox(_ accountID: UUID) {
        Task { await refresh() }
    }

    // MARK: Sende med angre

    struct PendingSend: Identifiable {
        let id = UUID()
        let entryID: UUID
        let context: ComposeContext
        let deadline: Date
    }

    /// E-post som venter på å bli sendt (angre-boblen nederst)
    @Published private(set) var pendingSend: PendingSend?
    /// Skrivevindu som skal åpnes igjen (etter «Angre» eller feil ved sending)
    @Published var reopenCompose: ComposeContext?
    /// Boblen etter at skrivevinduet er lukket: «Kladd lagret · Forkast» og «Kladd forkastet · Angre»
    /// (Tor 20.12.2026, iPhone og Mac)
    @Published var kladdAngre: Angring?

    /// Lukk i skrivevinduet med tekst: kladden ligger trygt på enheten med en gang, og boblen sier
    /// «Kladd lagret» med «Forkast». Til serveren går den når boblen er borte (ikke forkastet).
    func kladdLukket(_ kopi: ComposeContext, email: Email, accountID: UUID,
                     gjenapne: @escaping @MainActor (ComposeContext) -> Void) {
        let key = kopi.draftKey
        let lukking = UUID()
        sisteLukking[key] = lukking
        // I bakgrunnen (kontrollsum av vedleggene og skriving): Lukk hang med flere bilder (gk-brev-1-11).
        // LocalDrafts har sin egen kø, så kladden er skrevet før den lagres på serveren 6,5 s senere.
        LocalDrafts.lagreIBakgrunnen(kopi)
        final class Flagg { var forkastet = false }
        let f = Flagg()
        kladdAngre = Angring(tekst: "Kladd lagret", fjernet: [], tilbake: { [weak self] in
            f.forkastet = true
            self?.kladdForkastet(kopi, gjenapne: gjenapne)
        }, knapp: "Forkast")
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6.5))
            guard let self, !f.forkastet else { return }
            // Åpnet igjen fra Kladd mens boblen sto: det vinduet lagrer selv. Før ble det en ekstra kladd ved siden av, som
            // sto igjen etter at e-posten var sendt. Også når det alt er lukket igjen: da gjelder den lukkingen, ellers ble
            // den gamle teksten lagret og den nye slettet fra enheten (kontroll 22.12.2026)
            guard self.sisteLukking[key] == lukking else { return }
            self.sisteLukking[key] = nil
            // Tatt over, sendt eller forkastet på den andre enheten, og ikke endret her: ikke legg den tilbake (fe-brev-04)
            if await self.kladdTattOver(kopi) {
                LocalDrafts.remove(key)
                return
            }
            await self.saveDraft(email, from: accountID, replacing: kopi.serverDraft, localKey: key)
        }
    }

    /// Siste lukking av hver kladd som ikke er lagret på serveren ennå. Tas bort når kladden åpnes igjen.
    private var sisteLukking: [UUID: UUID] = [:]

    /// Forkast (søppelbøtta i skrivevinduet eller «Forkast» i boblen): «Kladd forkastet · Angre».
    /// Kladden på serveren slettes først når boblen er borte; Angre åpner skrivevinduet igjen.
    func kladdForkastet(_ kopi: ComposeContext, gjenapne: @escaping @MainActor (ComposeContext) -> Void) {
        LocalDrafts.remove(kopi.draftKey)
        final class Flagg { var angret = false }
        let f = Flagg()
        kladdAngre = Angring(tekst: "Kladd forkastet", fjernet: [], tilbake: {
            f.angret = true
            gjenapne(kopi)
        })
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(6.5))
            guard let self, !f.angret else { return }
            await self.slettLiveKladd(kopi.draftKey.uuidString)
            guard let old = kopi.serverDraft else { return }
            await self.deleteDraft(old)
        }
    }

    /// Legger e-posten i utboksen på telefonen med en gang (med «send etter» = angrefristen), så den
    /// sendes selv om appen legges ned eller drepes i angre-fasen. Angre tar den ut igjen.
    func queueSend(_ email: Email, from accountID: UUID, context: ComposeContext, at sendAt: Date? = nil) {
        if let earlier = pendingSend {
            pendingSend = nil
            sendNow(earlier.entryID)
        }
        // Vedleggene skrives til disk utenfor hovedtråden: med flere bilder hang hele appen
        // et øyeblikk når du trykket Send (Tor 8.12.2026, Mac)
        let draftUID = context.serverDraft?.uid ?? context.draft?.uid
        let draftFolder = context.serverDraft?.folder ?? context.draft?.folder
        // Utkast fra Claude: telleren på KI-knappen går ned med en gang (Tor 18.12.2026)
        // Raden følger utkastet (claudeRad), ikke kladdens UID – den byttes når kladden synkes mens du skriver (fe-brev-05)
        let fraClaude: Bool
        if let rad = context.claudeRad {
            ClaudeUtkastStore.shared.sendes(rad: rad)
            fraClaude = true
        } else {
            fraClaude = ClaudeUtkastStore.shared.sendes(konto: context.serverDraft?.accountID ?? context.draft?.accountID ?? accountID,
                                                        uid: draftUID, mappe: draftFolder)
        }
        skriverUtboks += 1
        Task {
            defer { skriverUtboks -= 1 }
            var entry = await Task.detached(priority: .userInitiated) {
                OutboxEntry(email, accountID: accountID, draft: nil)
            }.value
            entry.draftUID = draftUID
            entry.draftFolder = draftFolder
            if fraClaude { entry.fraClaude = true }
            leggIUtboks(entry, context: context, at: sendAt)
        }
    }

    /// «Send og arkiver»: samtalen går ut av lista med en gang Tor trykker (Tor 21.12.2026: «det tok flere
    /// sekunder før den forsvant»). Selve arkiveringen skjer fortsatt først når svaret er levert (gj-b08-05),
    /// så Angre eller en sendefeil får samtalen tilbake i lista.
    var skjultSendOgArkiver: Set<String> {
        var ider = arkiveresNa
        for e in outbox where e.lastError == nil && e.delivered != true {
            ider.formUnion(e.arkiverEtter ?? [])
        }
        return ider
    }
    /// Levert og på vei til arkivet – skjult til arkiveringen har tatt dem ut av lista
    @Published private var arkiveresNa: Set<String> = []

    /// E-post som er på vei inn i utboksen (vedleggene skrives), så appen ikke legges ned før de er lagret
    private var skriverUtboks = 0

    private func leggIUtboks(_ entry: OutboxEntry, context: ComposeContext, at sendAt: Date?) {
        var entry = entry
        let accountID = entry.accountID
        let delay = settings.undoSendSeconds
        entry.completesTaskID = context.completeTaskID
        entry.liveKladd = context.draftKey.uuidString
        // Påminn meg hvis ingen svarer (Tor 2.12.2026)
        if let due = context.followUp, let mid = entry.messageID {
            let first = entry.recipients.first
            OppfolgingStore.shared.add(Oppfolging(messageID: mid, accountID: accountID, subject: entry.subject,
                                                  to: first.map { NameBook.display($0) } ?? "mottakeren",
                                                  toAddress: first?.address ?? "", due: due))
        }
        // Send og arkiver: samtalen du svarte på, går ut av innboksen (Tor 2.12.2026) – når e-posten er
        // levert (markDelivered), så Angre/Rediger/feil ikke lar samtalen stå arkivert (gj-b08-05)
        if context.archiveAfterSend, let original = context.replyItem {
            // Hele samtalen, også når du svarte på en e-post som ikke ligger i innboksen (Sendt, Arkiv, en eldre
            // e-post i tråden) – før ble da ingenting arkivert (Tor 17.12.2026). Den du svarte på er alltid med,
            // så samtalen kan finnes på nytt når svaret er levert.
            let samtale = samtale(for: original)
            entry.arkiverEtter = [original.id] + samtale.filter { $0.folder == "INBOX" && $0.id != original.id }.map(\.id)
        }
        // Send senere: ligger i Utboks til tidspunktet, uten angreboble
        if let sendAt, sendAt > Date() {
            entry.sendAfter = sendAt
            entry.scheduled = true
            outbox.append(entry)
            OutboxEntry.saveAll(outbox)
            Task { await NotificationManager.shared.scheduleOutboxReminder(entry) }
            // Serveren sender på tidspunktet, også når telefonen sover. Går ikke opplastingen
            // (uten nett eller uten innlogging), sender telefonen selv som før.
            Task { await uploadScheduled(entry.id) }
            scheduledSendWakeup(entry)
            return
        }
        entry.sendAfter = delay > 0 ? Date().addingTimeInterval(Double(delay)) : nil
        outbox.append(entry)
        OutboxEntry.saveAll(outbox)
        Task { await NotificationManager.shared.scheduleOutboxReminder(entry) }
        guard delay > 0 else {
            Task { await send(entry.id) }
            return
        }
        let pending = PendingSend(entryID: entry.id, context: context, deadline: entry.sendAfter!)
        pendingSend = pending
        Task {
            try? await Task.sleep(for: .seconds(delay))
            guard pendingSend?.id == pending.id else { return }   // angret eller allerede sendt
            pendingSend = nil
            await send(entry.id)
        }
    }

    /// Mens Brev er åpent: send i det øyeblikket tidspunktet kommer
    private func scheduledSendWakeup(_ entry: OutboxEntry) {
        guard let at = entry.sendAfter else { return }
        Task {
            try? await Task.sleep(for: .seconds(max(0, at.timeIntervalSinceNow) + 0.5))
            if outbox.contains(where: { $0.id == entry.id }) { await flushOutbox() }
        }
    }

    /// Når appen starter: vekk de planlagte som ligger i utboksen
    func wakeScheduledSends() {
        for entry in outbox where entry.scheduled == true { scheduledSendWakeup(entry) }
    }

    func undoSend() {
        guard let pending = pendingSend else { return }
        pendingSend = nil
        removeFromOutbox(pending.entryID)
        let c = pending.context
        if let rad = c.claudeRad { ClaudeUtkastStore.shared.angretSending(rad: rad) }
        ClaudeUtkastStore.shared.angretSending(konto: c.serverDraft?.accountID ?? c.draft?.accountID ?? UUID(),
                                               uid: c.serverDraft?.uid ?? c.draft?.uid,
                                               mappe: c.serverDraft?.folder ?? c.draft?.folder)
        reopenCompose = pending.context
    }

    /// Hopp over resten av angrefristen
    private func sendNow(_ id: UUID) {
        if let index = outbox.firstIndex(where: { $0.id == id }) {
            outbox[index].sendAfter = nil
            OutboxEntry.saveAll(outbox)
        }
        Task { await send(id) }
    }

    #if os(iOS)
    /// Når appen legges ned: be iOS om litt tid, vent ut angrefristen og send (og utfør køen)
    /// `etterpå` kjøres når utboksen og køen er tatt (eller med en gang når det ikke er noe å sende) – der kobles
    /// IMAP fra. Før ble forbindelsene koblet fra samtidig med at sendingen startet, midt i kopien til Sendt og
    /// arkiveringene i køen.
    func finishBeforeSuspend(etterpå: @escaping @MainActor () async -> Void = {}) {
        guard !outbox.isEmpty || !pendingActions.isEmpty || skriverUtboks > 0 || !utboksAvbrytes.isEmpty else {
            Task { await etterpå() }
            return
        }
        var task: UIBackgroundTaskIdentifier = .invalid
        task = UIApplication.shared.beginBackgroundTask(withName: "Send e-post") {
            UIApplication.shared.endBackgroundTask(task)
        }
        Task {
            for _ in 0..<50 where skriverUtboks > 0 { try? await Task.sleep(for: .milliseconds(100)) }
            let last = (outbox.compactMap(\.sendAfter) + pendingActions.compactMap(\.notBefore)).max() ?? Date()
            // iOS gir bare ca. 30 sekunder. Brukte vi nesten alt på angrefristen, ble appen frosset midt i sendingen
            // og forbindelsen til Gmail stengt («Socket is not connected», Tor 9.12.2026). Spar minst 20 s til selve sendingen.
            let igjen = UIApplication.shared.backgroundTimeRemaining
            let wait = min(25, max(0, last.timeIntervalSinceNow + 0.3), max(0, igjen - 20))
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            if let pending = pendingSend, pending.deadline <= Date() { pendingSend = nil }
            // Angrefristen er ikke ute ennå, men tiden fra iOS er det snart: send nå (boblen synes uansett ikke i bakgrunnen)
            if let pending = pendingSend, pending.deadline > Date() {
                pendingSend = nil
                if let index = outbox.firstIndex(where: { $0.id == pending.entryID }) {
                    outbox[index].sendAfter = nil
                    OutboxEntry.saveAll(outbox)
                }
            }
            await flushOutbox()
            // Falt forbindelsen? Prøv én gang til mens iOS fortsatt gir tid
            if outbox.contains(where: { $0.isReady && $0.delivered != true && $0.lastError == SendeFeil.mistetForbindelsen }),
               UIApplication.shared.backgroundTimeRemaining > 10 {
                try? await Task.sleep(for: .seconds(2))
                await flushOutbox()
            }
            await etterpå()
            UIApplication.shared.endBackgroundTask(task)
        }
    }
    #endif

    // MARK: Utboks

    /// E-post som venter på å bli sendt (uten nett eller etter feil)
    @Published private(set) var outbox: [OutboxEntry] = OutboxEntry.loadAll()
    private var sending: Set<UUID> = []
    /// Når siste sendeforsøk feilet (se `send`)
    private var sistFeilet: [UUID: Date] = [:]
    private var retryScheduled = false
    private var pathMonitor: NWPathMonitor?

    /// Sender alt som er klart i utboksen og utfører ventende arkiver/slett/flytt
    /// (når nettet kommer tilbake, appen åpnes, hvert minutt, eller i bakgrunnen)
    func flushOutbox() async {
        // Slettet fra Utboks, men ikke stoppet på serveren ennå: det haster mest, ellers sender serveren den (fe-brev-01)
        if !utboksAvbrytes.isEmpty { await fullførAvbrytinger() }
        // E-post som skal sendes, går først: når telefonen låses rett etter Send, gir iOS bare noen sekunder,
        // og før sto sendingen sist etter kø, kladder og planlagte (feiljakt gk-brev-28)
        for entry in outbox where entry.isReady && entry.id != pendingSend?.entryID && entry.serverID == nil && entry.holdt != true {
            guard await ikkeHosServeren(entry) else { continue }
            await send(entry.id)
        }
        await Feillogg.sendLagrede()   // feilmeldinger som ble lagret uten nett
        await flushKontingentKø()
        await PoengStore.shared.hukAvKøen()   // gjøremål som ikke ble huket av uten nett (feiljakt b09-07)
        await flushMerkeKø()
        await flushActions()
        await flushLocalDrafts()
        if !liveSlettes.isEmpty { await fullførLiveSletting() }
        // Planlagte: last opp dem som ikke kom opp, og hent status for dem serveren har
        for entry in outbox where entry.scheduled == true && entry.serverID == nil && !entry.isReady {
            await uploadScheduled(entry.id)
        }
        await syncScheduled()
        await syncPlanlagtAndre()
        // Planlagte som ble klare mens resten pågikk (send hopper over det som alt sendes eller er sendt)
        for entry in outbox where entry.isReady && entry.id != pendingSend?.entryID && entry.serverID == nil && entry.holdt != true {
            guard await ikkeHosServeren(entry) else { continue }
            await send(entry.id)
        }
    }

    /// «Send senere» der opplastingen til brev_planlagt ble startet, men svaret forsvant: raden kan ligge på
    /// serveren, som da sender den selv. Sjekk først, ellers sender både telefonen og serveren
    /// (feiljakt 2026-12-13-brev-sendsenere-dobbel). false = la være å sende fra telefonen nå.
    private func ikkeHosServeren(_ entry: OutboxEntry) async -> Bool {
        // Slik den er NÅ: lista i flushOutbox er fra før de andre sendingene, og opplastingen kan ha startet eller blitt ferdig
        let id = entry.id
        guard let naa = outbox.first(where: { $0.id == id }), naa.serverID == nil,
              !lasterOppPlanlagt.contains(id) else { return false }
        guard naa.scheduled == true, naa.startet == true, let mid = naa.messageID else { return true }
        let funnet: UUID?
        do { funnet = try await PlanlagtAPI.finn(messageID: mid, medSendte: true) } catch {
            // Vet ikke: prøv igjen senere, aldri send blindt. Mangler innloggingen, får Tor vite hvorfor den blir liggende.
            let utenInnlogging: Bool
            switch error as? PushAPI.Feil {
            case .ikkeInnlogget?: utenInnlogging = true
            case .http(let kode)? where kode == 401 || kode == 403: utenInnlogging = true
            default: utenInnlogging = false
            }
            if utenInnlogging, let i = outbox.firstIndex(where: { $0.id == entry.id }) {
                let tekst = "Logg inn i gjørelista, så kan Brev sjekke om e-posten alt er sendt"
                if outbox[i].lastError != tekst {
                    outbox[i].lastError = tekst
                    OutboxEntry.saveAll(outbox)
                }
            }
            return false
        }
        guard let funnet else { return true }
        if let i = outbox.firstIndex(where: { $0.id == entry.id }) {
            outbox[i].serverID = funnet
            outbox[i].lastError = nil
            OutboxEntry.saveAll(outbox)
        }
        NotificationManager.shared.cancelOutboxReminder(entry.id)
        return false
    }

    // MARK: Send senere fra serveren (Tor 2.12.2026)

    /// Legger e-posten i brev_planlagt; brev-push sender den når tidspunktet kommer
    /// Planlagte som lastes opp akkurat nå: hindrer at queueSend og flushOutbox laster opp samme e-post to ganger
    private var lasterOppPlanlagt: Set<UUID> = []

    private func uploadScheduled(_ id: UUID) async {
        guard !lasterOppPlanlagt.contains(id) else { return }
        lasterOppPlanlagt.insert(id)
        defer { lasterOppPlanlagt.remove(id) }
        guard let entry = outbox.first(where: { $0.id == id }), entry.serverID == nil,
              let at = entry.sendAfter, let account = accounts.account(entry.accountID) else { return }
        let email = entry.email
        let envelope = (entry.recipients + entry.cc + entry.bcc).map(\.address)
        // Et tidligere forsøk kan ha kommet fram selv om svaret forsvant: bruk raden som alt venter (gj-25)
        if entry.startet == true, let mid = entry.messageID {
            let funnet: UUID?
            do { funnet = try await PlanlagtAPI.finn(messageID: mid) } catch { return }   // vet ikke: prøv igjen senere
            if let funnet {
                if let i = outbox.firstIndex(where: { $0.id == id }) {
                    outbox[i].serverID = funnet
                    outbox[i].lastError = nil
                    OutboxEntry.saveAll(outbox)
                }
                NotificationManager.shared.cancelOutboxReminder(id)
                return
            }
        }
        if let i = outbox.firstIndex(where: { $0.id == id }), outbox[i].startet != true {
            outbox[i].startet = true
            OutboxEntry.saveAll(outbox)
        }
        do {
            let serverID = try await PlanlagtAPI.lastOpp(
                konto: account.id, sendAt: at, smtpHost: account.smtpHost, smtpPort: account.smtpPort,
                fra: entry.sender.address, mottakere: envelope, raw: email.constructContent(),
                messageID: entry.messageID, emne: entry.subject, lagreSendt: !account.serverSavesSent,
                pakke: entry.planlagtPakke)
            if let i = outbox.firstIndex(where: { $0.id == id }) {
                outbox[i].serverID = serverID
                outbox[i].lastError = nil
                OutboxEntry.saveAll(outbox)
            } else {
                // Slettet fra Utboks mens opplastingen gikk: stopp raden som nettopp ble laget (fe-brev-01)
                utboksAvbrytes.removeAll { $0.id == id }
                utboksAvbrytes.append(UtboksAvbryting(id: id, serverID: serverID, messageID: entry.messageID,
                                                      emne: entry.subject, sendes: at))
                UtboksAvbryting.saveAll(utboksAvbrytes)
            }
            // Serveren sender og varsler selv («Sendt»): ingen «ikke sendt»-påminnelse fra telefonen
            NotificationManager.shared.cancelOutboxReminder(id)
        } catch {
            // Telefonen sender selv når tidspunktet kommer
        }
        // Tidspunktet passerte mens den ble lastet opp: telefonen ventet på dette og må få ny sjanse
        if let e = outbox.first(where: { $0.id == id }), e.serverID == nil, e.isReady { scheduleRetry() }
        // Ble e-posten slettet mens opplastingen gikk, ventet avbrytingen på at den ble ferdig
        if utboksAvbrytes.contains(where: { $0.id == id }) {
            Task { @MainActor [weak self] in await self?.fullførAvbrytinger() }
        }
    }

    /// Henter status for planlagte på serveren: sendt → ut av Utboks, feil → vises i rødt
    func syncScheduled() async {
        let ids = outbox.compactMap(\.serverID)
        guard !ids.isEmpty, let statuses = try? await PlanlagtAPI.status(ids) else { return }
        for s in statuses {
            guard let entry = outbox.first(where: { $0.serverID == s.id }) else { continue }
            switch s.status {
            case "sendt":
                markDelivered(entry.id)
                removeFromOutbox(entry.id, cancelServer: false)
                if let uid = entry.draftUID, let folder = entry.draftFolder, let svc = service(entry.accountID) {
                    try? await svc.deleteDraft(uid, in: folder)
                }
                folderItems[.sent] = nil
            case "feil":
                if let i = outbox.firstIndex(where: { $0.id == entry.id }) {
                    outbox[i].lastError = s.feil ?? "Serveren fikk ikke sendt e-posten"
                    OutboxEntry.saveAll(outbox)
                }
            default:
                if let i = outbox.firstIndex(where: { $0.id == entry.id }), outbox[i].lastError != nil, s.status == "venter" {
                    outbox[i].lastError = s.feil   // prøver igjen; vis siste feil
                    OutboxEntry.saveAll(outbox)
                }
            }
        }
    }

    // MARK: Planlagt på en annen enhet (Tor 26.12.2026: «Send senere» i Utboks på både iPhone og Mac)
    //
    // Raden i brev_planlagt er det ene stedet e-posten ligger. E-poster som er planlagt på den andre enheten, vises her fra
    // serverens liste og ligger ALDRI i `outbox`, så ingenting på denne enheten kan sende dem. «Send nå» ber serveren
    // sende, «Slett» stopper raden, og «Rediger» tar raden (én setning i databasen) og får e-posten med vedlegg tilbake.
    // Tar serveren eller den andre enheten raden først, får Tor vite det. Uten svar fra serveren sies det som det er.

    /// Planlagt på en annen enhet, slik serveren har dem nå
    @Published private(set) var planlagtAndre: [OutboxEntry] = []
    /// Det Utboks viser: det som ligger på denne enheten, og det som er planlagt på den andre
    var utboksliste: [OutboxEntry] { outbox + planlagtAndre }
    /// Stoppet herfra i denne økta: vises ikke mens serveren spørres og angrefristen går
    private var planlagtSkjult: Set<UUID> = []
    /// Én handling om gangen per e-post (dobbelttrykk)
    private var planlagtJobber: Set<UUID> = []
    /// Rader denne enheten har tatt og fått inn i utboksen. Raden står som «tatt» på serveren i 14 dager.
    private static let tattNokkel = "brev.planlagt.tatt"

    /// Henter serverens liste. Uten nett blir det som vises, stående.
    func syncPlanlagtAndre() async {
        guard let rader = try? await PlanlagtAPI.liste() else { return }
        let meg = BrevEnhet.id
        // Mine egne som den andre enheten har stoppet eller åpnet for retting: ut av Utboks her, uten å sende.
        // Stoppet: først når angrefristen der er ute.
        for r in rader where (r.status == "stoppet" || r.status == "tatt") && r.tatt_av != meg {
            guard let e = outbox.first(where: { $0.serverID == r.id }), e.delivered != true, !sending.contains(e.id) else { continue }
            if r.status == "stoppet", let t = PlanlagtAPI.dato(r.tatt), Date().timeIntervalSince(t) < 20 { continue }
            removeFromOutbox(e.id, cancelServer: false)
        }
        let egne = Set(outbox.compactMap(\.serverID) + utboksAvbrytes.compactMap(\.serverID))
        let egneMid = Set(outbox.compactMap(\.messageID) + utboksAvbrytes.compactMap(\.messageID)
                          + utboksVenterSletting.values.compactMap(\.entry.messageID))
        let ferdigTatt = Set(UserDefaults.standard.stringArray(forKey: Self.tattNokkel) ?? [])
        var nye: [OutboxEntry] = []
        for r in rader {
            // Tatt herfra uten at e-posten kom fram (svaret forsvant): den står i Utboks til den er hentet
            let halvveis = r.status == "tatt" && r.tatt_av == meg && !ferdigTatt.contains(r.id.uuidString)
            guard ["venter", "sender", "feil"].contains(r.status) || halvveis,
                  !egne.contains(r.id), !(r.message_id.map(egneMid.contains) ?? false),
                  !planlagtSkjult.contains(r.id), !planlagtJobber.contains(r.id),
                  let konto = r.konto_id.flatMap({ accounts.account($0) })
                    ?? accounts.accounts.first(where: { $0.email.lowercased() == (r.fra ?? "").lowercased() }) else { continue }
            var e = OutboxEntry(planlagt: r, konto: konto.id, tid: PlanlagtAPI.dato(r.send_at) ?? Date())
            if halvveis {
                e.scheduled = nil; e.sendAfter = nil; e.holdt = true
                e.lastError = "E-posten ble tatt ut av køen, men kom ikke fram hit. Den blir ikke sendt før du har rettet eller sendt den"
            } else if r.status == "feil" {
                e.scheduled = nil; e.sendAfter = nil
                e.lastError = r.feil ?? "Serveren fikk ikke sendt e-posten"
            }
            nye.append(e)
        }
        planlagtAndre = nye
    }

    /// Hva som har skjedd med e-posten når serveren sier nei
    nonisolated static func planlagtSvar(_ status: String, emne: String) -> String {
        let hva = "«" + (emne.isEmpty ? "(uten emne)" : emne) + "»"
        switch status {
        case "sender", "sendt": return hva + " er allerede sendt (eller sendes akkurat nå)."
        case "tatt": return hva + " er åpnet for retting på en annen enhet, og blir ikke sendt før den sendes derfra."
        case "stoppet": return hva + " er slettet fra Utboks på en annen enhet, og blir ikke sendt."
        case "feil": return "Serveren fikk ikke sendt " + hva + ". Trykk på den i Utboks for å rette den, eller slett den."
        case "uten_pakke": return hva + " ble planlagt med en eldre versjon av Brev. Rett den på enheten den ble planlagt på."
        default: return hva + " ligger ikke lenger på serveren: den er sendt, rettet eller slettet fra en annen enhet."
        }
    }

    /// «Send nå» på en e-post planlagt på en annen enhet: serveren sender den i løpet av et minutt
    private func sendNaaPaaServeren(_ s: OutboxEntry) async {
        guard let rad = s.serverID, planlagtJobber.insert(rad).inserted else { return }
        defer { planlagtJobber.remove(rad) }
        do {
            let svar = try await PlanlagtAPI.sendNaa(rad)
            if svar == "ok" {
                if let i = planlagtAndre.firstIndex(where: { $0.id == s.id }) {
                    planlagtAndre[i].sendAfter = Date(); planlagtAndre[i].scheduled = nil
                }
                return
            }
            actionError = Self.planlagtSvar(svar, emne: s.subject)
        } catch {
            actionError = "Fikk ikke svar fra serveren, så «Send nå» er kanskje ikke registrert. Se i Utboks når du har nett. " + Self.describe(error)
        }
        planlagtJobber.remove(rad)
        await syncPlanlagtAndre()
    }

    /// «Slett» på en e-post planlagt på en annen enhet: stoppes på serveren. Angre setter den tilbake i køen.
    private func stoppPaaServeren(_ s: OutboxEntry) -> Angring? {
        guard let rad = s.serverID, !planlagtJobber.contains(rad) else { return nil }
        planlagtSkjult.insert(rad)
        planlagtAndre.removeAll { $0.id == s.id }
        let stopp = Task { @MainActor [weak self] () -> Bool in
            guard let self else { return false }
            do {
                let svar = try await PlanlagtAPI.stopp(rad)
                if svar == "ok" { return true }
                self.actionError = Self.planlagtSvar(svar, emne: s.subject)
            } catch {
                self.actionError = "Fikk ikke svar fra serveren da «\(s.subject.isEmpty ? "(uten emne)" : s.subject)» skulle slettes. "
                    + "Står den fortsatt i Utboks, er den ikke stoppet og sendes som planlagt. " + Self.describe(error)
            }
            // Ikke stoppet (eller uvisst): den skal synes igjen
            self.planlagtSkjult.remove(rad)
            if !self.planlagtAndre.contains(where: { $0.id == s.id }) { self.planlagtAndre.append(s) }
            await self.syncPlanlagtAndre()
            return false
        }
        return Angring(tekst: "Slettet uten å sende", fjernet: [], tilbake: { [weak self] in
            Task { @MainActor [weak self] in
                guard await stopp.value else { return }   // ble aldri stoppet: den står der som før
                await self?.angreStopp(rad, s)
            }
        })
    }

    private func angreStopp(_ rad: UUID, _ s: OutboxEntry) async {
        let navn = "«" + (s.subject.isEmpty ? "(uten emne)" : s.subject) + "»"
        do {
            let svar = try await PlanlagtAPI.angreStopp(rad)
            guard svar == "ok" else {
                actionError = "Fikk ikke angret: " + Self.planlagtSvar(svar, emne: s.subject)
                return
            }
            planlagtSkjult.remove(rad)
            await syncPlanlagtAndre()
            if !planlagtAndre.contains(where: { $0.id == s.id }) { planlagtAndre.append(s) }
        } catch {
            // Ikke lat som: den er fortsatt stoppet. «Prøv igjen» i banneret angrer en gang til.
            meldFeil("Fikk ikke angret slettingen av " + navn + ". Den er fortsatt stoppet og blir ikke sendt. " + Self.describe(error)) { [weak self] in
                await self?.angreStopp(rad, s)
            }
        }
    }

    /// «Rediger» (eller «Send nå» på en som alt er tatt herfra): e-posten tas ut av køen på serveren og legges i utboksen
    /// her, holdt, før noe annet skjer. Forsvinner appen midt i, står den i Utboks og sendes ikke av seg selv.
    private func taFraServeren(_ s: OutboxEntry, sendNaa: Bool = false) async {
        guard let rad = s.serverID, planlagtJobber.insert(rad).inserted else { return }
        defer { planlagtJobber.remove(rad) }
        let svar: PlanlagtAPI.Tatt
        do { svar = try await PlanlagtAPI.ta(rad) } catch {
            actionError = "Fikk ikke svar fra serveren, så e-posten er ikke åpnet. Se i Utboks når du har nett. " + Self.describe(error)
            return
        }
        guard svar.tatt else {
            actionError = Self.planlagtSvar(svar.status ?? "borte", emne: s.subject)
            planlagtJobber.remove(rad)
            await syncPlanlagtAndre()
            return
        }
        guard let pakke = svar.pakke, var e = OutboxEntry.fraPakke(pakke) else {
            actionError = "E-posten kom tilbake fra serveren i en form Brev ikke kunne lese. Den er ikke sendt, og står i Utboks."
            return
        }
        e.accountID = s.accountID
        e.holdt = true
        e.lastError = "Hentet fra serveren for å rettes, og blir ikke sendt før du sender den"
        outbox.append(e)
        OutboxEntry.saveAll(outbox)
        var tatt = UserDefaults.standard.stringArray(forKey: Self.tattNokkel) ?? []
        tatt.append(rad.uuidString)
        UserDefaults.standard.set(Array(tatt.suffix(200)), forKey: Self.tattNokkel)
        planlagtAndre.removeAll { $0.id == s.id }
        if sendNaa { retryOutbox(e.id) } else { openOutboxForEditing(e.id) }
    }

    /// Tar e-posten tilbake fra serveren før telefonen gjør noe med den. false = allerede sendt (eller sendes nå)
    private func reclaimFromServer(_ id: UUID) async -> Bool {
        guard let entry = outbox.first(where: { $0.id == id }) else { return false }
        if entry.serverID == nil, entry.scheduled == true, entry.startet == true, let mid = entry.messageID {
            // Opplastingen er startet, men svaret er ikke kommet: raden kan ligge på serveren. «Send nå» og «Rediger» ga da
            // to e-poster – én herfra og én fra serveren (kontroll 22.12.2026)
            guard !lasterOppPlanlagt.contains(id) else {
                actionError = "E-posten lastes opp til serveren akkurat nå. Prøv igjen om litt."
                return false
            }
            do {
                if let funnet = try await PlanlagtAPI.finn(messageID: mid, medSendte: true),
                   let i = outbox.firstIndex(where: { $0.id == id }) {
                    outbox[i].serverID = funnet
                    OutboxEntry.saveAll(outbox)
                }
            } catch {
                actionError = "Fikk ikke kontakt med serveren. Prøv igjen når du har nett."
                return false
            }
        }
        guard let serverID = outbox.first(where: { $0.id == id })?.serverID else { return true }
        guard let ok = try? await PlanlagtAPI.avbryt(serverID) else {
            actionError = "Fikk ikke kontakt med serveren. Prøv igjen når du har nett."
            return false
        }
        if !ok {
            // Stoppet eller åpnet for retting på den andre enheten: da skal den ikke sendes herfra, og den står ikke i
            // Utboks her lenger (Tor 26.12.2026)
            if let st = (try? await PlanlagtAPI.status([serverID]))?.first?.status, st == "tatt" || st == "stoppet",
               let e = outbox.first(where: { $0.id == id }) {
                removeFromOutbox(id, cancelServer: false)
                actionError = Self.planlagtSvar(st, emne: e.subject)
                return false
            }
            // «Ikke tatt bort» betyr også at raden alt er borte: den ble tatt bort ved et tidligere forsøk der svaret
            // forsvant (dårlig dekning). Da er den IKKE sendt, og serveren sender den aldri – før sto den i Utboks for
            // alltid med «allerede sendt» (kontroll 22.12.2026). Serveren rydder sendte rader først etter 14 dager,
            // så en rad som mangler for en e-post planlagt de siste 13 dagene, er tatt bort og ikke sendt.
            if let igjen = try? await PlanlagtAPI.status([serverID]), igjen.isEmpty,
               let i = outbox.firstIndex(where: { $0.id == id }), outbox[i].serverID == serverID,
               (outbox[i].sendAfter ?? .distantPast) > Date().addingTimeInterval(-13 * 86400) {
                outbox[i].serverID = nil
                OutboxEntry.saveAll(outbox)
                return true
            }
            await syncScheduled()
            actionError = "E-posten er allerede sendt (eller sendes akkurat nå)."
            return false
        }
        if let i = outbox.firstIndex(where: { $0.id == id }) {
            outbox[i].serverID = nil
            OutboxEntry.saveAll(outbox)
        }
        return true
    }

    /// «Send nå» i Utboks: hopp over angrefristen og ventetiden og prøv med en gang
    func retryOutbox(_ id: UUID) {
        // Planlagt på en annen enhet: serveren sender, aldri denne enheten
        if let s = planlagtAndre.first(where: { $0.id == id }) {
            Task { if s.holdt == true { await taFraServeren(s, sendNaa: true) } else { await sendNaaPaaServeren(s) } }
            return
        }
        if pendingSend?.entryID == id { pendingSend = nil }
        Task {
            guard await reclaimFromServer(id) else { return }
            if let index = outbox.firstIndex(where: { $0.id == id }) {
                outbox[index].lastError = nil
                outbox[index].holdt = nil
                outbox[index].scheduled = nil
                OutboxEntry.saveAll(outbox)
            }
            sendNow(id)
        }
    }

    /// «Rediger» i Utboks: ta e-posten ut av utboksen og åpne den i skrivevinduet igjen
    func editOutbox(_ id: UUID) {
        if let s = planlagtAndre.first(where: { $0.id == id }) {
            Task { await taFraServeren(s) }
            return
        }
        Task {
            guard await reclaimFromServer(id), await ikkeAltSendt(id) else { return }
            openOutboxForEditing(id)
        }
    }

    /// Brøt et tidligere sendeforsøk etter at alt var overført, kan e-posten være sendt likevel: se i Sendt før den
    /// åpnes for retting. Ellers fikk mottakeren både originalen og den rettede (kontroll 22.12.2026).
    private func ikkeAltSendt(_ id: UUID) async -> Bool {
        guard let entry = outbox.first(where: { $0.id == id }), entry.usikker == true, entry.delivered != true,
              let mid = entry.messageID, let account = accounts.account(entry.accountID) else { return true }
        guard !sending.contains(id) else {
            actionError = "E-posten sendes akkurat nå. Prøv igjen om litt."
            return false
        }
        // Holdes ute av utbokskøen mens Sendt sjekkes
        sending.insert(id)
        // Brøt det for få sekunder siden, kan Sendt henge etter (som i `send`)
        if let sist = sistFeilet[id], Date().timeIntervalSince(sist) < 30 { try? await Task.sleep(for: .seconds(5)) }
        let funnet: Bool?
        if account.serverSavesSent { funnet = try? await service(for: account).sentContains(messageID: mid) }
        else { funnet = await finnesIInnboks(mid) }
        sending.remove(id)
        switch funnet {
        case .some(false):
            return true
        case .some(true):
            await send(id)   // finner den i Sendt igjen og gjør ferdig det som følger med levering, uten å sende
            actionError = "E-posten er allerede sendt."
        case .none:
            actionError = "Fikk ikke sjekket om e-posten alt er sendt. Prøv igjen når du har nett."
        }
        return false
    }

    private func openOutboxForEditing(_ id: UUID) {
        // Et sendeforsøk pågår: originalen går ut uansett, så Rediger nå ville gitt to e-poster
        guard !sending.contains(id) else { actionError = "E-posten sendes akkurat nå. Prøv igjen om litt."; return }
        guard let entry = outbox.first(where: { $0.id == id }), entry.delivered != true else { return }
        if pendingSend?.entryID == id { pendingSend = nil }
        var c = ComposeContext(accountID: entry.accountID)
        // Samme nøkkel som kladden som ble synket mens den ble skrevet: skrivevinduet bytter den ut og sletter den når
        // e-posten er sendt eller forkastet. Med ny nøkkel ble den gamle utgaven liggende igjen i Kladd på alle
        // enhetene etter at den rettede var sendt (kontroll 22.12.2026)
        if let nøkkel = entry.liveKladd.flatMap({ UUID(uuidString: $0) }) { c.draftKey = nøkkel }
        c.to = entry.recipients.map(\.address).joined(separator: ", ")
        c.cc = entry.cc.map(\.address).joined(separator: ", ")
        c.bcc = entry.bcc.map(\.address).joined(separator: ", ")
        c.subject = entry.subject
        c.body = entry.textBody
        // Bildene inni teksten skal tilbake inni teksten, ikke bli vanlige vedlegg i en ren tekst-e-post.
        // Før ble e-posten sendt med «[Bilde]» og bilder ingen e-postapp viste (Tor 8.12.2026).
        let filer = entry.email.attachments ?? []
        let erInni: (Attachment) -> Bool = { $0.isInline && $0.mimeType.hasPrefix("image/") && ($0.contentID ?? "").isEmpty == false }
        c.attachments = filer.filter { !erInni($0) }
        c.settInnBilder(filer.filter(erInni))
        c.insertedSignature = ""
        c.accountResolved = true
        if let reply = entry.headers?["In-Reply-To"] { c.inReplyTo = MessageID(reply) }
        c.references = (entry.headers?["References"] ?? "").split(separator: " ").compactMap { MessageID(String($0)) }
        c.completeTaskID = entry.completesTaskID
        // Kladden på serveren følger med: slettes når du sender eller sletter, byttes når du lagrer
        if let uid = entry.draftUID, let folder = entry.draftFolder {
            c.draftRef = DraftRef(accountID: entry.accountID, uid: uid, folder: folder)
        }
        // Valgene fra første sending følger med – før forsvant «viktig», lesekvittering og påminnelsen stille
        c.viktig = Viktighet.felt.keys.contains { entry.headers?[$0] != nil }
        c.lesekvittering = entry.headers?[Lesekvittering.header] != nil
        if let mid = entry.messageID {
            c.followUp = OppfolgingStore.shared.all.first { $0.messageID == mid }?.due
        }
        // reclaimFromServer har alt tatt den tilbake fra serveren
        removeFromOutbox(id, cancelServer: false)
        reopenCompose = c
    }

    /// Det som er sendt i denne økten (til samtalevisningen)
    @Published private(set) var recentlySent: [OutboxEntry] = []

    /// Dine svar i en samtale som er på vei ut eller nettopp sendt, og som ikke ligger i samtalen ennå
    func outgoing(inThreadWith ids: Set<String>, except present: Set<String>) -> [OutboxEntry] {
        guard !ids.isEmpty else { return [] }
        return (outbox + recentlySent).filter { e in
            if let mid = e.messageID, present.contains(mid) { return false }
            let refs = ((e.headers?["References"] ?? "") + " " + (e.headers?["In-Reply-To"] ?? ""))
                .split(separator: " ").map(String.init)
            return refs.contains { ids.contains($0) }
        }
        .sorted { $0.created < $1.created }
    }

    /// Slett fra Utboks med angreboble i stedet for «Slette e-posten?» (designgjennomgang 20.12.2026).
    /// E-posten går ut av lista med en gang. Er den planlagt på serveren («Send senere»), lagres avbrytingen
    /// varig FØR utboksen lagres uten e-posten, og serveren får beskjed med en gang – ikke etter angrefristen,
    /// i en oppgave som dør når appen legges ned (fe-brev-01). Filene ryddes når angrefristen er ute.
    /// Angre legger den tilbake der den var, og laster den opp igjen hvis serveren alt har tatt den bort.
    func slettFraUtboksMedAngre(_ id: UUID) -> Angring? {
        if let s = planlagtAndre.first(where: { $0.id == id }) { return stoppPaaServeren(s) }
        guard !sending.contains(id) else {
            actionError = "E-posten sendes akkurat nå og kan ikke slettes."
            return nil
        }
        guard let i = outbox.firstIndex(where: { $0.id == id }) else { return nil }
        huskAvbryting(outbox[i])
        let entry = outbox.remove(at: i)
        // Lagres uten e-posten med en gang: drepes appen i angrefristen, skal den ikke komme tilbake og bli
        // sendt (gk-brev-1-02). Angre lagrer den igjen.
        OutboxEntry.saveAll(outbox)
        utboksVenterSletting[id] = VenterSletting(entry: entry, plass: i)
        Task { @MainActor [weak self] in await self?.fullførAvbrytinger() }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard let self, let venter = self.utboksVenterSletting.removeValue(forKey: id) else { return }
            // Legg den tilbake et øyeblikk, så den vanlige slettingen gjør resten (oppfølging, filer, varsel).
            // Serveren har alt fått beskjed, eller avbrytingen ligger lagret og prøves igjen.
            self.outbox.insert(venter.entry, at: min(venter.plass, self.outbox.count))
            self.removeFromOutbox(id, cancelServer: false)
        }
        let tekst = entry.delivered == true ? "Kopien ble ikke lagret i Sendt" : "Slettet uten å sende"
        return Angring(tekst: tekst, fjernet: [], tilbake: { [weak self] in
            guard let self, let venter = self.utboksVenterSletting.removeValue(forKey: id) else { return }
            // Angret: sendingen skal ikke stoppes likevel
            if self.utboksAvbrytes.contains(where: { $0.id == id }) {
                self.utboksAvbrytes.removeAll { $0.id == id }
                UtboksAvbryting.saveAll(self.utboksAvbrytes)
            }
            var e = venter.entry
            // Serveren har alt tatt den bort: last den opp på nytt, ellers blir den liggende uten å bli sendt
            if venter.stoppet { e.serverID = nil; e.startet = nil }
            self.outbox.insert(e, at: min(venter.plass, self.outbox.count))
            OutboxEntry.saveAll(self.outbox)
            if venter.stoppet {
                self.scheduledSendWakeup(e)
                Task { @MainActor [weak self] in await self?.flushOutbox() }
            }
        })
    }
    private struct VenterSletting {
        var entry: OutboxEntry
        var plass: Int
        /// Serveren har bekreftet at den planlagte sendingen er tatt bort
        var stoppet = false
    }
    private var utboksVenterSletting: [UUID: VenterSletting] = [:]

    // MARK: Stopp planlagt sending på serveren (fe-brev-01)

    /// Planlagte sendinger som skal stoppes på serveren. Lagret på enheten til serveren har svart.
    private var utboksAvbrytes: [UtboksAvbryting] = UtboksAvbryting.loadAll()
    private var avbryterNå: Set<UUID> = []

    /// Lagrer varig at sendingen skal stoppes på serveren. Kalles FØR e-posten tas ut av utboksen.
    private func huskAvbryting(_ e: OutboxEntry) {
        guard e.delivered != true,
              e.serverID != nil || (e.scheduled == true && e.startet == true && e.messageID != nil),
              !utboksAvbrytes.contains(where: { $0.id == e.id }) else { return }
        utboksAvbrytes.append(UtboksAvbryting(id: e.id, serverID: e.serverID, messageID: e.messageID,
                                              emne: e.subject, sendes: e.sendAfter))
        UtboksAvbryting.saveAll(utboksAvbrytes)
    }

    /// Ber serveren ta bort de planlagte sendingene som er slettet fra Utboks. Kjøres straks ved «Slett»,
    /// og igjen ved oppstart, hvert minutt og når nettet kommer tilbake, til serveren har svart.
    func fullførAvbrytinger() async {
        for a in utboksAvbrytes where !avbryterNå.contains(a.id) {
            // En opplasting av samme e-post pågår: vent til den er ferdig, ellers finnes ikke raden ennå
            guard !lasterOppPlanlagt.contains(a.id) else { continue }
            avbryterNå.insert(a.id)
            defer { avbryterNå.remove(a.id) }
            do {
                var ider: [UUID] = []
                if let sid = a.serverID { ider = [sid] }
                else if let mid = a.messageID { ider = try await PlanlagtAPI.finnAlle(messageID: mid) }
                // Svaret på opplastingen forsvant og raden er ikke kommet fram (ennå): se etter den i ti minutter
                if ider.isEmpty, a.serverID == nil, Date().timeIntervalSince(a.opprettet) < 600 { continue }
                var stoppet = true
                for sid in ider {
                    if try await PlanlagtAPI.avbryt(sid) { continue }
                    // Ikke tatt bort: enten er raden alt borte (da er alt i orden), eller så er e-posten
                    // sendt eller sendes akkurat nå
                    let igjen = try await PlanlagtAPI.status([sid])
                    if !igjen.isEmpty { stoppet = false }
                }
                avbrytingFerdig(a, stoppet: stoppet)
            } catch {
                avbrytingFeilet(a, error)
            }
        }
    }

    private func avbrytingFerdig(_ a: UtboksAvbryting, stoppet: Bool) {
        utboksAvbrytes.removeAll { $0.id == a.id }
        UtboksAvbryting.saveAll(utboksAvbrytes)
        if let i = outbox.firstIndex(where: { $0.id == a.id }) {
            // Tor angret mens serveren ble spurt: raden er borte der, så e-posten må lastes opp på nytt
            guard stoppet else { return }   // alt sendt: syncScheduled tar den ut av Utboks som sendt
            outbox[i].serverID = nil
            outbox[i].startet = nil
            OutboxEntry.saveAll(outbox)
            Task { @MainActor [weak self] in await self?.flushOutbox() }
            return
        }
        utboksVenterSletting[a.id]?.stoppet = stoppet
        if !stoppet {
            actionError = "«\(a.emne.isEmpty ? "(uten emne)" : a.emne)» ble ikke slettet: den var alt sendt, eller åpnet på den andre enheten."
        }
    }

    private func avbrytingFeilet(_ a: UtboksAvbryting, _ error: Error) {
        guard let i = utboksAvbrytes.firstIndex(where: { $0.id == a.id }), utboksAvbrytes[i].varslet != true else { return }
        utboksAvbrytes[i].varslet = true
        UtboksAvbryting.saveAll(utboksAvbrytes)
        let grunn = Self.describe(error)
        let når = a.sendes.map { " " + $0.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()) } ?? ""
        actionError = "Sendingen av «\(a.emne.isEmpty ? "(uten emne)" : a.emne)» ble ikke stoppet på serveren, "
            + "så den kan bli sendt\(når). Brev prøver igjen av seg selv. \(grunn)"
    }

    func removeFromOutbox(_ id: UUID, cancelServer: Bool = true, fraSending: Bool = false) {
        // Et sendeforsøk pågår: den kan ikke stoppes nå, og «blir ikke sendt» ville vært usant
        guard fraSending || !sending.contains(id) else {
            actionError = "E-posten sendes akkurat nå og kan ikke slettes."
            return
        }
        // Ikke sendt (Angre, Rediger, slettet fra Utboks): «Påminn meg hvis ingen svarer» skal ikke varsle
        // om en e-post som aldri gikk (gj-b08-05)
        if let e = outbox.first(where: { $0.id == id }), e.delivered != true, let mid = e.messageID {
            for o in OppfolgingStore.shared.all where o.messageID == mid { OppfolgingStore.shared.remove(o.id) }
        }
        // Hytteregning som slettes fra utboksen uten å være sendt: knappen på kortet skal tilbake (fe-brev-02)
        if let e = outbox.first(where: { $0.id == id }), e.delivered != true, let kilde = e.headers?[HytteSendt.overskrift] {
            HytteSendt.fjern(kilde)
        }
        // Planlagt på serveren: ta den bort der også (den sendes ikke)
        // Avbrytingen lagres varig før e-posten tas ut, og prøves til serveren har svart – før ble den sendt
        // én gang med try? og glemt når nettet manglet (fe-brev-01)
        if cancelServer, let e = outbox.first(where: { $0.id == id }) {
            huskAvbryting(e)
            if utboksAvbrytes.contains(where: { $0.id == id }) {
                Task { @MainActor [weak self] in await self?.fullførAvbrytinger() }
            }
        }
        outbox.first(where: { $0.id == id })?.removeFiles()
        outbox.removeAll { $0.id == id }
        OutboxEntry.saveAll(outbox)
        NotificationManager.shared.cancelOutboxReminder(id)
    }

    private func send(_ id: UUID) async {
        guard !sending.contains(id), let entry = outbox.first(where: { $0.id == id }), entry.serverID == nil,
              let account = accounts.account(entry.accountID) else { return }
        sending.insert(entry.id)
        defer { sending.remove(entry.id) }
        let svc = service(for: account)
        let email = entry.email
        // Ugyldig adresse: ikke prøv i det hele tatt, si fra med en gang hva som er galt (Tor 2.12.2026)
        if entry.delivered != true,
           let feil = AdresseSjekk.ugyldige((entry.recipients + entry.cc + entry.bcc).map(\.address)).first {
            stoppSending(entry.id, grunn: AdresseSjekk.forklaring(feil))
            return
        }
        do {
            if entry.delivered != true {
                // Har et tidligere forsøk kommet fram selv om svaret fra serveren forsvant (dårlig dekning)?
                // Gmail legger alt som sendes i Sendt, så der kan vi sjekke Message-ID-en og unngå å sende to ganger.
                // Andre servere (sparhell) får en usynlig kopi til deg selv: finnes den i en innboks, kom e-posten fram.
                let kopi = EgenKopi.skalHa(email, account: account, egne: accounts.accounts)
                var already = false
                if entry.attempts > 0 || entry.startet == true, let mid = entry.messageID {
                    if account.serverSavesSent {
                        // Feiler selve sjekken, vet vi ikke om den gikk: vent til neste forsøk i stedet for å
                        // sende blindt (de tre første gangene), som uploadScheduled gjør
                        do { already = try await svc.sentContains(messageID: mid) }
                        catch where entry.attempts < 3 { throw error }
                        catch { already = false }
                    } else {
                        // Uten egen Sendt-mappe: enten fikk e-posten en usynlig kopi til deg selv, eller en av dine
                        // egne adresser er mottaker – i begge tilfeller ligger den i en innboks hvis den kom fram
                        // (feiljakt gk-brev-27: før ble den siste sendt på nytt uten sjekk)
                        // Kunne ikke sjekke (dårlig nett): vent til neste forsøk, som over – de tre første gangene
                        switch await finnesIInnboks(mid) {
                        case .some(let funnet): already = funnet
                        case .none where entry.attempts < 3: throw URLError(.notConnectedToInternet)
                        case .none: already = false
                        }
                    }
                }
                // Forrige forsøk brøt for få sekunder siden: e-posten kan være tatt imot uten at den synes i Sendt ennå
                // (Brev prøver igjen etter to sekunder når appen legges ned). Se én gang til før den sendes (kontroll 22.12.2026)
                if !already, let sist = sistFeilet[entry.id], Date().timeIntervalSince(sist) < 30, let mid = entry.messageID {
                    try await Task.sleep(for: .seconds(5))
                    // Feiler sjekken, sendes den ikke blindt de tre første gangene, som over (feiljakt 23.12.2026)
                    if account.serverSavesSent {
                        do { already = try await svc.sentContains(messageID: mid) }
                        catch where entry.attempts < 3 { throw error }
                        catch { already = false }
                    } else {
                        switch await finnesIInnboks(mid) {
                        case .some(let funnet): already = funnet
                        case .none where entry.attempts < 3: throw URLError(.notConnectedToInternet)
                        case .none: already = false
                        }
                    }
                }
                if !already {
                    if let i = outbox.firstIndex(where: { $0.id == entry.id }), outbox[i].startet != true || outbox[i].usikker != true {
                        outbox[i].startet = true
                        outbox[i].usikker = true
                        OutboxEntry.saveAll(outbox)
                    }
                    do {
                        if kopi, let mid = entry.messageID {
                            EgenKopi.legg(mid)   // før sendingen, så kopien ryddes bort selv om svaret fra serveren forsvinner
                            try await svc.deliver(EgenKopi.medKopi(email, account: account))
                        } else {
                            try await svc.deliver(email)
                        }
                    } catch {
                        // Bevist ikke sendt (kom aldri til serveren, eller serveren sa nei): da kan den rettes trygt.
                        // Var et tidligere forsøk usikkert, er den fortsatt det. Lagres med feilen under.
                        if (error as? SMTPSendError)?.acceptance != .ambiguous, entry.usikker != true,
                           let i = outbox.firstIndex(where: { $0.id == entry.id }) {
                            outbox[i].usikker = nil
                        }
                        throw error
                    }
                }
                markDelivered(entry.id)
                // «Send til Fiken» som ble levert senere fra utboksen, merkes som sendt her – ellers sto knappen der
                // fortsatt, og nytt trykk ga to bilag (gjennomgang 12.12.2026)
                if let kilde = entry.headers?["X-Brev-Fiken-Kilde"] {
                    Fiken.markSent(key: kilde); fikenSent.insert(kilde)
                    if FikenEtterarbeid.levert(kilde) { Task { await flushKontingentKø() } }
                }
                // Hytteregning levert fra utboksen: merk en gang til, i tilfelle serveren ikke fikk merket uten nett
                if let kilde = entry.headers?[HytteSendt.overskrift] { HytteSendt.merk(kilde) }
                // EHF-faktura levert senere fra utboksen: husk det, så EHF-kortet ikke tilbyr «Send PDF» en gang til
                if entry.headers?["X-Brev-EHF"] != nil {
                    var levert = UserDefaults.standard.stringArray(forKey: "brev.ehf.levert") ?? []
                    levert.append(entry.subject)
                    UserDefaults.standard.set(Array(levert.suffix(200)), forKey: "brev.ehf.levert")
                    FikenEHF.levertFraUtboks(emne: entry.subject)
                }
                playSentSound(entry)
            }
            if !account.serverSavesSent {
                // Kopien i Sendt prøves på nytt fra utboksen til den er lagret (e-posten er allerede sendt)
                try await svc.saveSentCopy(email)
            }
            // Svaret står i samtalen med en gang, også før Sendt er hentet på nytt (som Spark, Tor 2.12.2026)
            var done = entry
            done.delivered = true
            recentlySent.append(done)
            if recentlySent.count > 30 { recentlySent.removeFirst(recentlySent.count - 30) }
            removeFromOutbox(entry.id, fraSending: true)
            if let uid = entry.draftUID, let folder = entry.draftFolder, let svc = service(entry.accountID) {
                try? await svc.deleteDraft(uid, in: folder)
            }
            folderItems[.sent] = nil   // hentes på nytt neste gang Sendt åpnes
        } catch {
            let grunn = SendeFeil.forklar(Self.sendetekst(error))
            sistFeilet[entry.id] = Date()
            // Rå feil fra serveren lagres, så den kan leses etterpå selv om meldingen forsvant (Tor 8.12.2026)
            let storrelse = (email.attachments ?? []).reduce(0) { $0 + $1.data.count }
            Feillogg.logg("sending", grunn, detaljer: [
                "feil": String(describing: error), "konto": account.email, "smtp": "\(account.smtpHost):\(account.smtpPort)",
                "forsok": "\(entry.attempts + 1)", "vedlegg": "\(email.attachments?.count ?? 0)",
                "vedleggMB": String(format: "%.1f", Double(storrelse) / 1_048_576), "emne": entry.subject])
            // Levert, bare kopien i Sendt feilet: ikke si «ikke sendt» (feiljakt 2026-12-07-gj-b08-06)
            let levert = outbox.first(where: { $0.id == entry.id })?.delivered == true
            if levert {
                if let index = outbox.firstIndex(where: { $0.id == entry.id }) {
                    outbox[index].attempts += 1
                    outbox[index].lastError = grunn
                    OutboxEntry.saveAll(outbox)
                }
                NotificationManager.shared.cancelOutboxReminder(entry.id)
                scheduleRetry()
                return
            }
            // Avvist av serveren (f.eks. ukjent mottaker): å prøve igjen hjelper ikke – stopp og si fra nå
            if SendeFeil.varig(Self.sendetekst(error)) {
                stoppSending(entry.id, grunn: grunn + ".")
                return
            }
            if let index = outbox.firstIndex(where: { $0.id == entry.id }) {
                outbox[index].attempts += 1
                outbox[index].lastError = grunn
                OutboxEntry.saveAll(outbox)
                // Påminnelsen om 15 minutter forteller hvorfor
                let oppdatert = outbox[index]
                Task { await NotificationManager.shared.scheduleOutboxReminder(oppdatert, reason: grunn) }
            }
            if Self.needsUser(error) {
                actionError = "E-posten ligger i utboksen og blir ikke sendt før dette er fikset: " + grunn
            }
            scheduleRetry()
        }
    }

    /// Retter en feil adresse i en e-post i utboksen og sender den (knappen «Bruk … og send», Tor 2.12.2026)
    func rettAdresse(_ id: UUID, feil: String, riktig: String) {
        guard let i = outbox.firstIndex(where: { $0.id == id }) else { return }
        let bytt = { (liste: [EmailAddress]) in
            liste.map { $0.address == feil ? EmailAddress(name: $0.name, address: riktig) : $0 }
        }
        outbox[i].recipients = bytt(outbox[i].recipients)
        outbox[i].cc = bytt(outbox[i].cc)
        outbox[i].bcc = bytt(outbox[i].bcc)
        OutboxEntry.saveAll(outbox)
        retryOutbox(id)
    }

    /// E-posten kan ikke sendes slik den er: stopp nye forsøk, vis grunnen i Utboks og varsle med en gang
    private func stoppSending(_ id: UUID, grunn: String) {
        guard let index = outbox.firstIndex(where: { $0.id == id }) else { return }
        outbox[index].attempts += 1
        outbox[index].lastError = grunn
        outbox[index].holdt = true
        OutboxEntry.saveAll(outbox)
        let entry = outbox[index]
        actionError = "«\(entry.subject.isEmpty ? "(uten emne)" : entry.subject)» ble ikke sendt: \(grunn) Rett den i Utboks."
        Task { await NotificationManager.shared.notifyOutboxStopped(entry, reason: grunn) }
    }

    /// «Sendt»-lyden fra Mail når e-posten faktisk er levert (systemlyder følger lydbryteren).
    /// Ikke for e-post en regel videresender i bakgrunnen.
    private func playSentSound(_ entry: OutboxEntry) {
        #if os(iOS)
        guard entry.headers?["X-Brev-Regel"] == nil else { return }
        AudioServicesPlaySystemSound(1001)
        #endif
    }

    // MARK: Gmails spamfilter for skjult innboks (Tor 3.12.2026)

    /// Message-ID-er Google har lagt i Søppelpost (spam). Huskes resten av økten.
    private var kjentGmailSpam: Set<String> = []
    /// Message-ID-er Tor har merket «Ikke spam» denne økta (tas ut igjen ved Angre)
    private var ikkeSpamMids: Set<String> = []

    /// Hvilke av disse e-postene ligger i Søppelpost hos en Gmail-konto som vises i Brev?
    /// Sjekker bare Message-ID mot Gmails spam-mappe – aldri avsender, emne eller innhold.
    private func gmailSpam(blant kandidater: [MailItem]) async -> Set<String> {
        // Det Tor har merket «Ikke spam» er aldri spam igjen denne økta – flyttingen går først etter angrefristen,
        // og en henting imens fant e-posten i Gmails spam-mappe og skjulte den på nytt
        let mids = Array(Set(kandidater.compactMap { $0.info.messageId?.description }.filter { !$0.isEmpty && !ikkeSpamMids.contains($0) }))
        guard !mids.isEmpty else { return [] }
        var spam = kjentGmailSpam.intersection(mids)
        let ukjente = mids.filter { !spam.contains($0) }
        guard !ukjente.isEmpty else { return spam }
        let gmailKontoer = accounts.active.filter { Self.isGmail($0) && !$0.inboxHidden }
        for konto in gmailKontoer {
            let svc = service(for: konto)
            guard let mappe = try? await svc.folderName(.junk),
                  let funnet = try? await svc.messageIDs(present: ukjente, in: mappe) else { continue }
            spam.formUnion(funnet)
        }
        kjentGmailSpam.formUnion(spam)
        return spam
    }

    // MARK: Ikke spam (Tor 7.12.2026)

    /// Rader i Søppelpost som er merket «Ikke spam» (alle kopiene). De blir liggende, grønne, til du går ut
    /// av mappa – lista hopper ikke (Tor 7.12.2026: «bare marker den grønt og la den ligge»).
    @Published private(set) var ikkeSpamMerket: Set<String> = []

    /// «Ikke spam» på en rad i Søppelpost: e-posten (hele samtalen) og kopiene av den i de andre kontoene
    /// flyttes til innboksen på serveren, men raden blir stående grønn i lista. I Gmail lærer Google av det.
    /// Avsenderen legges i `brev_ikke_spam`, så brev-spam henter e-post fra den tilbake hvis serveren
    /// feilmarkerer igjen. Kan angres med boblen nederst i 5 sekunder.
    func ikkeSpam(_ item: MailItem, samtale: [MailItem]) {
        guard !ikkeSpamMerket.contains(item.id) else { return }
        var flytt = samtale.isEmpty ? [item] : samtale
        let mids = Set(flytt.compactMap { $0.info.messageId?.description }.filter { !$0.isEmpty })
        for kopi in folderItems[.junk] ?? [] where !flytt.contains(where: { $0.id == kopi.id })
            && mids.contains(kopi.info.messageId?.description ?? "") {
            flytt.append(kopi)
        }
        kjentGmailSpam.subtract(mids)
        ikkeSpamMids.formUnion(mids)
        var handlinger: [UUID] = []
        for m in flytt where !pendingActions.contains(where: { $0.itemID == m.id }) {
            var action = PendingAction(itemID: m.id, accountID: m.accountID, uid: m.uid,
                                       folder: m.folder, kind: .move, target: "INBOX")
            action.messageID = m.info.messageId?.description
            action.notBefore = Date().addingTimeInterval(Self.undoSeconds)
            pendingActions.append(action)
            handlinger.append(action.id)
        }
        PendingAction.saveAll(pendingActions)
        ikkeSpamMerket.formUnion(flytt.map(\.id))
        let adresse = item.senderAddress.lowercased()
        var bubble = UndoBubble(text: adresse.contains("@") ? "Ikke spam · alltid fra \(IkkeSpam.regel(for: adresse).nøkkel)"
                                    : "Ikke spam · flyttes til innboksen", entries: [])
        bubble.ikkeSpamAdresse = adresse.contains("@") ? adresse : nil
        bubble.ikkeSpamHandlinger = handlinger
        bubble.ikkeSpamRader = flytt.map(\.id)
        bubble.ikkeSpamMids = Array(mids)
        undoBubble = bubble
        let bubbleID = bubble.id
        Task {
            if adresse.contains("@") {
                // Lagringen huskes, så Angre kan vente på den før adressen fjernes igjen (gjennomgang 12.12.2026)
                let navn = item.senderName
                // Feiler lagringen, sier feilbanneret fra – ellers havner neste e-post fra avsenderen i spam igjen (gk-brev-3-04)
                let lagring = Task { @MainActor [weak self] in
                    if !(await IkkeSpam.lagre(adresse, navn: navn)) {
                        self?.actionError = "«Ikke spam» for \(adresse) ble ikke lagret på serveren. Neste e-post derfra kan havne i spam."
                    }
                }
                ikkeSpamLagring[adresse] = lagring
                await lagring.value
            }
            try? await Task.sleep(for: .seconds(Self.undoSeconds + 0.1))
            if undoBubble?.id == bubbleID { undoBubble = nil }
            await flushActions()
            // Hent innboksen så e-posten dukker opp der (Søppelpost-lista røres ikke)
            if ikkeSpamMerket.contains(item.id) { await hentInnboks() }
        }
    }

    /// Går du ut av Søppelpost, forsvinner de merkede radene fra mappa (de ligger nå i innboksen)
    private func ryddIkkeSpamMerket() {
        guard !ikkeSpamMerket.isEmpty else { return }
        let merket = ikkeSpamMerket
        folderItems[.junk]?.removeAll { merket.contains($0.id) }
        ikkeSpamMerket = []
    }

    // MARK: Samme e-post i flere kontoer (Tor 1.12.2026)
    // tor@sparhell.no videresender til Gmail, så samme e-post ligger i begge innboksene. Arkiverer eller
    // sletter du den i Brev, arkiveres kopien i de andre kontoene også, så innboksen hos sparhell ikke
    // flommer over når du bruker andre e-postprogrammer.

    /// Rydding i Sendt gjelder bare din kopi: e-post du sendte til en annen av dine egne kontoer, ble før arkivert i
    /// innboksen der, uten beskjed (kontroll 22.12.2026)
    nonisolated static func erSendtMappe(_ mappe: String) -> Bool {
        let f = mappe.lowercased()
        return f.contains("sent") || f.contains("sendt")
    }

    private func mirrorRemoval(_ messageID: String?, from accountID: UUID) {
        guard settings.mirrorArchive, let mid = messageID, !mid.isEmpty else { return }
        let others = accounts.active.filter { $0.id != accountID }
        guard !others.isEmpty else { return }
        Task {
            for account in others {
                let svc = service(for: account)
                guard let uids = try? await svc.inboxUIDs(messageIDs: [mid]), !uids.isEmpty else { continue }
                try? await svc.archive(uids: uids)
                items.removeAll { $0.accountID == account.id && $0.folder == "INBOX" && uids.contains($0.uid) }
            }
        }
    }

    static func isGmail(_ account: Account) -> Bool {
        account.kind == .gmail || account.imapHost.lowercased().contains("gmail")
    }

    @Published private(set) var mirrorStatus: String?
    @Published private(set) var mirrorRunning = false
    private static let mirrorDoneKey = "brev.speilarkiv.ferdig"

    /// Én gang: rydd innboksen hos kontoene som videresender (sparhell) for e-post du allerede har
    /// arkivert eller slettet i Gmail. E-post som ikke finnes i Gmail i det hele tatt, røres ikke.
    func catchUpMirrorArchive(force: Bool = false) async {
        guard settings.mirrorArchive, !mirrorRunning else { return }
        guard force || !UserDefaults.standard.bool(forKey: Self.mirrorDoneKey) else { return }
        let gmails = accounts.active.filter(Self.isGmail)
        let sources = accounts.active.filter { !Self.isGmail($0) }
        guard !gmails.isEmpty, !sources.isEmpty else {
            mirrorStatus = "Fant ingen konto som videresender til Gmail."
            return
        }
        mirrorRunning = true
        defer { mirrorRunning = false }
        var total = 0
        do {
            for source in sources {
                mirrorStatus = "Leser innboksen til \(source.email)"
                let srcItems = try await service(for: source).fetchInbox(limit: 3000)
                var remaining = srcItems
                for gmail in gmails {
                    let gs = service(for: gmail)
                    let mids = remaining.compactMap { $0.info.messageId?.description }
                    guard !mids.isEmpty else { break }
                    mirrorStatus = "Sjekker \(mids.count) e-poster mot innboksen i \(gmail.email)"
                    let inInbox = try await gs.messageIDs(present: mids, in: "INBOX")
                    let candidates = mids.filter { !inInbox.contains($0) }
                    mirrorStatus = "Sjekker \(candidates.count) e-poster mot arkivet i \(gmail.email)"
                    let archiveName = (try? await gs.folderName(.archive)) ?? "[Gmail]/All Mail"
                    var handled = try await gs.messageIDs(present: candidates, in: archiveName)
                    if let trashName = try? await gs.folderName(.trash) {
                        let left = candidates.filter { !handled.contains($0) }
                        handled.formUnion((try? await gs.messageIDs(present: left, in: trashName)) ?? [])
                    }
                    let done = remaining.filter { handled.contains($0.info.messageId?.description ?? "") }
                    if !done.isEmpty {
                        mirrorStatus = "Arkiverer \(done.count) e-poster hos \(source.email)"
                        let uids = done.map(\.uid)
                        var start = 0
                        while start < uids.count {
                            try await service(for: source).archive(uids: Array(uids[start..<min(start + 200, uids.count)]))
                            start += 200
                        }
                        total += done.count
                        let ids = Set(done.map(\.id))
                        items.removeAll { ids.contains($0.id) }
                        remaining.removeAll { ids.contains($0.id) }
                    }
                }
            }
            UserDefaults.standard.set(true, forKey: Self.mirrorDoneKey)
            mirrorStatus = total == 0 ? "Ferdig. Ingenting å rydde." : "Ferdig: \(total) e-poster arkivert."
        } catch {
            mirrorStatus = "Stoppet: " + Self.describe(error) + ". Prøv igjen i Innstillinger."
        }
    }

    /// Ligger kopien til deg selv i en av innboksene (sparhell eller Gmail, som sparhell videresender til)?
    /// nil = vet ikke (minst én innboks kunne ikke sjekkes, f.eks. dårlig nett) – da skal vi ikke sende blindt
    /// (feiljakt 2026-12-13-brev-uten-gmail-dobbel)
    private func finnesIInnboks(_ mid: String) async -> Bool? {
        var usikker = false
        var sjekket = 0
        for account in accounts.active {
            do {
                if !(try await service(for: account).inboxUIDs(messageIDs: [mid])).isEmpty { return true }
                sjekket += 1
            } catch {
                // En konto som mangler innlogging (utløpt Google, manglende passord) hoppes over – før gjorde den
                // svaret alltid usikkert, og sendingen feilet med nettfeil-tekst tre ganger. Bare nett- og
                // tidsfeil gjør svaret usikkert. Kunne ingen konto sjekkes, vet vi fortsatt ingenting.
                if Self.needsUser(error) { continue }
                usikker = true
            }
        }
        return usikker || sjekket == 0 ? nil : false
    }

    /// Flytter kopiene til deg selv til papirkurven i alle innboksene. Brev leter i tre dager etter sendingen.
    private var rydderKopier = false
    func ryddEgenKopi() async {
        let mids = Array(EgenKopi.ids)
        guard !mids.isEmpty, !rydderKopier else { return }
        rydderKopier = true
        defer { rydderKopier = false }
        for account in accounts.active {
            let svc = service(for: account)
            guard let uids = try? await svc.inboxUIDs(messageIDs: mids) else { continue }
            for uid in uids { try? await svc.trash(uid) }
        }
    }

    /// SMTP har tatt imot e-posten: aldri send den igjen, fjern «ikke sendt»-varselet og gi haptikk
    private func markDelivered(_ id: UUID) {
        guard let index = outbox.firstIndex(where: { $0.id == id }) else { return }
        outbox[index].delivered = true
        // Kladden som ble synket mens du skrev, trengs ikke lenger (Tor 21.12.2026)
        if let nøkkel = outbox[index].liveKladd {
            outbox[index].liveKladd = nil
            Task { await slettLiveKladd(nøkkel, prøvIgjen: true) }
        }
        // «Send og arkiver»: nå er svaret levert, og samtalen går ut av innboksen (gj-b08-05)
        if let ider = outbox[index].arkiverEtter, !ider.isEmpty {
            outbox[index].arkiverEtter = nil
            // Samtalen hentes på nytt nå, så også svar som kom inn mens angrefristen gikk, går ut (Tor 17.12.2026)
            var mål: [String: MailItem] = [:]
            for i in ider.compactMap({ item($0) }) {
                for t in [i] + samtale(for: i) where t.folder == "INBOX" { mål[t.id] = t }
            }
            // Holdes skjult mens arkiveringen går, så raden ikke blinker tilbake (Tor 21.12.2026)
            let skjul = Set(ider).union(mål.keys)
            arkiveresNa.formUnion(skjul)
            Task {
                for i in mål.values { await archive(i) }
                arkiveresNa.subtract(skjul)
            }
        }
        OutboxEntry.saveAll(outbox)
        NotificationManager.shared.cancelOutboxReminder(id)
        // Svaret er levert: huk av gjøremålet det svarte på (Tor 1.12.2026)
        if let taskID = outbox[index].completesTaskID {
            Task { @MainActor in
                if let done = try? await GjorelisteAPI.complete(taskID: taskID, done: true) {
                    NotificationCenter.default.post(name: .brevGjoremalFullfort, object: nil,
                                                    userInfo: ["id": done.id, "t": done.t])
                }
                await PoengStore.shared.oppdater(tving: true)
            }
        } else if outbox[index].erSvar || outbox[index].fraClaude == true {
            // Svar uten gjøremål: 10 poeng og én «ut» i dagsmålet (Tor 3.12.2026).
            // Utkast fra Claude som sendes, gir det samme (Tor 18.12.2026).
            let e = outbox[index]
            let til = e.recipients.first.map { $0.name ?? $0.address } ?? ""
            let tekst = e.erSvar ? "Svarte \(til): \(e.subject)" : "Sendte \(til): \(e.subject)"
            Task { await PoengStore.shared.svar(messageID: e.messageID, tekst: tekst) }
        }
        #if os(iOS)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    /// Nytt forsøk om ett minutt, og med en gang nettet kommer tilbake
    private func scheduleRetry() {
        startNetworkWatch()
        guard !retryScheduled else { return }
        retryScheduled = true
        Task {
            try? await Task.sleep(for: .seconds(60))
            retryScheduled = false
            if await harKøTilServer() { await flushOutbox() }
        }
    }

    /// Noe venter på å komme til serveren: utboks, arkiver/slett/flytt, eller kladder lagret uten nett.
    /// Kladdene telte ikke før, så de ble liggende til noe annet tømte køen (gj-25).
    /// Kladdefila leses utenfor hovedtråden (feiljakt 23.12.2026).
    func harKøTilServer() async -> Bool {
        if !outbox.isEmpty || !pendingActions.isEmpty || !liveSlettes.isEmpty || !KontingentKø.alle().isEmpty || !merkeKø.alle.isEmpty { return true }
        return await LocalDrafts.hentAlle().contains { $0.saveToServer == true }
    }

    func startNetworkWatch() {
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            guard path.status == .satisfied else { return }
            Task { @MainActor in
                guard let self, await self.harKøTilServer() else { return }
                await self.flushOutbox()
            }
        }
        monitor.start(queue: DispatchQueue(label: "brev.nett"))
        pathMonitor = monitor
    }

    // MARK: Kladd

    /// Kladden lagres på serveren mens du skriver, så den andre enheten ser den med en gang (Tor 21.12.2026).
    /// `erstatter`: kladden fra Kladd du åpnet – slettes når den nye ligger der. Svarer `true` når den er lagret
    /// (og den gamle er slettet), så skrivevinduet kan glemme den gamle.
    /// `rev` i svaret: revisjonen som ble lagret og funnet igjen på serveren rett etterpå (nil når serveren ikke
    /// lar oss søke på den – da ryddes aldri noe ut fra den, fe-brev-04).
    func kladdLive(_ email: Email, accountID: UUID, nøkkel: UUID, erstatter gammel: DraftRef?) async -> (ok: Bool, rev: String?) {
        guard let svc = service(accountID) else { return (false, nil) }
        let rev = UUID().uuidString
        // Skrives det videre på kladden (Angre sending), skal den ikke slettes likevel
        liveAvsluttet.remove(nøkkel.uuidString)
        if liveSlettes.removeValue(forKey: nøkkel.uuidString) != nil { lagreLiveSlettes() }
        do {
            try await svc.erstattLiveKladd(email, nøkkel: nøkkel.uuidString, rev: rev)
            // Sendt eller forkastet mens opplastingen gikk: ellers ble den liggende igjen i Kladd (kontroll 22.12.2026)
            if liveAvsluttet.contains(nøkkel.uuidString) {
                await slettLiveKladd(nøkkel.uuidString)
                return (false, nil)
            }
            if let gammel { try await slettKladd(gammel) }
            let sett = (try? await svc.liveKladdStatus(nøkkel: nøkkel.uuidString, rev: rev))?.egen == true
            if scope == .folder(.drafts) { await loadFolder(.drafts, stille: true) }
            // Kladden et utkast fra Claude lå i, er byttet ut: la «Fra Claude» peke på den nye, ellers ga Forkast
            // der feilbanner (fe-brev-05)
            if gammel != nil, !ClaudeUtkastStore.shared.treff.isEmpty {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    await ClaudeUtkastStore.shared.oppdater(mail: self, kontoer: self.accounts.active, tving: true)
                }
            }
            return (true, sett ? rev : nil)
        } catch {
            // Uten nett: kladden ligger trygt på enheten (LocalDrafts) og prøves igjen ved neste lagring
            return (false, nil)
        }
    }

    /// true = en annen enhet har tatt over, sendt eller forkastet kladden etter vår siste synk, og det er ikke
    /// skrevet noe her siden. Da skal denne enheten ikke legge sin gamle utgave tilbake i Kladd (fe-brev-04:
    /// en e-post sendt fra Mac-en dukket opp igjen som kladd fra iPhone). Uten svar fra serveren: false.
    func kladdTattOver(_ c: ComposeContext) async -> Bool {
        guard let rev = c.liveRev, c.liveSignatur == c.liveInnhold, let konto = c.accountID, let svc = service(konto),
              let s = try? await svc.liveKladdStatus(nøkkel: c.draftKey.uuidString, rev: rev) else { return false }
        return !s.egen
    }

    /// Åpner en kladd fra Kladd. Er den live-kopien av et utkast som ligger minimert på denne enheten, blir det
    /// ett utkast, ikke to med samme nøkkel (fe-brev-04).
    func kladdKontekst(_ item: MailItem, _ message: Message?, claudeRad: UUID? = nil,
                       gjoremal: UtkastGjoremal? = nil) -> ComposeContext {
        var c = ComposeContext.fromDraft(item, message)
        c.claudeRad = claudeRad
        sisteLukking[c.draftKey] = nil
        // Bestilt fra et gjøremål: det krysses av når e-posten er sendt, på som standard (fl-brev-03)
        c.utkastGjoremal = gjoremal
        c.completeTaskID = gjoremal?.id
        if let i = minimizedDrafts.firstIndex(where: { $0.draftKey == c.draftKey }) {
            var lokal = minimizedDrafts.remove(at: i)
            // Skrevet videre her uten at det rakk å bli synket: det lokale er nyest
            if lokal.liveSignatur != lokal.liveInnhold {
                // Kjente ikke gjøremålet fra før: da er avkryssingen på. Ellers gjelder det Tor valgte sist.
                if lokal.utkastGjoremal == nil, let gjoremal {
                    lokal.utkastGjoremal = gjoremal
                    lokal.completeTaskID = lokal.completeTaskID ?? gjoremal.id
                }
                return lokal
            }
            c.claudeRad = c.claudeRad ?? lokal.claudeRad
            if lokal.utkastGjoremal != nil { c.completeTaskID = lokal.completeTaskID }
        }
        return c
    }

    /// Minimerte utkast som en annen enhet har tatt over, sendt eller forkastet, og som ikke er endret her siden
    /// siste synk, ryddes bort – ellers skrev denne enheten dem tilbake i Kladd senere (fe-brev-04).
    func ryddOvertatteMinimerte() async {
        for d in minimizedDrafts where d.liveRev != nil {
            guard await kladdTattOver(d) else { continue }
            // Bare hvis det fortsatt ligger minimert og uendret (Tor kan ha åpnet det mens serveren ble spurt)
            if let nå = minimizedDrafts.first(where: { $0.draftKey == d.draftKey }), nå.liveInnhold == d.liveInnhold {
                minimizedDrafts.removeAll { $0.draftKey == d.draftKey }
                LocalDrafts.remove(d.draftKey)
            }
        }
    }

    /// Live-kladder av sendte e-poster som skal bort fra serveren, og når det ble bestemt. Prøves i tre døgn.
    private var liveSlettes: [String: Double] = UserDefaults.standard.dictionary(forKey: "brev.liveKladdSlettes") as? [String: Double] ?? [:]
    /// Kladder som er sendt, lagret for godt eller forkastet i denne økta
    private var liveAvsluttet: Set<String> = []
    private func lagreLiveSlettes() { UserDefaults.standard.set(liveSlettes, forKey: "brev.liveKladdSlettes") }

    /// Prøver igjen det som ikke lot seg slette (uten nett)
    private func fullførLiveSletting() async {
        let grense = Date().timeIntervalSince1970 - 3 * 86400
        for (nøkkel, tid) in liveSlettes {
            if tid < grense { liveSlettes[nøkkel] = nil; lagreLiveSlettes(); continue }
            await slettLiveKladd(nøkkel, prøvIgjen: true)
        }
    }

    /// Sletter kladdene med denne nøkkelen i alle kontoene (kontoen kan ha blitt byttet underveis).
    /// `prøvIgjen` (e-posten er sendt): uten nett huskes nøkkelen på enheten og prøves igjen. Før ble den forsøkt én gang, og en e-post
    /// som var sendt, kunne bli stående som kladd og bli sendt en gang til (kontroll 22.12.2026). Ikke ved Forkast: der kan
    /// kladden være skrevet videre på den andre enheten i mellomtiden.
    func slettLiveKladd(_ nøkkel: String, prøvIgjen: Bool = false) async {
        liveAvsluttet.insert(nøkkel)
        if prøvIgjen, liveSlettes[nøkkel] == nil { liveSlettes[nøkkel] = Date().timeIntervalSince1970; lagreLiveSlettes() }
        var alle = true
        for account in accounts.active {
            do { try await service(for: account).slettLiveKladd(nøkkel: nøkkel) } catch { alle = false }
        }
        if alle, liveSlettes.removeValue(forKey: nøkkel) != nil { lagreLiveSlettes() }
        if !alle, prøvIgjen { startNetworkWatch() }
        if scope == .folder(.drafts) { await loadFolder(.drafts, stille: true) }
    }

    func saveDraft(_ email: Email, from accountID: UUID, replacing old: DraftRef?, localKey: UUID? = nil) async {
        guard let account = accounts.account(accountID) else { return }
        do {
            try await service(for: account).saveDraft(email)
            if let localKey { LocalDrafts.remove(localKey) }
            if let old { await deleteDraft(old) }
            // Kladden som ble synket mens du skrev, er erstattet av den du lagret nå
            if let localKey { await slettLiveKladd(localKey.uuidString) }
            folderItems[.drafts] = nil
            if scope == .folder(.drafts) { await loadFolder(.drafts) }
        } catch {
            if let localKey, !Self.needsUser(error) {
                // Uten nett: kladden ligger trygt på telefonen og lagres i Kladd når nettet er tilbake
                LocalDrafts.markForServer(localKey)
                scheduleRetry()
            } else {
                actionError = "Kladden ble ikke lagret: " + Self.describe(error)
            }
        }
    }

    /// Kladder som ble lagret uten nett, lagres i Kladd på serveren
    /// Én kjøring om gangen: flushOutbox startes fra flere steder samtidig, og to kjøringer lagret samme
    /// kladd to ganger (gj-25)
    private var lagrerKladder = false

    private func flushLocalDrafts() async {
        guard !lagrerKladder else { return }
        lagrerKladder = true
        defer { lagrerKladder = false }
        for fraStart in await LocalDrafts.hentAlle() where fraStart.saveToServer == true {
            // Åpnet og skrevet videre på mens de andre ble lagret: vinduet lagrer den selv
            guard let d = await LocalDrafts.hentAlle().first(where: { $0.id == fraStart.id }), d.saveToServer == true else { continue }
            guard let accountID = d.accountID ?? accounts.active.first?.id, let account = accounts.account(accountID) else { continue }
            // Tatt over på den andre enheten og ikke endret her: ikke legg den tilbake i Kladd (fe-brev-04)
            if d.liveRev != nil, await kladdTattOver(d.context) {
                LocalDrafts.remove(d.id)
                continue
            }
            do {
                try await service(for: account).saveDraft(d.email(from: account))
                // Skrevet videre på imens: det nye på enheten skal ikke slettes (kontroll 22.12.2026)
                guard await LocalDrafts.fjern(d.id, hvisUendretSiden: d.updated) else { continue }
                await slettLiveKladd(d.id.uuidString)
                // Den gamle kladden på serveren, også når den bare er kjent som en referanse (Rediger i Utboks)
                let gammel = d.draftRef ?? d.draft.map { DraftRef(accountID: $0.accountID, uid: $0.uid, folder: $0.folder) }
                if let gammel { await deleteDraft(gammel) }
                folderItems[.drafts] = nil
            } catch {
                // Nytt forsøk om et minutt og når nettet kommer (før ble det ikke prøvd igjen av seg selv)
                scheduleRetry()
                break
            }
        }
    }

    func deleteDraft(_ item: MailItem) async {
        await deleteDraft(DraftRef(accountID: item.accountID, uid: item.uid, folder: item.folder))
    }

    func deleteDraft(_ ref: DraftRef) async {
        try? await slettKladd(ref)
    }

    /// Som `deleteDraft`, men sier fra når slettingen feiler (Forkast i «Fra Claude», feiljakt 16.12.2026)
    func slettKladd(_ ref: DraftRef) async throws {
        guard let svc = service(ref.accountID) else { throw MailError.missingPassword }
        try await svc.deleteDraft(ref.uid, in: ref.folder)
        folderItems[.drafts]?.removeAll { $0.accountID == ref.accountID && $0.uid == ref.uid && $0.folder == ref.folder }
    }

    // MARK: Hente

    func refresh() async {
        if case .folder(let folder) = scope {
            await loadFolder(folder)
            return
        }
        await hentInnboks()
    }


    /// Henter innboksen uansett hvilken mappe som vises. «Ikke spam» og «Til innboks» bruker denne, så e-posten
    /// kommer i innboksen selv om Tor står i Søppelpost eller Arkiv (feiljakt gk-brev-29).
    func hentInnboks() async {
        wakeSnoozed()
        guard !isLoading else { return }
        isLoading = true
        let startet = Date()   // varsler som kom etter dette, kan gjelde e-post vi ikke har hentet ennå
        var innboksFerdig = false
        defer { if !innboksFerdig { isLoading = false } }   // ikke rør en nyere oppdatering sitt flagg

        var fetched: [MailItem] = []
        var failed: Set<UUID> = []
        // Alle kontoer hentes, også de med «skjult» innboks (Tor 2.12.2026: fakturaer i tor@sparhell.no
        // ble aldri vist fordi innboksen var skjult og videresendingen til Gmail ikke kom fram).
        // Fra en skjult innboks vises det som ikke allerede ligger i en annen innboks.
        let list = accounts.active.map { ($0.id, service(for: $0)) }
        // Utsatt e-post (og den som nylig våknet) hentes selv om den ikke er blant de 60 nyeste
        // i innboksen – ellers kom den aldri tilbake (feiljakt gk-brev-29)
        let ekstra = ekstraUIDer()

        await withTaskGroup(of: FetchResult.self) { group in
            for (id, svc) in list {
                let uids = ekstra[id] ?? []
                group.addTask {
                    // Henger en konto, venter ikke resten av innboksen (og Oppdater-knappen) på den (Tor 7.12.2026)
                    do { return (id, .success(try await Tidsgrense.kjør(45, feil: MailError.tidsavbrudd) { try await svc.fetchInbox(ogsa: uids) })) }
                    catch {
                        if case MailError.tidsavbrudd = error { await svc.disconnect() }   // neste forsøk starter friskt
                        return (id, .failure(error))
                    }
                }
            }
            for await (id, result) in group {
                switch result {
                case .success(let mails):
                    fetched += mails
                    accountErrors[id] = nil
                    failureCounts[id] = 0
                case .failure(let error):
                    failed.insert(id)
                    noteFailure(id, error)
                }
            }
        }
        // Arkivert/slettet eller merket lest/stjerne her mens hentingen pågikk: serveren kan ha svart med
        // den gamle tilstanden, og den skal ikke vinne (feiljakt gk-brev-26)
        fetched = medLokaleEndringer(fetched, startet: startet)
        ryddVekket(fetched, kontoer: Set(list.map(\.0)).subtracting(failed))

        // Skjult innboks = bare dubletter skjules: det som ikke finnes i en annen innboks, vises alltid
        let skjulte = Set(accounts.active.filter(\.inboxHidden).map(\.id))
        if !skjulte.isEmpty {
            // Feilet en synlig konto (Gmail svarte ikke), teller det vi alt har fra den – ellers ble alt fra den
            // skjulte innboksen vist dobbelt til neste vellykkede henting
            let fraFør = items.filter { failed.contains($0.accountID) && !skjulte.contains($0.accountID) }
            let kjente = Set((fetched.filter { !skjulte.contains($0.accountID) } + fraFør).compactMap { $0.info.messageId?.description })
            fetched = fetched.filter { m in
                guard skjulte.contains(m.accountID) else { return true }
                guard let mid = m.info.messageId?.description else { return true }
                return !kjente.contains(mid)
            }
            // Det som bare ligger i den skjulte innboksen: har Google lagt nøyaktig samme e-post i
            // Søppelpost i Gmail, er den spam i Brev også (Tor 3.12.2026). Den skjules da fra innboksen,
            // og Gmail-kopien ligger i Søppelpost i Brev. Bare treff på samme Message-ID i Gmails
            // spam-mappe teller; uten Message-ID, uten treff eller hvis sjekken feiler, vises den som før.
            let spam = await gmailSpam(blant: fetched.filter { skjulte.contains($0.accountID) })
            if !spam.isEmpty {
                fetched.removeAll { m in
                    skjulte.contains(m.accountID) && spam.contains(m.info.messageId?.description ?? "")
                }
            }
        }
        // Behold det vi allerede har for kontoer som feilet, og gjenbruk forhåndsvisninger
        let shown = Set(accounts.active.map(\.id))
        let kept = items.filter { failed.contains($0.accountID) && shown.contains($0.accountID) }
        let previews = Dictionary(items.compactMap { i in i.preview.flatMap { $0.isEmpty || Self.erLagretReservetekst($0) ? nil : (i.id, $0) } }, uniquingKeysWith: { a, _ in a })
        let queued = queuedItemIDs
        let kopier = EgenKopi.ids
        // Det en regel skal arkivere, slette eller flytte, vises aldri i innboksen – heller ikke et øyeblikk
        // før regelen er kjørt (Tor 1.12.2026)
        let ruleTaken = ruleRemovals(fetched)
        hiddenByRule.formUnion(ruleTaken)
        items = (fetched.map { var i = $0; i.preview = previews[i.id] ?? PreviewDisk.get(i); return i } + kept.filter { $0.folder == "INBOX" })
            .filter { !queued.contains($0.id) && !kopier.contains($0.info.messageId?.description ?? "") }
            .sorted { $0.date > $1.date }
        // E-post en regel ikke fikk utført på serveren, står i innboksen med rød tekst om hvorfor (gk-brev-23)
        for i in items { if let f = regelFeilet[i.id] { ruleFailures[i.id] = f.tekst } }
        // Har noen svart på det du ba om påminnelse for? Da tas påminnelsen bort (Tor 2.12.2026)
        // Lista hentes fra serveren først (Mac og iPhone deler den), uten å holde igjen innboksen
        let hentetNå = fetched
        Task { await OppfolgingStore.shared.synk(); OppfolgingStore.shared.check(against: hentetNå) }
        // Varsler for e-post som er lest eller arkivert et annet sted, fjernes (Tor 7.12.2026)
        NotificationManager.shared.ryddVarsler(innboks: items, hentet: fetched,
                                               kontoer: Set(list.map(\.0)).subtracting(failed), startet: startet)

        #if os(macOS)
        // Mac uten ekte push (reserve): Brev står åpent hele dagen, så ny e-post som innboksen henter, varsles her.
        // Før ble høyeste UID lagret under uten varsel, og den egne sjekken fant da aldri noe nytt (Tor 8.12.2026).
        let synlige = Set(items.map(\.id))
        let nye = fetched.filter { m in
            let sist = NotificationManager.lastSeenUID(m.accountID)
            return sist > 0 && m.uid > sist && !m.isSeen && synlige.contains(m.id) && !ruleTaken.contains(m.id)
        }
        // Med ekte push på Mac-en varsler serveren, så det ikke kommer to varsler
        if !nye.isEmpty, !PushAPI.aktiv { Task { await NotificationManager.shared.varsleNye(nye, accounts: accounts, settings: settings) } }
        #endif
        // Husk høyeste UID per konto, så bakgrunnssjekken bare varsler om e-post som kom etterpå
        for (id, list) in Dictionary(grouping: fetched, by: \.accountID) {
            if let maxUID = list.map(\.uid).max() { NotificationManager.setLastSeenUID(maxUID, for: id) }
        }
        await ryddEgenKopi()
        await applyRules()
        // Fikk regelen det ikke til (feil fra serveren, ikke bare uten nett), vises e-posten igjen
        let stuck = ruleTaken.filter { id in items.contains { $0.id == id } && !pendingActions.contains { $0.itemID == id } }
        hiddenByRule.subtract(stuck)
        hiddenByRule.subtract(ruleTaken.filter { id in !items.contains { $0.id == id } })   // ute av lista: rydd
        if failed.isEmpty { sjekkTomInnboks() }
        Task { await PoengStore.shared.oppdater() }
        // Innboksen er ferdig: forhåndsvisninger, nedlasting og kalenderforslag holder ikke lenger
        // «laster» på, så dra-for-å-oppdatere og varseltrykk ikke venter på dem (feiljakt b08-02)
        innboksFerdig = true
        isLoading = false
        // Søkeindeksen holdes fersk i bakgrunnen – først når innboksen er hentet, så det nye kommer først
        // (Tor 7.12.2026: om morgenen hentet den et helt år med gammel e-post før innboksen)
        Task { await updateSearchIndex() }
        guard !etterarbeid else { return }
        etterarbeid = true
        await loadPreviews()
        Task { await gjørInnboksenFerdig() }
        await scanForEvents()
        etterarbeid = false
    }
    /// Forhåndsvisninger og kalenderforslag etter en oppdatering pågår
    private var etterarbeid = false

    /// Tom innboks (alle kontoene, utsatt e-post teller ikke) gir +25 første gang hver dag (Tor 3.12.2026)
    func sjekkTomInnboks() {
        guard !accounts.active.isEmpty, !isLoading else { return }
        if items(in: .all).isEmpty {
            Task { await PoengStore.shared.tomInnboks() }
        } else {
            PoengStore.shared.ikkeTom()
        }
    }

    /// Henter innholdet til de øverste e-postene i bakgrunnen, for forhåndsvisning i lista.
    private func loadPreviews() async {
        PreviewDisk.remember(items)
        let targets = items.prefix(40).filter { $0.preview == nil }
        for item in targets {
            guard let message = try? await message(for: item) else { continue }
            await setPreview(item, message)
        }
        await downloadForOffline()
    }

    /// Laster ned hele e-posten (med vedlegg) for alt i innboksen som ikke er lagret ennå,
    /// så alt kan leses og besvares uten nett senere.
    private var downloading = false
    private func downloadForOffline() async {
        guard !downloading else { return }
        downloading = true
        defer { downloading = false }
        // Disken spørres utenfor hovedtråden: 150 oppslag (med SHA256 og fillesing) etter hver henting ga et
        // rykk i lista (yt-brev-18)
        let kandidater = items.prefix(150).filter { bodies[$0.id] == nil }
        let targets = await Task.detached(priority: .utility) {
            kandidater.filter { BodyDisk.lagretId($0) == nil }
        }.value
        for item in targets {
            guard let svc = service(item.accountID),
                  let message = try? await svc.fetchMessage(item) else { continue }
            BodyDisk.save(message, id: item.id)
            BodyDisk.lagrePeker(item)
            husk(tekstFra: message, for: item)
            if bilderPaForhand(item) { await Self.storeImages(message, id: item.id) }
            if item.preview == nil { await setPreview(item, message) }
        }
        // Lagrede e-poster fra før 0.36 mangler bildene: hent dem for de nyeste
        // Hver e-post sjekkes én gang per økt: e-post i ren tekst får aldri en bildefil, og ble før lest og
        // dekodet på nytt etter HVER henting – på hovedtråden (yt-brev-18)
        let mulige = items.prefix(40).filter { !bilderSjekket.contains($0.id) && bilderPaForhand($0) }
        for item in mulige {
            bilderSjekket.insert(item.id)
            let id = item.id
            let message: Message? = await Task.detached(priority: .utility) {
                guard BodyDisk.has(id), !BodyDisk.hasInlinedHTML(id) else { return nil }
                return BodyDisk.load(id)
            }.value
            if let message { await Self.storeImages(message, id: id) }
        }
    }
    private var bilderSjekket: Set<String> = []

    /// Alle e-postene i innboksen settes opp på forhånd, så de åpnes ferdige (Tor 23.12.2026, se Ferdigstiller).
    /// De øverste først. Bare det som er nytt siden sist; ingen KI og ikke noe nett.
    private var gjørFerdig = false
    private func gjørInnboksenFerdig() async {
        guard !gjørFerdig else { return }
        gjørFerdig = true
        defer { gjørFerdig = false }
        // Svarene dine må være kjent før e-posten åpnes, ellers skjules historikken først etterpå
        await preloadSentIfNeeded()
        let versjon = Ferdigstiller.versjon
        let kandidater = Array(items.prefix(150))
        let mangler = await Task.detached(priority: .utility) {
            kandidater.filter { BodyDisk.lagretId($0) != nil && BodyDisk.trengerFerdig($0.id, versjon: versjon) }
        }.value
        for item in mangler {
            await Ferdigstiller.delt.gjørFerdig(item)
            try? await Task.sleep(for: .milliseconds(30))   // slipper til rulling og trykk
        }
    }

    /// Resten av e-postene som er lagret på enheten (arkiv, sendt, mapper – de nyeste 1000 per konto) settes også opp på
    /// forhånd (Tor 23.12.2026: «hvorfor bare 150 e-poster»). Etter innboksen, én og én, på wifi og ikke i strømsparing.
    /// Hver e-post gjøres én gang; stopper det midt i, fortsetter det neste gang.
    private var gjørAlt = false
    private var ferdigSjekket: Set<String> = []
    private func gjørAltFerdig() async {
        guard !gjørAlt else { return }
        gjørAlt = true
        defer { gjørAlt = false }
        let versjon = Ferdigstiller.versjon
        for konto in accounts.active {
            let nyeste = await indeks.nyeste(konto: konto.id, høyst: Self.lagresPerKonto)
            let kjent = ferdigSjekket
            let (klare, mangler) = await Task.detached(priority: .utility) { () -> ([String], [MailItem]) in
                var klare: [String] = [], mangler: [MailItem] = []
                for item in nyeste where !kjent.contains(item.id) && BodyDisk.lagretId(item) != nil {
                    if BodyDisk.trengerFerdig(item.id, versjon: versjon) { mangler.append(item) } else { klare.append(item.id) }
                }
                return (klare, mangler)
            }.value
            ferdigSjekket.formUnion(klare)
            for item in mangler {
                guard iForgrunn, !Nettilstand.dyrt, !Nettilstand.spar, Self.harPlass else { return }
                await Ferdigstiller.delt.gjørFerdig(item)
                try? await Task.sleep(for: .milliseconds(100))   // slipper til rulling, trykk og e-posten du åpner
            }
        }
    }

    /// Minst 3 GB ledig på enheten. Vet vi ikke, regnes det som god plass
    private static var harPlass: Bool {
        let hjem = URL(fileURLWithPath: NSHomeDirectory())
        let ledig = (try? hjem.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        return (ledig ?? .max) > 3_000_000_000
    }

    // MARK: De nyeste e-postene lagret på telefonen (Tor 21.12.2026)
    // «Jeg vil ha langt flere e-poster cachet … 1000 eller mer»: en kvittering fra i går var ikke lagret, fordi
    // bare de 150 øverste i innboksen ble lastet ned – aldri arkivert e-post eller andre mapper. Nå lagres de
    // nyeste 1000 per konto fra innboks, arkiv og sendt (overskriftsindeksen sier hvilke), med vedlegg, men
    // uten bildene fra nettet (de hentes når e-posten åpnes). Teksten legges i tekstindeksen, så de er søkbare.
    // Én og én per konto i bakgrunnen; det du åpner går foran (fetchMessage først:). Første gang tar det en
    // stund, etterpå hentes bare det nye. Ikke i Lav datamodus. Ingen KI-kreditter.

    nonisolated static let lagresPerKonto = 1000
    private var lagrerNyeste = false
    private var sistLagretNyeste = Date.distantPast
    /// Lav datamodus er slått på i iOS: hent ikke store mengder i bakgrunnen
    /// (sto alltid av når Brev startet uten noe i køen, fordi nettvakta bare gikk da – 22.12.2026)
    var lavDatamodus: Bool { Nettilstand.lavDatamodus }

    func lagreNyesteEposter() async {
        // Hele e-poster med vedlegg er mye data: ikke på mobilnett, og ikke i strømsparing (Tor 22.12.2026)
        guard !lagrerNyeste, !Nettilstand.dyrt, !Nettilstand.spar, Date().timeIntervalSince(sistLagretNyeste) > 10 * 60 else { return }
        lagrerNyeste = true
        defer { lagrerNyeste = false }
        sistLagretNyeste = Date()
        let kontoer = accounts.active
        // Én gang i døgnet: berør de som allerede er lagret, så ryddingen (60 dager) ikke tar dem
        let berørNå = Date().timeIntervalSince(UserDefaults.standard.object(forKey: "brev.lagretBerort") as? Date ?? .distantPast) > 20 * 3600
        let indeks = self.indeks
        await withTaskGroup(of: Void.self) { gruppe in
            for konto in kontoer {
                // Indeksens tilkobling, ikke innboksens: før sto det Tor åpnet eller søkte etter i kø bak store vedlegg
                let svc = await Indeksbygger.delt.tjeneste(for: konto)
                gruppe.addTask(priority: .utility) { [weak self] in
                    var mangler: [MailItem] = [], påDisk: [(MailItem, String)] = []
                    for item in await indeks.nyeste(konto: konto.id, høyst: MailStore.lagresPerKonto) {
                        if let id = BodyDisk.lagretId(item) {
                            if berørNå { BodyDisk.berør(id) }
                            påDisk.append((item, id))
                        } else { mangler.append(item) }
                    }
                    // Lagret på enheten, men uten tekst i indeksen: teksten legges inn herfra, uten nett
                    let uten = Set(await indeks.utenTekst(påDisk.map(\.0)).map(\.id))
                    for (item, id) in påDisk where uten.contains(item.id) && !Task.isCancelled {
                        guard let m = BodyDisk.load(id) else { continue }
                        await indeks.settTekst([(item, m.textBody ?? m.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) })])
                    }
                    var feil = 0
                    for item in mangler {
                        guard !Task.isCancelled, !Nettilstand.dyrt, !Nettilstand.spar, feil < 5, await self?.iForgrunn == true else { break }
                        // Feiler en (nett, flyttet): prøv igjen neste runde
                        guard let message = try? await svc.fetchMessage(item) else { feil += 1; continue }
                        feil = 0
                        BodyDisk.save(message, id: item.id)
                        BodyDisk.lagrePeker(item)
                        await self?.husk(tekstFra: message, for: item)
                    }
                }
            }
        }
        if berørNå { UserDefaults.standard.set(Date(), forKey: "brev.lagretBerort") }
    }

    /// False når appen ligger i bakgrunnen (iPhone) – da stopper nedlastingen i stedet for å henge på en lukket forbindelse
    private var iForgrunn: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState != .background
        #else
        true
        #endif
    }

    /// Skal bildene i denne e-posten hentes før den åpnes? Innstillingen «Hent bilder på forhånd»
    /// (Tor 12.12.2026, gj-b06-09). «Alltid» er som før; med de andre hentes de når e-posten åpnes.
    func bilderPaForhand(_ item: MailItem) -> Bool {
        switch settings.bilderPaForhand {
        case .alltid: return true
        case .aldri: return false
        case .kjente:
            if folderItems[.junk]?.contains(where: { $0.id == item.id }) == true { return false }
            return item.fraMeg || ContactDirectory.shared.harSkrevetMed(item.senderAddress)
        }
    }

    /// E-posten er åpnet: bildene lagres nå hvis de ikke ble hentet på forhånd, så den virker uten nett
    /// neste gang. Første gang viser leseren bildene rett fra nettet.
    func lagreBilderVedApning(_ item: MailItem, _ message: Message) {
        guard message.htmlBody != nil else { return }
        Task {
            await Self.storeImages(message, id: item.id)
            // Fra arkiv, søk og mapper: gjøres ferdig nå, så den åpnes ferdig neste gang (Tor 23.12.2026)
            try? await Task.sleep(for: .seconds(2))
            await Ferdigstiller.delt.gjørFerdig(item, message)
        }
    }

    /// Bildene i HTML-en lastes ned og legges inn, så e-posten aldri vises uten bilder
    nonisolated static func storeImages(_ message: Message, id: String) async {
        guard let html = message.htmlBody, !BodyDisk.hasInlinedHTML(id) else { return }
        if let inlined = await ImageInliner.inline(html) {
            BodyDisk.saveInlinedHTML(inlined, id: id)
        } else {
            BodyDisk.saveInlinedHTML(html, id: id)   // ingen bilder fra nettet: lagre som den er
        }
    }

    /// Trykk på et varsel om en e-post som ikke er i lista ennå: hent bare den ene e-posten, så den åpnes
    /// med en gang, i stedet for å vente på at alle innboksene er hentet på nytt (Tor 3.12.2026: tok ~30 s).
    @discardableResult
    func hentEnkelt(itemID: String) async -> MailItem? {
        if let funnet = item(itemID) { return funnet }
        guard let skille = itemID.lastIndex(of: "-"),
              let uid = UInt32(itemID[itemID.index(after: skille)...]),
              let kontoID = UUID(uuidString: String(itemID[..<skille])),
              let account = accounts.account(kontoID),
              let hentet = try? await service(for: account).fetchInboxItem(uid: uid) else { return nil }
        if let funnet = item(itemID) { return funnet }   // kom inn med en vanlig oppdatering i mellomtiden
        items.insert(hentet, at: items.firstIndex(where: { $0.date < hentet.date }) ?? items.endIndex)
        return hentet
    }

    /// Trykk på et varsel: finn akkurat den e-posten, også når appen nettopp våknet og forbindelsene er nede
    /// (Tor 4.12.2026: en tidligere e-post ble vist i stedet). Prøver noen ganger, så vanlig oppdatering,
    /// og til slutt samme Message-ID. Gir aldri en annen e-post enn den i varselet.
    func finnFraVarsel(itemID: String, messageID: String?) async -> MailItem? {
        func lokal() -> MailItem? {
            if let funnet = item(itemID) { return funnet }
            guard let mid = messageID?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")), !mid.isEmpty else { return nil }
            return items.first { ($0.info.messageId?.description ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) == mid }
        }
        // Hentet da varselet kom (Brev kan ha vært avsluttet siden): åpnes uten å vente på nettet
        if lokal() == nil, let lagret = VarselDisk.hent(itemID) {
            items.insert(lagret, at: items.firstIndex(where: { $0.date < lagret.date }) ?? items.endIndex)
        }
        for forsøk in 0..<3 {
            if let funnet = lokal() { return funnet }
            if let hentet = await hentEnkelt(itemID: itemID) { return hentet }
            if forsøk < 2 { try? await Task.sleep(for: .milliseconds(700)) }
        }
        // Vent på en oppdatering som alt er i gang, og ta så én ny
        var venter = 0
        while isLoading, lokal() == nil, venter < 60 {
            try? await Task.sleep(for: .milliseconds(500))
            venter += 1
        }
        if let funnet = lokal() { return funnet }
        await refresh()
        return lokal()
    }

    /// Varsel om ny e-post: hent hele e-posten med bildene i bakgrunnen med en gang (Tor 1.12.2026)
    func prefetchFromPush(accountID: UUID, uid: UInt32) async {
        guard let account = accounts.account(accountID) else { return }
        let svc = service(for: account)
        guard let item = try? await svc.fetchInboxItem(uid: uid) else { return }
        // Klar til å åpnes med en gang du trykker på varselet: i lista nå, og på disk hvis iOS
        // avslutter Brev før du trykker (Tor 4.12.2026)
        VarselDisk.lagre(item)
        if self.item(item.id) == nil {
            items.insert(item, at: items.firstIndex(where: { $0.date < item.date }) ?? items.endIndex)
        }
        guard !BodyDisk.hasInlinedHTML(item.id) else { return }
        let message: Message
        if let stored = BodyDisk.load(item.id) {
            message = stored
        } else {
            guard let fetched = try? await svc.fetchMessage(item) else { return }
            BodyDisk.save(fetched, id: item.id)
            BodyDisk.lagrePeker(item)
            message = fetched
        }
        // Teksten ligger klar uansett; bildene bare når innstillingen sier på forhånd
        if bilderPaForhand(item) { await Self.storeImages(message, id: item.id) }
    }

    /// Henter e-posten før skrivevinduet åpnes (kladd, svar, videresend). Feiler hentingen (uten nett og
    /// ikke lagret på enheten), vises en norsk feilmelding og nil kommer tilbake – skrivevinduet skal da
    /// ikke åpnes med tom tekst, for lagres det, er den opprinnelige kladden borte (gj-b10-02).
    func hentForSkriving(_ item: MailItem, feiltekst: String,
                         provIgjen: (@MainActor () async -> Void)? = nil) async -> Message? {
        do { return try await message(for: item) } catch where KalenderFeil.avbrutt(error) { return nil } catch {
            actionError = feiltekst + ": " + Self.describe(error)
            if let provIgjen { feilProv = .egen(provIgjen) }
            return nil
        }
    }

    /// Henter e-posten og åpner skrivevinduet med den (kladd, utkast fra Claude, svar, videresend). Feiler hentingen,
    /// gjør «Prøv igjen» i feilbanneret det samme en gang til – før hentet knappen bare innboksen på nytt, og
    /// skrivevinduet kom aldri (2026-12-25-gj-brev-prov-igjen-kladd-og-mac). Alle som åpner skrivevinduet fra en
    /// e-post som kanskje ikke er hentet, går gjennom denne.
    func hentOgSkriv(_ item: MailItem, feiltekst: String, _ apne: @escaping @MainActor (Message) -> Void) async {
        guard let hentet = await hentForSkriving(item, feiltekst: feiltekst, provIgjen: { [weak self] in
            await self?.hentOgSkriv(item, feiltekst: feiltekst, apne)
        }) else { return }
        apne(hentet)
    }

    /// Hele e-poster som hentes fra serveren akkurat nå
    private var henter: [String: Task<Message, Error>] = [:]

    func message(for item: MailItem) async throws -> Message {
        if let cached = bodies[item.id] { return cached }
        // Lagret på telefonen – virker uten nett. Også når e-posten er flyttet siden den ble lagret
        // (arkivert fra innboksen gir ny id): da finnes den på Message-ID (Tor 21.12.2026)
        // Lest og dekodet utenfor hovedtråden: hver rad uten forhåndsvisning i mapper og søk tok denne veien, og
        // hele e-posten ble dekodet synkront mens Tor rullet (yt-brev-02)
        let fraDisk: Message? = await Task.detached(priority: .userInitiated) {
            guard let lagret = BodyDisk.lagretId(item) else { return nil }
            return BodyDisk.load(lagret)
        }.value
        if let stored = fraDisk {
            if let cached = bodies[item.id] { return cached }
            huskBody(stored, item.id)
            return stored
        }
        guard let svc = service(item.accountID) else { throw MailError.missingPassword }
        // Hentes den alt (til forhåndsvisningen i lista), ventes det på den hentingen. Før ble hele e-posten med vedlegg
        // lastet ned en gang til, etter den første (Tor 23.12.2026)
        if let pågår = henter[item.id] {
            let message = try await pågår.value
            huskBody(message, item.id)
            return message
        }
        // Går foran bakgrunnshentingen, så det du åpner aldri står i kø bak den
        let oppgave = Task { try await svc.fetchMessage(item, først: true) }
        henter[item.id] = oppgave
        defer { henter[item.id] = nil }
        let message = try await oppgave.value
        huskBody(message, item.id)
        BodyDisk.save(message, id: item.id)
        BodyDisk.lagrePeker(item)
        husk(tekstFra: message, for: item)
        // Ellers lagres bildene når e-posten åpnes (lagreBilderVedApning)
        if bilderPaForhand(item) { Task { await Self.storeImages(message, id: item.id) } }
        return message
    }

    /// Teksten i en e-post som allerede er hentet (uten nettverk)
    func cachedText(for item: MailItem) -> String? {
        guard let message = bodies[item.id] else { return nil }
        return message.textBody ?? message.htmlBody.map(HTMLText.plain)
    }

    /// Innholdet som ren tekst (til titting). Merker ikke som lest.
    func plainText(for item: MailItem) async -> String? {
        guard let message = try? await message(for: item) else { return nil }
        let body = message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? ""
        return String(body.prefix(1500))
    }

    // MARK: Handlinger (oppdaterer skjermen med en gang, angrer hvis serveren sier nei)

    func markSeen(_ item: MailItem) async {
        guard !item.isSeen else { return }
        await setSeen(item, true)
    }

    func toggleSeen(_ item: MailItem) async {
        await setSeen(item, !item.isSeen)
    }

    private func setSeen(_ item: MailItem, _ seen: Bool) async {
        update(item.id) { $0.isSeen = seen }
        lokalEndring(lest: seen, item.id)
        merkeKø.glem(item, lest: true)   // den nye verdien gjelder, ikke den som venter
        if seen { NotificationManager.shared.fjernVarsler(for: [item]); fjernVarslerAndreSteder([item]) }
        do { try await service(item.accountID)?.setSeen(item.uid, seen, in: item.folder) }
        catch where Self.kanVente(error) {
            // Snudd igjen mens dette hang: da er det den nye verdien som gjelder
            if (lestLokalt[item.id]?.verdi ?? seen) == seen { merkeKø.legg(item, lest: seen); scheduleRetry() }
        }
        catch { update(item.id) { $0.isSeen = !seen }; lestLokalt[item.id] = nil; actionError = Self.describe(error) }
    }

    func toggleFlag(_ item: MailItem) async {
        let flagged = !item.isFlagged
        update(item.id) { $0.isFlagged = flagged }
        lokalEndring(stjerne: flagged, item.id)
        merkFestetUtenfor(item, flagged)
        merkeKø.glem(item, festet: true)
        do { try await service(item.accountID)?.setFlagged(item.uid, flagged, in: item.folder) }
        catch where Self.kanVente(error) {
            if (stjerneLokalt[item.id]?.verdi ?? flagged) == flagged { merkeKø.legg(item, festet: flagged); scheduleRetry() }
        }
        catch {
            update(item.id) { $0.isFlagged = !flagged }; stjerneLokalt[item.id] = nil
            merkFestetUtenfor(item, !flagged)
            actionError = Self.describe(error)
        }
    }

    // MARK: Lest og festet uten nett (kontroll 22.12.2026)
    // Før ble det satt tilbake med en feilmelding: alt Tor leste uten dekning, sto som ulest igjen etterpå.
    // Nå venter det i en kø på enheten, som arkiver og slett, og sendes når nettet er tilbake.

    private var merkeKø = MerkeKø()

    /// Nettet mangler eller falt: kan sendes senere. Sa serveren nei, eller trengs innlogging, sies det fra som før.
    private static func kanVente(_ error: Error) -> Bool { !needsUser(error) && !serverSaNei(error) }

    /// Kjøres før arkiver/slett/flytt i køen: etter en flytting har e-posten nytt nummer på serveren
    private func flushMerkeKø() async {
        var svarerIkke: Set<UUID> = []   // én konto som ikke svarer, skal ikke holde igjen de andre
        for e in merkeKø.alle where !svarerIkke.contains(e.accountID) {
            guard let svc = service(e.accountID), e.laget > Date().addingTimeInterval(-14 * 86400) else { merkeKø.ferdig(e); continue }
            do {
                if let lest = e.lest { try await svc.setSeen(e.uid, lest, in: e.folder); lokalEndring(lest: lest, e.itemID) }
                if let festet = e.festet { try await svc.setFlagged(e.uid, festet, in: e.folder); lokalEndring(stjerne: festet, e.itemID) }
                merkeKø.ferdig(e)
            } catch where Self.serverSaNei(error) {
                merkeKø.ferdig(e)
            } catch {
                scheduleRetry()
                svarerIkke.insert(e.accountID)   // resten i denne kontoen venter også
            }
        }
    }

    // MARK: Festet utenfor innboksen (Tor 17.12.2026: «jeg trykket Fest på en arkivert mail og den ble ikke festet
    // i rett mappe»). Festet viste bare e-post i innboksen. E-post du fester i arkivet, en mappe eller et søk,
    // huskes her (også på disk) og vises i Festet til du løsner den.

    @Published private(set) var festetUtenforInnboks: [MailItem] = MailStore.lastFestetUtenfor()
    private static let festetNøkkel = "brev.festetUtenforInnboks"

    private static func lastFestetUtenfor() -> [MailItem] {
        guard let data = UserDefaults.standard.data(forKey: festetNøkkel),
              let liste = try? JSONDecoder().decode([MailItem].self, from: data) else { return [] }
        return liste
    }

    private func merkFestetUtenfor(_ item: MailItem, _ festet: Bool) {
        festetUtenforInnboks.removeAll { $0.id == item.id }
        if festet, item.folder != "INBOX" {
            var kopi = item
            kopi.isFlagged = true
            festetUtenforInnboks.insert(kopi, at: 0)
            if festetUtenforInnboks.count > 300 { festetUtenforInnboks.removeLast(festetUtenforInnboks.count - 300) }
        }
        if let data = try? JSONEncoder().encode(festetUtenforInnboks) {
            UserDefaults.standard.set(data, forKey: Self.festetNøkkel)
        }
    }

    func archive(_ item: MailItem, quiet: Bool = false) async {
        await remove(item, quiet: quiet, kind: .archive) { try await $0.archive(item.uid, in: item.folder) }
    }

    func trash(_ item: MailItem, quiet: Bool = false) async {
        dropFromIndex(item)
        await remove(item, quiet: quiet, kind: .trash) { try await $0.trash(item.uid, in: item.folder) }
    }

    func move(_ item: MailItem, to folder: String, quiet: Bool = false) async {
        // «Innboks» i Flytt til (Tor 21.12.2026): fra arkivet/Alle e-poster tas den ut av arkivet –
        // en vanlig MOVE ut av Gmails «All Mail» ville fjernet den derfra
        if folder == "INBOX", Self.isArchived(item) { await moveToInbox(item); return }
        await remove(item, quiet: quiet, kind: .move, target: folder) { try await $0.move(item.uid, to: folder, in: item.folder) }
    }

    /// Arkivert e-post tilbake til innboksen
    func moveToInbox(_ item: MailItem) async {
        merkHentetTilbake(item.info.messageId?.description)
        await remove(item, quiet: false, undoable: false, kind: .move, target: "INBOX") {
            try await $0.unarchive(item.uid, in: item.folder)
        }
        await hentInnboks()
    }

    /// Ligger e-posten i Søppelpost/Spam? (leseren viser da «Ikke spam», Tor 21.12.2026)
    nonisolated static func erSpam(_ item: MailItem) -> Bool {
        let f = item.folder.lowercased()
        return f.contains("spam") || f.contains("junk") || f.contains("søppel")
    }

    /// Er e-posten i arkivet (ikke innboks, sendt, kladd eller papirkurv)?
    nonisolated static func isArchived(_ item: MailItem) -> Bool {
        let f = item.folder.lowercased()
        guard f != "inbox" else { return false }
        return f.contains("archive") || f.contains("arkiv") || f.contains("all mail")
            || f.contains("alle e-poster") || f.contains("all e-post")
    }

    // MARK: Minimerte kladder

    /// Skrivevinduer som er lagt til side mens du finner noe i en annen e-post.
    /// Vises som egne knapper i søylen og åpnes igjen med ett trykk.
    @Published private(set) var minimizedDrafts: [ComposeContext] = []

    func minimize(_ context: ComposeContext) {
        minimizedDrafts.removeAll { $0.draftKey == context.draftKey }
        minimizedDrafts.append(context)
    }

    /// Skrivevinduet står åpent nå (settes av ComposeView)
    @Published var skriverNa = false

    /// Det som deles til Brev mens et skrivevindu står åpent, havner i det utkastet (Tor 11.12.2026)
    struct DeltInnhold: Identifiable {
        let id = UUID()
        var tekst: String
        var filer: [Attachment]
    }
    @Published var delTilUtkast: DeltInnhold?

    /// «Del til Brev» (Tor 11.12.2026): står et skrivevindu åpent, legges det delte i det. Ellers åpnes det
    /// sist minimerte utkastet igjen med det delte lagt til. Finnes ingen av delene, blir det en ny e-post.
    func delTilBrev(tekst: String, filer: [Attachment], ny: () -> ComposeContext) {
        if skriverNa {
            delTilUtkast = DeltInnhold(tekst: tekst, filer: filer)
        } else if var siste = minimizedDrafts.popLast() {
            siste.attachments += filer
            // Teksten blir med også når utkastet har bilder: de settes inn igjen der teksten har U+FFFC (Tor 12.12.2026)
            let delt = tekst.replacingOccurrences(of: "\u{FFFC}", with: "")
            if !delt.isEmpty { siste.body = delt + "\n\n" + siste.body }
            reopenCompose = siste
        } else {
            reopenCompose = ny()
        }
    }

    /// Når utkastene sist ble endret på enheten
    private func sistEndret() async -> [UUID: Date] {
        await Task.detached(priority: .utility) {
            Dictionary(LocalDrafts.all().map { ($0.id, $0.updated) }, uniquingKeysWith: { $1 })
        }.value
    }

    /// Knappen og kopien på enheten bort, bare hvis utkastet fortsatt ligger til side og er uendret (Tor kan ha åpnet det
    /// mens serveren svarte). Kladden på serveren røres ikke.
    private func slippLagtTilSide(_ d: ComposeContext) {
        guard let nå = minimizedDrafts.first(where: { $0.draftKey == d.draftKey }), nå.heltInnhold == d.heltInnhold else { return }
        minimizedDrafts.removeAll { $0.draftKey == d.draftKey }
        LocalDrafts.remove(d.draftKey)
    }

    /// Utkast lagt til side som er sendt et annet sted (Mac, Gmail, en annen enhet) tas ut av søylen
    /// (Tor 16.12.2026: «Innkalling kasserermøter 2027» lå igjen etter at det var sendt; 22.12.2026: «Betaling for årsfesten»
    /// lå igjen fordi han hadde skrevet om teksten før han sendte). Fjernes når Claude-utkastet det kom fra er ferdig, eller
    /// når samme emne er sendt til samme mottaker etter at utkastet sist ble endret her. Er det sendt før det, må teksten
    /// begynne likt. Har Tor skrevet noe eget i det, røres det aldri (feiljakt 16.12).
    func ryddSendteMinimerte() async {
        guard !minimizedDrafts.isEmpty else { return }
        let endret = await sistEndret()
        for d in minimizedDrafts where LagtTilSide.utenEgneEndringer(d) {
            if LagtTilSide.claudeFerdig(d.claudeRad, apne: ClaudeUtkastStore.shared.apneRader) {
                slippLagtTilSide(d)
                continue
            }
            let emne = d.subject.trimmingCharacters(in: .whitespaces)
            let til = d.to.split(whereSeparator: { $0 == "," || $0 == ";" }).first
                .map { s -> String in
                    let t = s.trimmingCharacters(in: .whitespaces)
                    if let a = t.firstIndex(of: "<"), let b = t.firstIndex(of: ">"), a < b { return String(t[t.index(after: a)..<b]) }
                    return t
                } ?? ""
            let sist = endret[d.draftKey] ?? .distantFuture
            let laget = min(d.draft?.date ?? sist, sist)
            guard !emne.isEmpty, til.contains("@"), laget < .distantFuture else { continue }
            var q = MailSearchQuery("")
            q.subject = [Emne.rent(emne).isEmpty ? emne : Emne.rent(emne)]
            q.to = [til]
            q.bareTil = true
            if await finnesSendt(d, sok: q, emne: emne, laget: laget, endret: sist) { slippLagtTilSide(d) }
        }
    }

    /// Er utkastet sendt fra en av kontoene?
    private func finnesSendt(_ d: ComposeContext, sok q: MailSearchQuery, emne: String, laget: Date, endret: Date) async -> Bool {
        func start(_ t: String) -> String {
            String(t.split(whereSeparator: { $0.isWhitespace || $0 == "\u{FFFC}" }).joined(separator: " ").lowercased().prefix(60))
        }
        let egenStart = start(d.kladdTekst ?? d.body)
        // Kontoen utkastet hører til først, så de andre: han kan ha byttet «Fra» før han sendte
        let egen = d.accountID ?? d.serverDraft?.accountID
        for konto in accounts.active.sorted(by: { ($0.id == egen ? 0 : 1) < ($1.id == egen ? 0 : 1) }) {
            guard let svc = service(konto.id), let sendt = try? await svc.folderName(.sent) else { continue }
            let treff = (try? await svc.search(q, in: sendt, since: laget.addingTimeInterval(-86400), limit: 5)) ?? []
            for t in treff where t.date >= laget {
                if LagtTilSide.sendtEtter(t.date, emne: t.subject, utkast: emne, endret: endret) { return true }
                // Sendt før utkastet sist ble lagret her: bare når teksten begynner likt (hver e-post hentes bare én gang)
                guard Emne.ryddet(t.subject) == Emne.ryddet(emne) else { continue }
                let nøkkel = d.draftKey.uuidString + "|" + t.id
                guard !ryddSjekket.contains(nøkkel) else { continue }
                guard let melding = try? await svc.fetchMessage(t) else { continue }   // prøv igjen neste gang
                ryddSjekket.insert(nøkkel)
                if !egenStart.isEmpty, start(ComposeContext.bodyText(melding)).hasPrefix(egenStart) { return true }
            }
        }
        return false
    }

    /// Lagt til side for mer enn ett døgn siden: utkastet legges i Kladd, og knappen forsvinner når serveren har vist at det
    /// ligger der (Tor 22.12.2026). Uten nett blir knappen stående og det prøves igjen neste gang.
    func leggGamleIKladd() async {
        guard !leggerIKladd, !minimizedDrafts.isEmpty else { return }
        leggerIKladd = true
        defer { leggerIKladd = false }
        let alle = await Task.detached(priority: .utility) { LocalDrafts.all() }.value
        for d in minimizedDrafts {
            guard let lokal = alle.first(where: { $0.id == d.draftKey }), LagtTilSide.skalTilKladd(endret: lokal.updated),
                  let konto = accounts.active.first(where: { $0.id == d.accountID }) ?? accounts.active.first,
                  let svc = service(konto.id) else { continue }
            let nøkkel = d.draftKey.uuidString
            // Lagret i en tidligere runde, men ikke bekreftet: ikke last opp på nytt, bare se etter
            // Gjelder bare akkurat denne teksten: er den endret siden, lagres den på nytt
            let merke = "|" + d.heltInnhold
            var rev = lagtIKladd[nøkkel].flatMap { $0.hasSuffix(merke) ? String($0.dropLast(merke.count)) : nil }
            _ = await LagtTilSide.flytt(lagre: { [self] in
                guard rev == nil else { return false }
                let svar = await kladdLive(lokal.email(from: konto), accountID: konto.id, nøkkel: d.draftKey, erstatter: d.serverDraft)
                guard svar.ok else { return false }
                let ny = svar.rev ?? "lagret"
                rev = ny
                lagtIKladd[nøkkel] = ny + merke
                return true
            }, ligger: {
                if let rev {
                    guard let s = try? await svc.liveKladdStatus(nøkkel: nøkkel, rev: rev) else { return false }
                    return s.finnes
                }
                // Ikke endret siden det ble åpnet: ligger den samme kladden der fortsatt?
                guard LagtTilSide.utenEgneEndringer(d), let kladd = d.draft, let mid = kladd.info.messageId?.description,
                      let eier = self.service(kladd.accountID) else { return false }
                return (try? await eier.mappeHar(messageID: mid, i: kladd.folder)) == true
            }, uendret: { [self] in
                minimizedDrafts.contains { $0.draftKey == d.draftKey && $0.heltInnhold == d.heltInnhold }
            }, slipp: { [self] in
                slippLagtTilSide(d)
                lagtIKladd[nøkkel] = nil
            })
        }
    }
    private var leggerIKladd = false
    /// Utkast som er lagret i Kladd av `leggGamleIKladd`, men ikke bekreftet ennå: nøkkel → revisjon
    private var lagtIKladd: [String: String] = UserDefaults.standard.dictionary(forKey: "brev.lagtIKladd") as? [String: String] ?? [:] {
        didSet { UserDefaults.standard.set(lagtIKladd, forKey: "brev.lagtIKladd") }
    }

    /// Sendte e-poster som alt er sammenlignet med et minimert utkast (utkast + e-post), så de ikke hentes hver gang
    private var ryddSjekket = Set<String>()

    func restoreMinimized(_ id: UUID) -> ComposeContext? {
        guard let index = minimizedDrafts.firstIndex(where: { $0.id == id }) else { return nil }
        return minimizedDrafts.remove(at: index)
    }

    /// Mappene en regel kan flytte til: kontoens mapper, eller mappene i alle kontoene når regelen gjelder
    /// «Alle kontoer». Mappa regelen alt har valgt, er alltid med, så den vises i velgeren (feiljakt b11-04).
    func mapperForRegel(_ accountID: UUID?, valgt: String) async -> [String] {
        var liste: [String] = []
        if let accountID {
            liste = await folders(for: accountID)
        } else {
            for konto in accounts.active {
                for mappe in await folders(for: konto.id) where !liste.contains(mappe) { liste.append(mappe) }
            }
        }
        if !valgt.isEmpty, !liste.contains(valgt) { liste.insert(valgt, at: 0) }
        return liste
    }

    func folders(for accountID: UUID) async -> [String] {
        if let cached = folderCache[accountID] { return cached }
        guard let svc = service(accountID) else { return [] }
        do {
            let list = try await svc.folders()
            folderCache[accountID] = list
            return list
        } catch where KalenderFeil.avbrutt(error) {
            return []
        } catch {
            actionError = Self.describe(error)
            return []
        }
    }

    /// Mappene til en konto uten feilmelding – til menyer som fylles i bakgrunnen
    /// («Flytt til mappe» på Mac, 12.12.2026). Tom liste når kontoen ikke kan nås nå.
    func mapperStille(for accountID: UUID) async -> [String] {
        if let cached = folderCache[accountID] { return cached }
        guard let svc = service(accountID), let list = try? await svc.folders() else { return [] }
        folderCache[accountID] = list
        return list
    }

    /// Oppretter mappa i kontoen (flytt fra flere kontoer til en mappe som mangler i noen av dem, Tor 12.12.2026).
    /// Sier serveren nei fordi mappa alt finnes (mappelista vår var gammel), regnes det som i orden.
    /// Ellers kastes feilen fra serveren, så den som kaller kan vise den med kontonavnet.
    func opprettMappe(_ navn: String, i accountID: UUID) async throws {
        guard let svc = service(accountID) else { return }
        do {
            try await svc.opprettMappe(navn)
            folderCache[accountID] = nil
        } catch {
            folderCache[accountID] = nil
            let finnes = (try? await svc.folders())?.contains { $0.caseInsensitiveCompare(navn) == .orderedSame } ?? false
            if !finnes { throw error }
        }
    }

    // MARK: Kalenderforslag

    func suggestion(for id: String) -> EventSuggestion? { suggestions[id] }

    func dismissSuggestion(_ id: String) {
        suggestions[id] = nil
        if !scanCache.dismissed.contains(id) { scanCache.dismissed.append(id) }
        scanCache.save()
    }

    /// Går gjennom nyere e-post (siste 3 uker) som ikke er sjekket ennå
    func scanForEvents() async {
        guard settings.suggestEvents, !scanning else { return }
        scanning = true
        defer { scanning = false }
        let cutoff = Date().addingTimeInterval(-21 * 86400)
        for item in items.prefix(40) where item.date > cutoff {
            // Skannede fakturaer sjekkes også for e-post som bare er lagret på disken (ikke åpnet ennå) – lesingen
            // er gratis på telefonen (Tor 11.12.2026: «Message from RNP…» fra Leder Klubb Vy ble aldri sett,
            // fordi innholdet bare lå i BodyDisk og ikke i minnet før e-posten ble åpnet).
            // Disken leses bare for e-post som faktisk skal sjekkes (ikke 40 filer på hovedtråden ved hver oppdatering,
            // gjennomgang 12.12.2026)
            let harPdf = item.info.parts.contains { ($0.filename?.lowercased().hasSuffix(".pdf") ?? false)
                || $0.contentType.lowercased().hasPrefix("application/pdf") }
            guard let message = bodies[item.id] ?? ((harPdf && !Fiken.skannSjekket(item)) ? BodyDisk.load(item.id) : nil) else { continue }
            await sjekkSkannetFaktura(item, message)
            // Kalenderforslag (Claude-kall) som før: bare e-post som alt er i minnet
            guard bodies[item.id] != nil, !scanCache.isChecked(item.id) else { continue }
            await scan(item, message)
        }
    }

    /// Sjekk én e-post (brukes også når den åpnes)
    func scanIfNeeded(_ item: MailItem, _ message: Message) async {
        await sjekkSkannetFaktura(item, message)
        guard settings.suggestEvents else { return }
        guard !scanCache.isChecked(item.id) else {
            // Forslag fra før datosjekken fantes: sjekk ukedag mot dato nå (gratis, på telefonen)
            if var f = scanCache.found[item.id], f.datoSjekket != true {
                f.datoavvik = Datosjekk.avvik(for: f.start, i: Self.datosjekkTekst(item, message), sendt: item.date)
                f.datoSjekket = true
                scanCache.found[item.id] = f
                if suggestions[item.id] != nil { suggestions[item.id] = f }
                scanCache.save()
            }
            return
        }
        await scan(item, message)
    }

    /// Tekst fra vedleggene som alt er lest i denne økten (skannede PDF-er leses bare én gang)
    private var vedleggCache: [String: String] = [:]

    private func vedleggTekst(_ item: MailItem, _ message: Message) async -> String {
        if let t = vedleggCache[item.id] { return t }
        let t = await HendelseAI.vedleggTekst(message)
        vedleggCache[item.id] = t
        return t
    }

    /// Skannet regning uten faktura-ord i emnet/teksten: les PDF-en og vis «Send til Fiken» (Tor 8.12.2026)
    func sjekkSkannetFaktura(_ item: MailItem, _ message: Message) async {
        guard Fiken.erKasserer(item), !Fiken.skannSjekket(item), !Fiken.looksLikeInvoice(item), !Fiken.isDismissed(item),
              !Fiken.sendtAvMegTilAndre(item),
              item.info.parts.contains(where: { ($0.filename?.lowercased().hasSuffix(".pdf") ?? false)
                  || $0.contentType.lowercased().hasPrefix("application/pdf") }) else { return }
        let tekst = await vedleggTekst(item, message)
        let faktura = Fiken.harFakturaord(tekst)
        Fiken.lagreSkann(item, faktura: faktura)
        if faktura { objectWillChange.send() }
    }

    /// Emnet og teksten i e-posten, til datosjekken
    private static func datosjekkTekst(_ item: MailItem, _ message: Message) -> String {
        item.subject + "\n" + (message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? "")
    }

    /// Tor valgte hvilken dag som er riktig da ukedag og dato ikke stemte (7.12.2026)
    func velgDag(_ id: String, _ dag: Date) {
        guard let f = suggestions[id] ?? scanCache.found[id] else { return }
        var ny = f.flyttet(til: dag)
        ny.datoSjekket = true
        suggestions[id] = ny
        scanCache.found[id] = ny
        scanCache.save()
    }

    private func scan(_ item: MailItem, _ message: Message) async {
        // Invitasjoner har sitt eget kort med riktig dato – ikke gjett et forslag i tillegg (Tor 4.12.2026)
        if Invitation.finnes(i: message) {
            suggestions[item.id] = nil
            scanCache.found[item.id] = nil
            scanCache.none.append(item.id)
            scanCache.trim()
            scanCache.save()
            return
        }
        // Fakturaer er aldri møter – spar Claude-kallet (Tor 8.12.2026)
        if Fiken.looksLikeInvoice(item) {
            suggestions[item.id] = nil
            scanCache.found[item.id] = nil
            scanCache.none.append(item.id)
            scanCache.trim()
            scanCache.save()
            return
        }
        let text = await Task.detached(priority: .utility) {
            message.textBody ?? message.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) } ?? ""
        }.value
        let vedlegg = await vedleggTekst(item, message)
        let viser = EventDetector.kanHaMote(subject: item.subject, body: text, vedlegg: vedlegg)
        if viser { leserForMote.insert(item.id) }
        defer { if viser { leserForMote.remove(item.id) } }
        var found = await EventDetector.detect(subject: item.subject, body: text,
                                               sender: item.senderName, received: item.date, vedlegg: vedlegg)
        // Står møtet alt i kalenderen? Da vises bare «Står i kalenderen: …» med OK, ikke «Legg til» (Tor 3.12.2026)
        if var f = found, f.iKalenderen == nil, let sjekk = EventDetector.finnesIKalender, let tittel = await sjekk(f) {
            f.iKalenderen = tittel
            found = f
        }
        // Stemmer ukedagen med datoen? («onsdag 9. desember 2027» er en torsdag – Tor 7.12.2026)
        if var f = found {
            f.datoavvik = Datosjekk.avvik(for: f.start, i: item.subject + "\n" + text, sendt: item.date)
            f.datoSjekket = true
            found = f
        }
        if let found {
            scanCache.found[item.id] = found
            if !scanCache.dismissed.contains(item.id) { suggestions[item.id] = found }
        } else {
            scanCache.none.append(item.id)
        }
        scanCache.trim()
        scanCache.save()
    }

    // MARK: Regler

    /// Går gjennom innboksen og gjør det reglene sier. Kjøres etter hver oppdatering.
    private func applyRules() async {
        let rules = settings.rules.filter(\.enabled)
        guard !rules.isEmpty else { return }
        // En regel som har gitt opp en e-post (mappa finnes ikke o.l.), prøver ikke igjen på den før regelen endres
        // eller «Kjør nå» trykkes – ellers ble e-posten skjult på nytt ved hver oppdatering (gk-brev-23)
        await runRules(items.compactMap { item in
            regelAvSegSelv(item, rules).flatMap { regelHarGittOpp($0, item) ? nil : ($0, item) }
        })
    }

    // MARK: Hentet tilbake til innboksen (kontroll 26.12.2026)
    // Før tok reglene e-posten ut igjen ved neste oppdatering: «Til innboks» på en e-post en regel hadde arkivert,
    // gjorde ingenting Tor kunne se, og en e-post han reddet fra papirkurven, ble slettet på nytt. Nå merkes den på
    // serveren (`MailService.hentetTilbakeMerke`, så den andre enheten også lar den ligge) og huskes her. «Kjør nå» og en ny regel tar den fortsatt.

    private static let hentetTilbakeNøkkel = "brev.hentetTilbake"
    /// Message-ID-ene til det som er hentet tilbake herfra (de nyeste 500) – for servere uten egne merker, og til merket er lest
    private var hentetTilbake: [String] = UserDefaults.standard.stringArray(forKey: MailStore.hentetTilbakeNøkkel) ?? []

    func merkHentetTilbake(_ messageID: String?) {
        guard let mid = messageID, !mid.isEmpty, !hentetTilbake.contains(mid) else { return }
        hentetTilbake = Array((hentetTilbake + [mid]).suffix(500))
        UserDefaults.standard.set(hentetTilbake, forKey: Self.hentetTilbakeNøkkel)
    }

    func erHentetTilbake(_ item: MailItem) -> Bool {
        if item.info.flags.contains(where: { f in
            if case .custom(let navn) = f { return navn.caseInsensitiveCompare(MailService.hentetTilbakeMerke) == .orderedSame }
            return false
        }) { return true }
        guard let mid = item.info.messageId?.description, !mid.isEmpty else { return false }
        return hentetTilbake.contains(mid)
    }

    /// Regelen som skal kjøres av seg selv på e-posten: den første som passer. En regel som tar e-posten ut av innboksen,
    /// kjøres ikke på det Tor selv har hentet tilbake dit.
    private func regelAvSegSelv(_ item: MailItem, _ rules: [MailRule]) -> MailRule? {
        guard let regel = rules.first(where: { $0.applies(to: item) }) else { return nil }
        if regel.effectiveActions.contains(where: \.removesFromInbox), erHentetTilbake(item) { return nil }
        return regel
    }

    /// ID-ene til e-post som første regel som passer, tar ut av innboksen
    private func ruleRemovals(_ list: [MailItem]) -> Set<String> {
        let rules = settings.rules.filter(\.enabled)
        guard !rules.isEmpty else { return [] }
        var out = Set<String>()
        for item in list {
            if let rule = regelAvSegSelv(item, rules), !regelHarGittOpp(rule, item),
               rule.effectiveActions.contains(where: { $0.removesFromInbox }) {
                out.insert(item.id)
            }
        }
        return out
    }

    /// Kjører én regel på alt som passer nå (knappen «Kjør nå» i regeleditoren)
    func runNow(_ rule: MailRule) async -> Int {
        let hits = items.filter { rule.applies(to: $0) }
        // «Kjør nå» prøver også e-post regelen tidligere ga opp
        for h in hits where regelFeilet[h.id] != nil { regelFeilet[h.id] = nil; ruleFailures[h.id] = nil }
        lagreRegelFeil()
        if await kjørMedAngre(rule, hits) { return hits.count }
        if rule.effectiveActions.contains(where: \.removesFromInbox) { hiddenByRule.formUnion(hits.map(\.id)) }
        await runRules(hits.map { (rule, $0) }, alltid: true)
        return hits.count
    }

    /// Kjører reglene på ny e-post som er hentet i bakgrunnen. Gir tilbake ID-ene til e-post som ikke skal varsles
    /// (alt en regel arkiverer, sletter, flytter eller merker som lest).
    func applyRulesInBackground(_ fresh: [MailItem]) async -> Set<String> {
        let rules = settings.rules.filter(\.enabled)
        var quiet = Set<String>()
        var hits: [(MailRule, MailItem)] = []
        for item in fresh {
            guard let rule = regelAvSegSelv(item, rules) else { continue }
            if rule.silences { quiet.insert(item.id) }
            hits.append((rule, item))
        }
        await runRules(hits)
        return quiet
    }

    /// Kjører én regel på én e-post (fra «Lag regel» → «Bruk også på disse nå»)
    func runRule(_ rule: MailRule, on item: MailItem) async { await runRules([(rule, item)], alltid: true) }

    /// E-post en ny regel skal ta ut av innboksen: skjult med en gang mens serveren jobber (Tor 1.12.2026)
    @Published private(set) var hiddenByRule: Set<String> = []
    /// E-post regelen ikke fikk flyttet: vises igjen med rødt emne og denne teksten
    @Published private(set) var ruleFailures: [String: String] = [:]
    /// Feil fra serveren for e-post som en regel jobber med
    private var ruleErrors: [String: String] = [:]

    // MARK: Regler serveren ikke fikk utført (feiljakt 2026-12-12-gk-brev-23)
    // Før: regelen skjulte e-posten, køen ga opp stille etter 30 forsøk, og neste oppdatering skjulte den igjen.
    // Nå huskes det (lagret) at regelen ga opp denne e-posten. Den står i innboksen med rød tekst, Tor får én
    // melding, og regelen prøver ikke igjen på den før regelen endres (annen mappe) eller «Kjør nå» trykkes.

    private struct RegelFeil: Codable { var regel: UUID; var mappe: String; var tekst: String; var dato: Date }
    private static let regelFeilNøkkel = "brev.regel.feilet"
    private var regelFeilet: [String: RegelFeil] = MailStore.lesRegelFeil()

    private static func lesRegelFeil() -> [String: RegelFeil] {
        guard let data = UserDefaults.standard.data(forKey: regelFeilNøkkel),
              let map = try? JSONDecoder().decode([String: RegelFeil].self, from: data) else { return [:] }
        return map
    }

    private func lagreRegelFeil() {
        if regelFeilet.count > 300 {
            let eldste = regelFeilet.sorted { $0.value.dato < $1.value.dato }.prefix(regelFeilet.count - 300).map(\.key)
            for k in eldste { regelFeilet[k] = nil }
        }
        if let data = try? JSONEncoder().encode(regelFeilet) { UserDefaults.standard.set(data, forKey: Self.regelFeilNøkkel) }
    }

    private func regelHarGittOpp(_ rule: MailRule, _ item: MailItem) -> Bool {
        guard let f = regelFeilet[item.id] else { return false }
        return f.regel == rule.id && f.mappe == rule.folder
    }

    private func regelGaOpp(itemID: String, regel: UUID, navn: String, mappe: String, kind: PendingAction.Kind, feil: String) {
        let hva = kind == .trash ? "slettet" : kind == .move ? "flyttet" : "arkivert"
        let tekst = "Ble ikke \(hva) av regelen «\(navn)»: \(feil)"
        let ny = regelFeilet[itemID] == nil
        regelFeilet[itemID] = RegelFeil(regel: regel, mappe: mappe, tekst: tekst, dato: Date())
        lagreRegelFeil()
        ruleFailures[itemID] = tekst
        hiddenByRule.remove(itemID)
        guard ny else { return }
        actionError = "En e-post ligger fortsatt i innboksen. " + tekst
            + (kind == .move && !mappe.isEmpty ? " Finnes mappa «\(mappe)»? Rett regelen under Regler." : "")
    }

    /// Serveren svarte, men sa nei (mappa finnes ikke o.l.). Nettfeil, tidsavbrudd og «prøv igjen senere» teller ikke.
    static func serverSaNei(_ error: Error) -> Bool {
        if error is UndefinedFolderError { return true }
        guard let imap = error as? IMAPError else { return false }
        switch imap {
        case .connectionFailed, .timeout, .greetingFailed, .loginFailed, .authFailed, .logoutFailed: return false
        default:
            let tekst = String(describing: imap).uppercased()
            return !["UNAVAILABLE", "INUSE", "LIMIT", "SERVERBUG", "TRY AGAIN", "TEMPORAR"].contains { tekst.contains($0) }
        }
    }

    // MARK: Lest/stjerne fra regler bare én gang (feiljakt 2026-12-07-gj-b08-09)

    private static let regelBruktNøkkel = "brev.regel.brukt"
    /// «<e-post-id>|lest» og «<e-post-id>|stjerne» som en regel allerede har gjort (de nyeste 5000)
    private var regelBrukt: [String] = UserDefaults.standard.stringArray(forKey: "brev.regel.brukt") ?? []

    // MARK: Endringer her mens en oppdatering pågår (feiljakt 2026-12-12-gk-brev-26)

    /// Arkivert, slettet eller flyttet her (id → når serveren tok imot det)
    private var fjernetLokalt: [String: Date] = [:]
    /// Merket lest/ulest eller stjerne her (id → verdi og når)
    private var lestLokalt: [String: (verdi: Bool, når: Date)] = [:]
    private var stjerneLokalt: [String: (verdi: Bool, når: Date)] = [:]

    private func lokalEndring(lest: Bool, _ id: String) { lestLokalt[id] = (lest, Date()) }
    private func lokalEndring(stjerne: Bool, _ id: String) { stjerneLokalt[id] = (stjerne, Date()) }

    /// En oppdatering som startet før endringen nådde serveren, kan ha fått den gamle tilstanden: da gjelder
    /// det som er gjort her. Endringer fra mer enn 15 sekunder før oppdateringen startet, har serveren fått.
    private func medLokaleEndringer(_ hentet: [MailItem], startet: Date) -> [MailItem] {
        let grense = startet.addingTimeInterval(-15)
        let gammel = Date().addingTimeInterval(-600)
        fjernetLokalt = fjernetLokalt.filter { $0.value > gammel }
        lestLokalt = lestLokalt.filter { $0.value.når > gammel }
        stjerneLokalt = stjerneLokalt.filter { $0.value.når > gammel }
        let venter = merkeKø.poster
        guard !fjernetLokalt.isEmpty || !lestLokalt.isEmpty || !stjerneLokalt.isEmpty || !venter.isEmpty else { return hentet }
        return hentet.compactMap { m in
            if let når = fjernetLokalt[m.id], når > grense { return nil }
            var m = m
            if let l = lestLokalt[m.id], l.når > grense { m.isSeen = l.verdi }
            if let f = stjerneLokalt[m.id], f.når > grense { m.isFlagged = f.verdi }
            // Venter på å komme til serveren: det Tor gjorde her gjelder
            if let e = venter[m.id] {
                if let lest = e.lest { m.isSeen = lest }
                if let festet = e.festet { m.isFlagged = festet }
            }
            return m
        }
    }

    /// Ny regel brukt på e-post som ligger der nå. Det som skal ut av innboksen skjules med en gang
    /// og tas én og én i bakgrunnen. Feiler noe, kommer det tilbake etter et minutt med rødt emne.
    /// Teksten på «Kjør regelen nå» (skisse A, Tor 21.12.2026): antallet og hva som skjer, f.eks. «Arkiver 42 e-poster nå».
    /// Knappen er grå ved 0.
    static func kjørNåTekst(_ rule: MailRule, antall: Int) -> String {
        let e = antall == 1 ? "1 e-post" : "\(antall) e-poster"
        let acts = rule.effectiveActions
        if acts.contains(.forward) { return "Videresend \(e) nå" }
        if acts.contains(.trash) { return "Slett \(e) nå" }
        if acts.contains(.move) {
            let mappe = rule.folder.split(separator: "/").last.map(String.init) ?? rule.folder
            return "Flytt \(e) til \(mappe) nå"
        }
        if acts.contains(.archive) { return "Arkiver \(e) nå" }
        if acts.contains(.markRead) { return "Merk \(e) som lest nå" }
        if acts.contains(.flag) { return "Fest \(e) nå" }
        return "Kjør regelen på \(e) nå"
    }

    /// Regler som arkiverer, sletter eller flytter, kjørt på e-post som alt ligger i innboksen («Kjør regelen nå»
    /// og «Bruk også på disse nå»): går via angre-boblen, som når du gjør det selv (gk-brev-4-12, skisse A
    /// Tor 21.12.2026). Merk som lest/fest kjøres som før. Videresending kan ikke angres og tas ikke her (false).
    /// Ingen poeng for arkivering gjort av en regel.
    private func kjørMedAngre(_ rule: MailRule, _ hits: [MailItem]) async -> Bool {
        let acts = rule.effectiveActions
        guard !hits.isEmpty, !acts.contains(.forward), let fjerner = acts.first(where: \.removesFromInbox) else { return false }
        let andre = acts.filter { !$0.removesFromInbox && $0 != .silence }
        if !andre.isEmpty {
            var resten = rule
            resten.actions = andre
            resten.action = andre[0]
            await runRules(hits.map { (resten, $0) }, alltid: true)
        }
        for h in hits {
            ruleFailures[h.id] = nil
            switch fjerner {
            case .trash:
                dropFromIndex(h)
                await remove(h, undoable: true, kind: .trash, poengGis: false) { try await $0.trash(h.uid, in: h.folder) }
            case .move:
                await remove(h, undoable: true, kind: .move, target: rule.folder, poengGis: false) {
                    try await $0.move(h.uid, to: rule.folder, in: h.folder)
                }
            default:
                await remove(h, undoable: true, kind: .archive, poengGis: false) { try await $0.archive(h.uid, in: h.folder) }
            }
        }
        // Angres kjøringen, skal regelen ikke ta de samme e-postene igjen av seg selv ved neste oppdatering
        if var boble = undoBubble {
            let tatt = Set(hits.map(\.id))
            for i in boble.entries.indices where tatt.contains(boble.entries[i].item.id) { boble.entries[i].fraRegel = true }
            undoBubble = boble
        }
        let e = hits.count == 1 ? "1 e-post" : "\(hits.count) e-poster"
        switch fjerner {
        case .trash: navngiAngreBoble("\(e) slettet")
        case .move: navngiAngreBoble("\(e) flyttet")
        default: navngiAngreBoble("\(e) arkivert")
        }
        return true
    }

    func applyNewRule(_ rule: MailRule, to hits: [MailItem]) {
        guard !hits.isEmpty else { return }
        // Arkiverer/sletter/flytter regelen: via angre-boblen (gk-brev-4-12)
        let acts = rule.effectiveActions
        if !acts.contains(.forward), acts.contains(where: \.removesFromInbox) {
            Task { _ = await kjørMedAngre(rule, hits) }
            return
        }
        let removes = rule.effectiveActions.contains { $0.removesFromInbox }
        let ids = hits.map(\.id)
        if removes {
            hiddenByRule.formUnion(ids)
            for id in ids { ruleFailures[id] = nil }
        }
        Task {
            let started = Date()
            await runRules(hits.map { (rule, $0) }, alltid: true)
            guard removes else { return }
            // Gi serveren (og køen uten nett) inntil et minutt før vi sier fra
            let wait = 60 - Date().timeIntervalSince(started)
            if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
            var failed: [String: String] = [:]
            for hit in hits {
                let stillHere = items.contains { $0.id == hit.id }
                    || folderItems.values.contains { $0.contains { $0.id == hit.id } }
                let queued = pendingActions.contains { $0.itemID == hit.id }
                guard stillHere || queued else { continue }
                if queued && !stillHere && hit.folder == "INBOX" {
                    // Ligger fortsatt i køen: vis den i lista igjen til køen får det til
                    items.append(hit)
                    items.sort { $0.date > $1.date }
                }
                let what = rule.effectiveActions.contains(.trash) ? "slettet"
                    : rule.effectiveActions.contains(.move) ? "flyttet" : "arkivert"
                failed[hit.id] = "Ble ikke \(what) av regelen «\(rule.name)»"
                    + (ruleErrors[hit.id].map { ": \($0)" } ?? (queued ? " – venter på nett, prøver igjen." : "."))
                ruleErrors[hit.id] = nil
            }
            hiddenByRule.subtract(ids)
            ruleFailures.merge(failed) { $1 }
        }
    }

    /// Kjører regler på mange e-poster samtidig (Tor 2.12.2026: én og én tok over et minutt for 30 e-poster).
    /// Alt som skal ut av innboksen tas ut av lista med en gang, og serveren får én kommando per konto,
    /// mappe og handling i stedet for én per e-post.
    /// `alltid`: Tor har bedt om det selv («Kjør nå», ny regel) – da merkes lest/stjerne også på e-post regelen
    /// har merket før. Ellers gjøres lest/stjerne bare én gang per e-post, så det Tor selv merker ulest eller
    /// fjerner stjerne fra, får være i fred ved neste oppdatering (feiljakt 2026-12-07-gj-b08-09).
    private func runRules(_ hits: [(MailRule, MailItem)], alltid: Bool = false) async {
        guard !hits.isEmpty else { return }
        // Det som skal ut, forsvinner fra lista før noe annet skjer
        var ut: [(kind: PendingAction.Kind, target: String?, item: MailItem, rule: MailRule)] = []
        for (rule, item) in hits {
            let a = rule.effectiveActions
            if a.contains(.trash) { ut.append((.trash, nil, item, rule)) }
            else if a.contains(.move), !rule.folder.isEmpty { ut.append((.move, rule.folder, item, rule)) }
            else if a.contains(.archive) { ut.append((.archive, nil, item, rule)) }
        }
        hiddenByRule.formUnion(ut.map(\.item.id))

        // Lest, stjerne og videresending først (lest samlet per konto og mappe)
        var lest: [MailItem] = []
        var brukt = Set(regelBrukt)
        var nyttBrukt: [String] = []
        for (rule, item) in hits {
            for action in rule.effectiveActions where !action.removesFromInbox {
                switch action {
                case .markRead:
                    let k = item.id + "|lest"
                    guard alltid || !brukt.contains(k) else { continue }
                    if brukt.insert(k).inserted { nyttBrukt.append(k) }
                    if !item.isSeen { lest.append(item) }
                case .flag:
                    let k = item.id + "|stjerne"
                    guard alltid || !brukt.contains(k) else { continue }
                    if brukt.insert(k).inserted { nyttBrukt.append(k) }
                    if !item.isFlagged { await toggleFlag(item) }
                case .forward: await forwardByRule(item, to: rule.forwardTo ?? "")
                default: break   // .silence: bare ingen varsel
                }
            }
        }
        if !nyttBrukt.isEmpty {
            regelBrukt = Array((regelBrukt + nyttBrukt).suffix(5000))
            UserDefaults.standard.set(regelBrukt, forKey: Self.regelBruktNøkkel)
        }
        for gruppe in Dictionary(grouping: lest, by: { "\($0.accountID)|\($0.folder)" }).values {
            guard let first = gruppe.first, let svc = service(first.accountID) else { continue }
            for i in gruppe {
                update(i.id) { $0.isSeen = true }
                lokalEndring(lest: true, i.id)
            }
            try? await svc.setSeen(uids: gruppe.map(\.uid), true, in: first.folder)
        }

        // Så alt som skal ut av innboksen: én kommando per konto, mappe og handling
        let grupper = Dictionary(grouping: ut) { "\($0.item.accountID)|\($0.item.folder)|\($0.kind)|\($0.target ?? "")" }
        for gruppe in grupper.values {
            guard let first = gruppe.first, let svc = service(first.item.accountID) else { continue }
            let liste = gruppe.map(\.item)
            let ider = Set(liste.map(\.id))
            let fjernet = items.filter { ider.contains($0.id) }
            items.removeAll { ider.contains($0.id) }
            for f in folderItems.keys { folderItems[f]?.removeAll { ider.contains($0.id) } }
            searchResults.removeAll { ider.contains($0.id) }
            let uids = liste.map(\.uid), mappe = first.item.folder
            do {
                switch first.kind {
                case .trash: try await svc.trash(uids: uids, in: mappe)
                case .move: try await svc.move(uids: uids, to: first.target ?? "INBOX", in: mappe)
                case .archive: try await svc.archive(uids: uids, in: mappe)
                }
                for item in liste {
                    if first.kind == .trash { dropFromIndex(item) }
                    mirrorRemoval(item.info.messageId?.description, from: item.accountID)
                    bodies[item.id] = nil
                    if snoozed[item.id] != nil { fjernUtsettelse(item) }
                    fjernetLokalt[item.id] = Date()
                    if regelFeilet[item.id] != nil { regelFeilet[item.id] = nil; ruleFailures[item.id] = nil; lagreRegelFeil() }
                }
            } catch where !Self.needsUser(error) {
                // Uten nett, eller serveren sa nei (f.eks. mappa finnes ikke): borte fra lista nå og prøves igjen
                // fra køen. Gir køen opp, kommer e-posten tilbake i innboksen med rød tekst og en melding (gk-brev-23)
                for h in gruppe { enqueue(h.item, first.kind, target: first.target, regel: h.rule) }
            } catch {
                // Serveren sa nei: tilbake i lista (refresh viser dem igjen og sier fra)
                items.append(contentsOf: fjernet)
                items.sort { $0.date > $1.date }
                for item in liste { ruleErrors[item.id] = Self.describe(error) }
                hiddenByRule.subtract(ider)
            }
        }
    }

    /// Videresender én gang per e-post (husker hva som er sendt, så det ikke sendes på nytt)
    /// Fakturaer sendt til Fiken i denne økten (for å oppdatere visningen med en gang)
    @Published private(set) var fikenSent: Set<String> = []
    /// E-poster som alt er sjekket mot serveren denne økta (én spørring per e-post)
    private var fikenSjekket: Set<String> = []

    /// Regningen er registrert i Fiken med «Betal i Fiken» (PDF-en ligger på kjøpet): da er den i Fiken, og
    /// «Send til Fiken» skal ikke stå grønn og kunne sende samme faktura en gang til (fl-brev-01). Merkes som
    /// sendt – også på serveren, så den andre enheten vet det.
    func merkLagtIFiken(_ item: MailItem) {
        guard Fiken.sentDate(item) == nil else { return }
        Fiken.markSent(item)
        fikenSent.insert(Fiken.key(item))
    }

    /// Er fakturaen alt sendt til Fiken – fra en annen enhet, eller ligger samme fil (sha256) alt i Fiken-innboksen eller
    /// på et ført kjøp? Da viser kortet «Sendt til Fiken» i stedet for å spørre igjen (Tor 18.12.2026).
    func sjekkFikenSendt(_ item: MailItem, _ files: [MessagePart]) async {
        let nokkel = Fiken.key(item)
        guard Fiken.sentDate(item) == nil, !fikenSjekket.contains(nokkel) else { return }
        fikenSjekket.insert(nokkel)
        let deler = files
        let shaer = await Task.detached(priority: .utility) {
            deler.compactMap { $0.decodedData() }.filter { $0.count > 200 }.map { VedleggFakta.sha($0) }
        }.value
        guard let d = try? await PushAPI.rpc("brev_fiken_sendt_sjekk", ["p_nokkel": nokkel, "p_sha256": shaer]) else {
            fikenSjekket.remove(nokkel)   // nettfeil: prøv igjen neste gang e-posten åpnes
            return
        }
        // Svaret er et tall (tidspunktet) eller null (ikke sendt)
        guard let t = try? JSONDecoder().decode(Double.self, from: d) else { return }
        Fiken.markSent(key: nokkel, dato: Date(timeIntervalSince1970: t), tilServer: false)
        fikenSent.insert(nokkel)
    }

    /// «Send til Fiken»: videresender e-posten med vedleggene til Fiken-adressen (Tor 1.12.2026)
    /// «Send til Fiken» uten Fiken-adresse: spør om adressen først, så sendes e-posten (Tor 2.12.2026)
    @Published var fikenAddressPrompt: MailItem?

    /// E-poster som sendes til Fiken akkurat nå: et nytt trykk på samme e-post avvises (gjennomgangen 7.12.2026)
    @Published private(set) var senderTilFiken: Set<String> = []
    /// Pågående lagring av «Ikke spam»-avsendere, per adresse
    private var ikkeSpamLagring: [String: Task<Void, Never>] = [:]

    func sendToFiken(_ item: MailItem) async {
        guard !senderTilFiken.contains(item.id) else { return }
        // Alt i Fiken (sendt, eller registrert med «Betal i Fiken»): aldri samme faktura to ganger (fl-brev-01)
        guard Fiken.sentDate(item) == nil else { return }
        senderTilFiken.insert(item.id)
        defer { senderTilFiken.remove(item.id) }
        let target = settings.fikenAddress.trimmingCharacters(in: .whitespaces)
        guard target.contains("@") else {
            fikenAddressPrompt = item
            return
        }
        guard let account = accounts.account(item.accountID) else {
            actionError = "Fant ikke kontoen e-posten ligger i."
            return
        }
        let sending = accounts.sendingAccount(for: account.id) ?? account
        do {
            let message = try await message(for: item)
            let context = ComposeContext.forward(item, message)
            var files = ComposeContext.forwardAttachments(message)
            // Faktura som nettside (Tor 7.12.2026): hent PDF-en bak lenka og send bare den (ikke logoen i e-posten)
            if FikenLenkefaktura.gjelder(item) {
                guard let url = FikenLenkefaktura.lenke(i: message) else {
                    actionError = FikenLenkefaktura.Feil.ingenLenke.localizedDescription
                    return
                }
                do {
                    let pdf = try await FikenLenkefaktura.delt.pdf(url)
                    files = [Attachment(filename: FikenLenkefaktura.filnavn(item), mimeType: "application/pdf", data: pdf.data)]
                } catch {
                    actionError = "Fikk ikke hentet PDF-en fra fakturalenka: " + Self.describe(error)
                    return
                }
            }
            guard !files.isEmpty else {
                actionError = "Fant ingen vedlegg å sende til Fiken."
                return
            }
            var email = Email(
                sender: EmailAddress(name: sending.displayName.isEmpty ? nil : sending.displayName, address: sending.email),
                recipients: [EmailAddress(address: target)],
                subject: context.subject,
                textBody: context.body,
                attachments: files
            )
            // Ligger samme faktura alt usendt i utboksen (nettet falt ut sist), sendes den – ikke en kopi til
            // (gjennomgang 12.12.2026: nytt trykk ga to like bilag i Fiken)
            let kilde = String(Fiken.key(item).filter { $0.isASCII && !$0.isNewline }.prefix(200))
            email.additionalHeaders = ["X-Brev-Fiken": "faktura", "X-Brev-Fiken-Kilde": kilde]
            var entry = OutboxEntry(email, accountID: sending.id, draft: nil)
            entry.sendAfter = nil
            if let ventende = outbox.first(where: { $0.headers?["X-Brev-Fiken-Kilde"] == kilde && $0.delivered != true }) {
                entry.removeFiles()   // vedleggsfilene til den nye oppføringen trengs ikke
                entry = ventende
            } else {
                outbox.append(entry)
                OutboxEntry.saveAll(outbox)
            }
            await send(entry.id)
            // Merkes som sendt bare når serveren har tatt imot den (Tor 4.12.2026: ingen respons på knappen)
            if let left = outbox.first(where: { $0.id == entry.id }), left.delivered != true {
                actionError = "Fakturaen ligger i utboksen og er ikke sendt ennå"
                    + (left.lastError.map { ": \($0)" } ?? ". Den sendes når nettet er tilbake.")
                // Regnskap får beskjed når utboksen har levert den – før ble det glemt helt når sendingen ikke gikk
                // med en gang, så søknaden og kontingentbilaget manglet i Regnskap (kontroll 22.12.2026)
                var jobber: [[String: Any]] = []
                if Fiken.erKontingentfordeling(item) { jobber.append(kontingentParams(item, files)) }
                if var p = soknadParams(item, files, sendtID: entry.messageID) {
                    p[KontingentKø.rpcNøkkel] = "regnskap_soknad_ny"
                    jobber.append(p)
                }
                FikenEtterarbeid.vent(kilde, jobber)
                return
            }
            Fiken.markSent(item)
            fikenSent.insert(Fiken.key(item))
            if Fiken.erKontingentfordeling(item) { await kobleKontingent(item, files) }
            // Regnskap skal se filene som ÉN søknad om utgiftsdekning (Tor 7.12.2026)
            if let params = soknadParams(item, files, sendtID: entry.messageID) {
                // Feiler dette, ser ikke Regnskap søknaden – si fra i stedet for å tie (feiljakt 9.12.2026)
                do { _ = try await PushAPI.rpc("regnskap_soknad_ny", params) }
                catch { actionError = "Sendt til Fiken, men Regnskap fikk ikke beskjed om søknaden. Registrer den i Regnskap selv." }
            }
        } catch {
            actionError = "Fikk ikke hentet fakturaen: " + Self.describe(error)
        }
    }

    /// Kontingentfordelingen fra forbundet (Tor 6.12.2026): Regnskap skal koble bilaget til innbetalingen fra
    /// forbundet. Oslo-beløpet leses av PDF-en her på enheten (gratis) og lagres med filnavnet i regnskap_bilag_kobling.
    private func kobleKontingent(_ item: MailItem, _ files: [Attachment]) async {
        let params = kontingentParams(item, files)
        do {
            try await PushAPI.rpc("regnskap_bilag_kobling_ny", params)
        } catch {
            // E-posten står alt som sendt – legg koblingen i kø og prøv igjen når appen blir aktiv (feiljakt 12.12)
            KontingentKø.legg(params)
            actionError = "Koblingen til Regnskap ble ikke lagret: \(MailStore.describe(error)) Brev prøver igjen senere."
        }
    }

    /// Søknaden om utgiftsdekning, slik Regnskap vil ha den. nil = e-posten er ikke en søknad
    private func soknadParams(_ item: MailItem, _ files: [Attachment], sendtID: String?) -> [String: Any]? {
        guard Fiken.erUtgiftsdekning(item), let mid = item.info.messageId?.description else { return nil }
        // Med Message-ID på videresendingen: Regnskap leser filene fra det som faktisk gikk til Fiken, ikke
        // fra originalen – der ligger bilder som IMG_0189.JPG innebygd og kommer ikke med i innsamlingen (Tor 9.12.2026)
        var params: [String: Any] = [
            "p_message_id": mid, "p_emne": item.subject, "p_person": item.senderName,
            "p_filnavn": files.map(\.filename),
        ]
        if let sendtID { params["p_sendt_message_id"] = sendtID }
        return params
    }

    private func kontingentParams(_ item: MailItem, _ files: [Attachment]) -> [String: Any] {
        let pdf = files.first { $0.filename.lowercased().hasSuffix(".pdf") }
        let belop = pdf.flatMap { Fiken.osloBelop(iPDF: $0.data) }
        let iso = ISO8601DateFormatter().string(from: item.date)
        return [
            "p_type": "nlf-kontingent", "p_filnavn": pdf?.filename ?? item.subject, "p_emne": item.subject,
            "p_belop": belop.map { $0 as Any } ?? NSNull(), "p_epost_dato": iso, "p_message_id": Fiken.key(item),
        ]
    }

    /// Prøver koblinger til Regnskap som feilet tidligere på nytt.
    func flushKontingentKø() async {
        // Fjernes etter message-id, ikke plass i lista (feiljakt 2026-12-13-brev-kontingentko): lista kan endres mens vi venter
        for params in KontingentKø.alle() {
            var p = params
            let rpc = p.removeValue(forKey: KontingentKø.rpcNøkkel) as? String ?? "regnskap_bilag_kobling_ny"
            if (try? await PushAPI.rpc(rpc, p)) != nil { KontingentKø.fjern(params) }
        }
    }

    @Published var fikenAngre: Angring?

    func dismissFiken(_ item: MailItem) {
        withAnimation(.snappy) {
            Fiken.dismiss(item)
            fikenSent.insert("ikke:" + Fiken.key(item))   // tegner visningen på nytt
        }
        // Boblen i åpen e-post (Tor 22.12.2026: × fjerner Fiken-seksjonen, med angring)
        fikenAngre = Angring(tekst: "Ikke faktura", fjernet: [], tilbake: { [weak self] in
            withAnimation(.snappy) {
                Fiken.angreDismiss(item)
                self?.fikenSent.remove("ikke:" + Fiken.key(item))
            }
        })
    }

    /// EHF fra Fiken videre som PDF (Tor 5.12.2026, se FikenEHF): sendes fra kontoen varselet kom til.
    /// Svarer true bare når serveren har tatt imot e-posten – først da slettes EHF-en i Fiken.
    func sendEHF(fra item: MailItem, til: EmailAddress, emne: String, tekst: String, pdf: Data, filnavn: String) async -> Bool {
        await sendVidere(fra: item, til: til, emne: emne, tekst: tekst,
                         vedlegg: [Attachment(filename: filnavn, mimeType: "application/pdf", data: pdf)], merke: "videresendt")
    }

    /// Sender et bilag videre fra kontoen e-posten kom til – EHF-PDF-er og hytteregninger (Tor 21.12.2026) bruker
    /// den samme sendingen og det samme kortet
    func sendVidere(fra item: MailItem, til: EmailAddress, emne: String, tekst: String, vedlegg: [Attachment],
                    merke: String, hytteKilde: String? = nil) async -> Bool {
        // Samme hytteregning ligger alt i utboksen: ikke én til (fe-brev-02)
        if let hytteKilde, outbox.contains(where: { $0.headers?[HytteSendt.overskrift] == hytteKilde }) { return false }
        guard let account = accounts.account(item.accountID) else {
            actionError = "Fant ikke kontoen e-posten ligger i."
            return false
        }
        let sending = accounts.sendingAccount(for: account.id) ?? account
        var email = Email(
            sender: EmailAddress(name: sending.displayName.isEmpty ? nil : sending.displayName, address: sending.email),
            recipients: [til],
            subject: emne,
            textBody: tekst,
            attachments: vedlegg.isEmpty ? nil : vedlegg
        )
        email.additionalHeaders = ["X-Brev-EHF": merke]
        if let hytteKilde { email.additionalHeaders?[HytteSendt.overskrift] = hytteKilde }
        var entry = OutboxEntry(email, accountID: sending.id, draft: nil)
        entry.sendAfter = nil
        outbox.append(entry)
        OutboxEntry.saveAll(outbox)
        // Merkes idet den legges i utboksen, på enheten og på serveren: går ikke sendingen gjennom med en gang,
        // sender utboksen den selv senere, og et nytt trykk (her eller på den andre enheten) ga to e-poster (fe-brev-02)
        if let hytteKilde { HytteSendt.merk(hytteKilde) }
        await send(entry.id)
        if let left = outbox.first(where: { $0.id == entry.id }), left.delivered != true {
            actionError = "E-posten ligger i utboksen og er ikke sendt ennå"
                + (left.lastError.map { ": \($0)" } ?? ". Den sendes når nettet er tilbake.")
            return false
        }
        return true
    }

    private func forwardByRule(_ item: MailItem, to address: String) async {
        let target = address.trimmingCharacters(in: .whitespaces)
        guard target.contains("@") else { return }
        let key = "brev.regel.videresendt"
        // Liste i rekkefølge (ikke Set): suffix(2000) skal beholde de nyeste, ikke 2000 tilfeldige
        var done = UserDefaults.standard.stringArray(forKey: key) ?? []
        // Samme e-post i flere mapper/kontoer (Gmail) har samme Message-ID: sendes én gang (gk-brev-1-16)
        let midNøkkel = item.info.messageId.map { "m:" + $0.description + "|" + target.lowercased() }
        guard !done.contains(item.id), !(midNøkkel.map(done.contains) ?? false),
              let account = accounts.account(item.accountID) else { return }
        let sending = accounts.sendingAccount(for: account.id) ?? account
        // Uten innholdet ville videresendingen gått ut tom og uten vedlegg. Ikke merket ferdig: prøves ved neste oppdatering
        guard let message = try? await message(for: item) else { return }
        // Både iPhone og Mac kjører reglene: serveren avgjør hvem som sender (feiljakt gk-brev-36).
        // Uten Message-ID eller uten gjøreliste-innlogging gjelder lista på denne enheten som før.
        if let mid = item.info.messageId?.description, !mid.isEmpty {
            switch await RegelVideresendt.krev(messageID: mid, til: target) {
            case .min: break
            case .ikkeInnlogget:
                // Uten innlogging kan ikke serveren avgjøre hvem som sender. Da sender bare iPhone, så Mac og iPhone
                // ikke begge sender til tredjepart (gk-brev-1-16)
                #if os(macOS)
                return
                #else
                break
                #endif
            case .alleredeSendt:
                done.append(item.id)
                UserDefaults.standard.set(Array(done.suffix(2000)), forKey: key)
                return
            case .ukjent: return   // fikk ikke svar: prøves ved neste oppdatering
            }
        }
        let context = ComposeContext.forward(item, message)
        var email = Email(
            sender: EmailAddress(name: sending.displayName.isEmpty ? nil : sending.displayName, address: sending.email),
            recipients: [EmailAddress(address: target)],
            subject: context.subject,
            textBody: context.body,
            attachments: context.attachments.isEmpty ? nil : context.attachments
        )
        email.additionalHeaders = ["X-Brev-Regel": "videresend"]
        var entry = OutboxEntry(email, accountID: sending.id, draft: nil)
        entry.sendAfter = nil
        outbox.append(entry)
        OutboxEntry.saveAll(outbox)
        done.append(item.id)
        if let midNøkkel { done.append(midNøkkel) }
        UserDefaults.standard.set(Array(done.suffix(2000)), forKey: key)
        if let mid = item.info.messageId?.description, !mid.isEmpty { await RegelVideresendt.ferdig(messageID: mid, til: target) }
        await flushOutbox()
    }

    // MARK: Angre-boble etter arkiver/slett/flytt

    struct UndoBubble: Identifiable, Equatable {
        /// `samtale`: bare hentet til leseren (`samtaleTillegg`), ligger ikke i noen liste
        enum Place: Equatable { case inbox(Int), folder(SpecialFolder, Int), search, samtale }
        struct Entry: Equatable {
            let actionID: UUID; let item: MailItem; let place: Place
            /// Var utsatt til: settes tilbake ved Angre
            var utsatt: Date?
            /// Sto også i søketreffene: Angre legger den tilbake der
            var iSøket = false
            /// Tatt ut av «Kjør regelen nå» eller en ny regel: etter Angre lar regelen den ligge (kontroll 26.12.2026)
            var fraRegel = false
        }
        let id = UUID()
        var text: String
        var entries: [Entry]
        /// Poengene arkiveringen gir (vises i boblen)
        var poeng = 0
        /// «Ikke spam»: avsenderen som ble lagt på lista (fjernes igjen ved Angre)
        var ikkeSpamAdresse: String?
        /// «Ikke spam»: flyttingene som venter og radene som er merket grønne (angres sammen)
        var ikkeSpamHandlinger: [UUID] = []
        var ikkeSpamRader: [String] = []
        var ikkeSpamMids: [String] = []
        let created = Date()
        static func == (a: UndoBubble, b: UndoBubble) -> Bool { a.id == b.id && a.entries.count == b.entries.count }
    }

    /// «Arkivert · Angre» nederst i 6 sekunder
    @Published private(set) var undoBubble: UndoBubble?
    static let undoSeconds: Double = 6   // Tor 16.12.2026: 6 sekunder

    /// E-post som arkiveres/slettes fra leseren: raden glir synlig ut når du er tilbake i lista (Tor 1.12.2026)
    @Published var leaving: [String: SwipeAction] = [:]
    /// Tid til lista er fremme igjen etter «tilbake»
    static let leaveDelay: Double = 0.4
    /// Tid raden bruker på å gli ut
    static let leaveDuration: Double = 0.45

    /// Invitasjonen i e-posten som er åpen, til kalenderknappen i leseren
    @Published var shownInvitation: (itemID: String, invitation: Invitation)?

    private func removeWithUndo(_ item: MailItem, kind: PendingAction.Kind, target: String?, poengGis: Bool = true) {
        var place: UndoBubble.Place?
        if let i = items.firstIndex(where: { $0.id == item.id }) {
            items.remove(at: i); place = .inbox(i)
        } else if let (folder, i) = folderItems.lazy.compactMap({ f, list in
            list.firstIndex(where: { $0.id == item.id }).map { (f, $0) } }).first {
            folderItems[folder]!.remove(at: i); place = .folder(folder, i)
        }
        let iSøket = searchResults.contains { $0.id == item.id }
        if iSøket {
            searchResults.removeAll { $0.id == item.id }
            if place == nil { place = .search }
        }
        // Eldre e-post i samtalen, hentet til leseren: før ble den hoppet over uten et ord – samtalen ble bare delvis slettet,
        // men borte fra søket (kontroll 22.12.2026)
        if samtaleTillegg.contains(where: { $0.id == item.id }) {
            samtaleTillegg.removeAll { $0.id == item.id }
            if place == nil { place = .samtale }
        }
        // Festet utenfor innboksen: slettes eller flyttes den fra Festet, tas den ut der også
        if kind != .archive || item.folder == "INBOX", festetUtenforInnboks.contains(where: { $0.id == item.id }) {
            merkFestetUtenfor(item, false)
            if place == nil { place = .search }
        }
        // Åpnet fra et varsel eller et søk som er lukket: ligger ikke i noen liste, men skal likevel slettes eller flyttes
        if place == nil, kind != .archive, fjernetLokalt[item.id] == nil { place = .samtale }
        guard let place, !pendingActions.contains(where: { $0.itemID == item.id }) else { return }
        var action = PendingAction(itemID: item.id, accountID: item.accountID, uid: item.uid,
                                   folder: item.folder, kind: kind, target: target)
        action.messageID = item.info.messageId?.description
        action.notBefore = Date().addingTimeInterval(Self.undoSeconds)
        pendingActions.append(action)
        PendingAction.saveAll(pendingActions)
        let utsatt = snoozed[item.id]
        if utsatt != nil { fjernUtsettelse(item) }

        // Arkivert fra innboksen: poengene vises med en gang, og lagres når angre-tiden er over (Tor 3.12.2026)
        // Autosvar (fraværsmeldinger) gir ikke poeng (Tor 6.12.2026)
        let girPoeng = poengGis && kind == .archive && item.folder == "INBOX" && !item.erAutosvar
        let poeng = girPoeng ? PoengStore.shared.forArkiv(item) : 0
        if girPoeng { PoengStore.shared.vis(poeng, lukket: PoengStore.shared.gjoremal(for: item) == nil ? 0 : 1) }
        let text: String
        switch kind {
        case .archive: text = "Arkivert"
        case .trash: text = "Slettet"
        case .move: text = "Flyttet til \((target ?? "").split(separator: "/").last.map(String.init) ?? "mappe")"
        }
        let entry = UndoBubble.Entry(actionID: action.id, item: item, place: place, utsatt: utsatt, iSøket: iSøket)
        // Flere på rad (f.eks. en hel samtale) samles i én boble
        if var bubble = undoBubble, Date().timeIntervalSince(bubble.created) < 1 {
            bubble.entries.append(entry)
            bubble.poeng += poeng
            bubble.text = (bubble.entries.count > 1 ? "\(text) (\(bubble.entries.count))" : text)
                + (bubble.poeng > 0 ? " · +\(bubble.poeng)" : "")
            undoBubble = bubble
        } else {
            var ny = UndoBubble(text: text + (poeng > 0 ? " · +\(poeng)" : ""), entries: [entry])
            ny.poeng = poeng
            undoBubble = ny
        }
        let bubbleID = undoBubble?.id
        let actionID = action.id
        Task {
            try? await Task.sleep(for: .seconds(Self.undoSeconds + 0.1))
            if undoBubble?.id == bubbleID { undoBubble = nil }
            // Ikke angret: gjøremålet hukes av eller poengene lagres
            let angret = !pendingActions.contains { $0.id == actionID }
            if girPoeng && !angret { Task { await PoengStore.shared.arkivert(item) } }
            await flushActions()
            sjekkTomInnboks()
            indekserSnart()
        }
    }

    /// Flere rader valgt i lista («Velg», 12.12.2026): boblen sier antallet rader, f.eks. «3 arkivert».
    /// Angre gjelder alle e-postene som ligger i boblen, som før.
    func navngiAngreBoble(_ tekst: String) {
        guard var bubble = undoBubble else { return }
        bubble.text = tekst + (bubble.poeng > 0 ? " · +\(bubble.poeng)" : "")
        undoBubble = bubble
    }

    /// Angre: ta handlingene ut av køen og legg e-postene tilbake der de var
    func undoRemoval() {
        guard let bubble = undoBubble else { return }
        undoBubble = nil
        if let adresse = bubble.ikkeSpamAdresse {
            let lagring = ikkeSpamLagring.removeValue(forKey: adresse)
            Task { await lagring?.value; await IkkeSpam.fjern(adresse) }
        }
        ikkeSpamMerket.subtract(bubble.ikkeSpamRader)
        ikkeSpamMids.subtract(bubble.ikkeSpamMids)
        let ids = Set(bubble.entries.map(\.actionID)).union(bubble.ikkeSpamHandlinger)
        // Poengene som ble vist, tas bort igjen
        for e in bubble.entries where e.item.folder == "INBOX"
            && pendingActions.contains(where: { $0.id == e.actionID && $0.kind == .archive }) {
            PoengStore.shared.angreVist(e.item)
        }
        pendingActions.removeAll { ids.contains($0.id) }
        PendingAction.saveAll(pendingActions)
        for entry in bubble.entries.reversed() {
            tilbakeIIndeks(entry.item)
            // Angret en regelkjøring: e-posten blir i innboksen til Tor selv gjør noe med den. Før tok regelen den ut igjen
            // ved neste oppdatering, uten angreboble (kontroll 26.12.2026). Merket på serveren gjelder den andre enheten.
            if entry.fraRegel {
                merkHentetTilbake(entry.item.info.messageId?.description)
                let item = entry.item
                Task {
                    try? await service(item.accountID)?.settNøkkelord(item.uid, på: [MailService.hentetTilbakeMerke], av: [], in: item.folder)
                }
            }
            // Utsatt e-post skal fortsatt være utsatt etter Angre – før la den seg i innboksen (kontroll 22.12.2026)
            if let til = entry.utsatt, til > Date() {
                snoozed[entry.item.id] = til
                saveSnoozed()
                NotificationManager.shared.scheduleSnoozeReturn(entry.item, at: til)
            }
            switch entry.place {
            case .inbox(let i):
                items.insert(entry.item, at: min(i, items.count))
            case .folder(let f, let i):
                folderItems[f, default: []].insert(entry.item, at: min(i, folderItems[f]?.count ?? 0))
            case .samtale:
                samtaleTillegg.append(entry.item)
            case .search: break
            }
            if entry.place == .search || entry.iSøket, !searchResults.contains(where: { $0.id == entry.item.id }) {
                searchResults.append(entry.item)
                searchResults.sort { $0.date > $1.date }
            }
        }
    }

    /// «Slett» på en åpen e-post gjelder samtalen, men bare det som ligger i samme mappe. Egne svar blir liggende – også når
    /// de ligger i Gmails «Alle e-poster» sammen med den arkiverte e-posten. Likt på iPhone og Mac.
    static func slettesSammen(_ item: MailItem, _ samtale: [MailItem]) -> [MailItem] {
        let mål = samtale.filter { $0.folder == item.folder && ($0.id == item.id || $0.folder == "INBOX" || !$0.fraMeg) }
        return mål.isEmpty ? [item] : mål
    }

    // MARK: Kø for arkiver/slett/flytt uten nett

    @Published private(set) var pendingActions: [PendingAction] = PendingAction.loadAll()

    private func enqueue(_ item: MailItem, _ kind: PendingAction.Kind, target: String?, regel: MailRule? = nil) {
        guard !pendingActions.contains(where: { $0.itemID == item.id }) else { return }
        var action = PendingAction(itemID: item.id, accountID: item.accountID, uid: item.uid,
                                   folder: item.folder, kind: kind, target: target)
        action.messageID = item.info.messageId?.description
        if let regel {
            action.regel = regel.id
            action.regelNavn = regel.name
            action.regelMappe = regel.folder
        }
        pendingActions.append(action)
        PendingAction.saveAll(pendingActions)
        scheduleRetry()
    }

    /// Én kjøring av køen om gangen (gk-brev-24): flere samtidige kjøringer gjorde samme handling flere ganger
    /// og brukte opp forsøkene. Ber noen om en ny kjøring mens én pågår, kjøres køen én gang til etterpå.
    private var tømmerKø = false
    private var tømKøIgjen = false

    private func flushActions() async {
        if tømmerKø { tømKøIgjen = true; return }
        tømmerKø = true
        defer { tømmerKø = false }
        var forsøkt = Set<UUID>()
        repeat {
            tømKøIgjen = false
            forsøkt.formUnion(await tømKø(hoppOver: forsøkt))
        } while tømKøIgjen
    }

    /// Utfører det som er klart i køen. Gir tilbake handlingene som ble forsøkt (de forsøkes ikke igjen i samme runde).
    private func tømKø(hoppOver: Set<UUID>) async -> Set<UUID> {
        var forsøkt = Set<UUID>()
        var gaOpp: [String] = []
        var hentPåNytt = false
        for action in pendingActions where action.isReady && !hoppOver.contains(action.id) {
            guard pendingActions.contains(where: { $0.id == action.id }),   // kan være angret i mellomtiden
                  let svc = service(action.accountID) else { continue }
            forsøkt.insert(action.id)
            do {
                switch action.kind {
                case .archive: try await svc.archive(action.uid, in: action.folder)
                case .trash: try await svc.trash(action.uid, in: action.folder)
                // Til innboksen: `unarchive`, ellers ble en arkivert Gmail-e-post tatt ut av «Alle e-poster» når flyttingen
                // måtte vente på nett (kontroll 22.12.2026). For andre mapper er det en vanlig flytting.
                case .move where action.target == nil || action.target == "INBOX":
                    merkHentetTilbake(action.messageID)   // «Flytt til → Innboks» og «Ikke spam»: reglene lar den ligge
                    try await svc.unarchive(action.uid, in: action.folder)
                case .move: try await svc.move(action.uid, to: action.target ?? "INBOX", in: action.folder)
                }
                pendingActions.removeAll { $0.id == action.id }
                fjernetLokalt[action.itemID] = Date()   // en oppdatering som pågår, skal ikke hente den tilbake (gk-brev-26)
                if regelFeilet[action.itemID] != nil { regelFeilet[action.itemID] = nil; lagreRegelFeil() }
                // Tilbake til innboksen (Ikke spam): kopiene i de andre kontoene skal ikke arkiveres
                if !(action.kind == .move && action.target == "INBOX"), !Self.erSendtMappe(action.folder) {
                    mirrorRemoval(action.messageID, from: action.accountID)
                }
                // En regel som var sen (uten nett): ta den ut av lista igjen når den er ferdig
                if ruleFailures[action.itemID] != nil {
                    ruleFailures[action.itemID] = nil
                    items.removeAll { $0.id == action.itemID }
                }
            } catch {
                guard let index = pendingActions.firstIndex(where: { $0.id == action.id }) else { continue }
                scheduleRetry()   // starter også nettvakten
                let feil = Self.describe(error)
                // Uten nett skal handlingen vente, ikke gis opp (gjennomgang 12.12.2026: arkivert e-post kom tilbake)
                if pathMonitor == nil || pathMonitor?.currentPath.status == .satisfied { pendingActions[index].attempts += 1 }
                // Gi opp etter mange forsøk med nett (f.eks. e-posten er allerede flyttet på en annen enhet).
                // Sier serveren nei (mappa finnes ikke o.l.), hjelper det ikke å prøve 30 ganger: tre holder.
                let grense = Self.serverSaNei(error) ? 3 : 30
                guard pendingActions[index].attempts >= grense else { continue }
                let a = pendingActions.remove(at: index)
                hentPåNytt = true
                // Ikke lenger i køen: e-posten kommer tilbake ved neste oppdatering – og Tor får vite hvorfor (gk-brev-23/24)
                if let regel = a.regel {
                    regelGaOpp(itemID: a.itemID, regel: regel, navn: a.regelNavn ?? "", mappe: a.regelMappe ?? "",
                               kind: a.kind, feil: feil)
                } else {
                    let hva: String
                    switch a.kind {
                    case .archive: hva = "arkivert"
                    case .trash:
                        hva = "slettet"
                        // Den finnes fortsatt: søket skal vise den igjen
                        if let m = a.messageID.flatMap({ Søketreff.messageID($0) }) { slettetFraSøk.remove("m:" + m) }
                    case .move: hva = a.target == "INBOX" ? "flyttet til innboksen" : "flyttet"
                    }
                    gaOpp.append("En e-post ble ikke \(hva) på serveren: \(feil)")
                }
            }
        }
        PendingAction.saveAll(pendingActions)
        if !gaOpp.isEmpty {
            actionError = (gaOpp.count == 1 ? gaOpp[0] : "\(gaOpp.count) e-poster ble ikke flyttet på serveren. \(gaOpp[0])")
                + " Den er tilbake der den lå."
        }
        // Det som ble gitt opp, hentes inn igjen med en gang, så det ikke blir borte til neste oppdatering
        if hentPåNytt { Task { await hentInnboks() } }
        return forsøkt
    }

    /// Kopier av samme automatiske varsel i en annen konto: samme avsender, høyst 15 minutter fra hverandre,
    /// og det ene emnet begynner med det andre («Sikkerhetsvarsel» / «Sikkerhetsvarsel for kasserer@…»).
    /// Bare fra innboksen og bare fra avsendere som ikke er personer (no-reply o.l.), så vanlige e-poster aldri tas med.
    func sammeVarselIAndreInnbokser(_ item: MailItem) -> [MailItem] {
        guard settings.mirrorArchive, item.folder == "INBOX" else { return [] }
        let fra = item.senderAddress.lowercased()
        let lokal = fra.split(separator: "@").first.map(String.init) ?? ""
        guard ["no-reply", "noreply", "do-not-reply", "donotreply", "no_reply", "notifications", "notification", "alerts", "security"]
            .contains(where: { lokal.contains($0) }) else { return [] }
        let emne = item.subject.trimmingCharacters(in: .whitespaces).lowercased()
        guard emne.count >= 6 else { return [] }
        return items.filter { m in
            m.id != item.id && m.accountID != item.accountID && m.folder == "INBOX"
                && m.senderAddress.lowercased() == fra
                && abs(m.date.timeIntervalSince(item.date)) < 15 * 60
                && {
                    let annet = m.subject.trimmingCharacters(in: .whitespaces).lowercased()
                    return annet.hasPrefix(emne) || emne.hasPrefix(annet)
                }()
        }
    }

    /// E-post som venter på å bli arkivert/slettet/flyttet skal ikke dukke opp igjen ved oppdatering
    private var queuedItemIDs: Set<String> { Set(pendingActions.map(\.itemID)) }

    // MARK: Varsler på de andre enhetene (Tor 17.12.2026: «fjern varsler fra Brev på iPhone når jeg arkiverer på Mac»)

    private var varslerÅFjerne: Set<String> = []
    private var fjernVarslerOppgave: Task<Void, Never>?

    /// E-posten er arkivert, slettet, flyttet eller lest her: serveren ber de andre enhetene fjerne varselet.
    /// Samles i ett kall per sekund, så en hel samtale eller flere rader blir én melding.
    func fjernVarslerAndreSteder(_ items: [MailItem]) {
        let ider = items.filter { $0.folder == "INBOX" }.map(\.id)
        guard !ider.isEmpty, GjorelisteInnlogging.innloggetSom != nil else { return }
        varslerÅFjerne.formUnion(ider)
        fjernVarslerOppgave?.cancel()
        fjernVarslerOppgave = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            let alle = Array(varslerÅFjerne)
            varslerÅFjerne = []
            _ = try? await PushAPI.rpc("brev_varsel_fjern", ["p_token": NSNull(), "p_ider": alle])
        }
    }

    private func remove(_ item: MailItem, quiet: Bool = false, undoable: Bool? = nil,
                        kind: PendingAction.Kind, target: String? = nil, poengGis: Bool = true,
                        _ action: (MailService) async throws -> Void) async {
        fjernVarslerAndreSteder([item])
        // Arkivert, slettet eller flyttet: varselet på låseskjermen fjernes (Tor 7.12.2026)
        NotificationManager.shared.fjernVarsler(for: [item] + (kind != .move ? sammeVarselIAndreInnbokser(item) : []))
        // Det du gjør selv kan angres i 5 sekunder (boble nederst, som Mail/Gmail). Handlingen legges i
        // køen med «ikke før»-tid, så den utføres selv om appen legges ned eller drepes. Regler: med en gang.
        if undoable ?? !quiet {
            removeWithUndo(item, kind: kind, target: target, poengGis: poengGis)
            // Samme varsel i en annen innboks (f.eks. Googles sikkerhetsvarsel til kasserer-kontoen og kopien
            // til tor@sparhell.no) har egen Message-ID, så speilingen finner den ikke. Den følger med her,
            // i samme angre-boble (Tor 4.12.2026).
            if kind != .move {
                for kopi in sammeVarselIAndreInnbokser(item) { removeWithUndo(kopi, kind: kind, target: target, poengGis: poengGis) }
            }
            return
        }
        guard let svc = service(item.accountID) else { return }
        let wasSearchHit = searchResults.contains { $0.id == item.id }
        searchResults.removeAll { $0.id == item.id }
        if let index = items.firstIndex(where: { $0.id == item.id }) {
            let removed = items.remove(at: index)
            do {
                try await action(svc)
                fjernetLokalt[item.id] = Date()
                mirrorRemoval(item.info.messageId?.description, from: item.accountID)
                bodies[item.id] = nil
                if snoozed[item.id] != nil { fjernUtsettelse(removed) }
            } catch where !Self.needsUser(error) {
                // Uten nett: e-posten blir borte fra lista nå og flyttes på serveren når nettet er tilbake
                enqueue(removed, kind, target: target)
            } catch {
                items.insert(removed, at: min(index, items.count))
                if !quiet { actionError = Self.describe(error) } else { ruleErrors[item.id] = Self.describe(error) }
            }
            return
        }
        // E-post i en spesialmappe
        for (folder, list) in folderItems {
            guard let index = list.firstIndex(where: { $0.id == item.id }) else { continue }
            let removed = folderItems[folder]!.remove(at: index)
            do {
                try await action(svc)
                // moveToInbox går her: kopiene i de andre kontoene skal ikke arkiveres (som i køen, tømKø)
                if target != "INBOX", !Self.erSendtMappe(item.folder) {
                    mirrorRemoval(item.info.messageId?.description, from: item.accountID)
                }
                bodies[item.id] = nil
            } catch where !Self.needsUser(error) {
                enqueue(removed, kind, target: target)
            } catch {
                folderItems[folder]!.insert(removed, at: min(index, folderItems[folder]!.count))
                if !quiet { actionError = Self.describe(error) } else { ruleErrors[item.id] = Self.describe(error) }
            }
            return
        }
        // Bare funnet i søket (eldre e-post som ikke er lastet i lista)
        if wasSearchHit {
            do {
                try await action(svc)
            } catch where !Self.needsUser(error) {
                enqueue(item, kind, target: target)
            } catch {
                searchResults.append(item)
                searchResults.sort { $0.date > $1.date }
                if !quiet { actionError = Self.describe(error) } else { ruleErrors[item.id] = Self.describe(error) }
            }
        }
    }

    // MARK: Sende

    func send(_ email: Email, from accountID: UUID) async throws {
        guard let svc = service(accountID) else { throw MailError.missingPassword }
        try await svc.send(email)
    }

    // MARK: Hjelpere

    func update(_ id: String, _ change: (inout MailItem) -> Void) {
        if let i = searchResults.firstIndex(where: { $0.id == id }) { change(&searchResults[i]) }
        if let i = festetUtenforInnboks.firstIndex(where: { $0.id == id }) { change(&festetUtenforInnboks[i]) }
        if let i = items.firstIndex(where: { $0.id == id }) {
            change(&items[i])
            return
        }
        for folder in folderItems.keys {
            if let i = folderItems[folder]?.firstIndex(where: { $0.id == id }) {
                change(&folderItems[folder]![i])
                return
            }
        }
    }

    /// Henter forhåndsvisningen for en rad når den vises på skjermen (Tor 5.12.2026: grå strek i
    /// stedet for første linje, i søk og mapper lenger ned enn de første treffene). Før ble bare de
    /// øverste 8–25 hentet, og en e-post som ikke kunne hentes sto med grå strek for alltid.
    /// Nå hentes alle rader du ser, med høyst tre samtidig, og feiler det blir raden tom i stedet for grå.
    private var previewQueue: [MailItem] = []
    private var previewWorkers = 0
    func ensurePreview(_ item: MailItem) {
        guard item.preview == nil, !previewLoading.contains(item.id) else { return }
        if let p = previewCache[item.id] ?? PreviewDisk.get(item) {
            update(item.id) { $0.preview = p }
            return
        }
        if let message = bodies[item.id] {
            previewLoading.insert(item.id)
            Task {
                await setPreview(item, message)
                previewLoading.remove(item.id)
            }
            return
        }
        previewLoading.insert(item.id)
        // Nyeste rad du ser først: lista ruller ofte forbi mange rader på vei ned
        previewQueue.insert(item, at: 0)
        while previewWorkers < 3, !previewQueue.isEmpty {
            previewWorkers += 1
            Task { await runPreviewQueue() }
        }
    }

    /// Raden er rullet ut av syne (feiljakt 6.12.2026): ta den ut av køen hvis hentingen ikke har startet,
    /// så køen ikke vokser med rader du har rullet forbi. Den legges i køen igjen hvis raden vises på nytt.
    func dropPreview(_ item: MailItem) {
        guard let i = previewQueue.firstIndex(where: { $0.id == item.id }) else { return }
        previewQueue.remove(at: i)
        previewLoading.remove(item.id)
    }

    private func runPreviewQueue() async {
        defer { previewWorkers -= 1 }
        while !previewQueue.isEmpty {
            let item = previewQueue.removeFirst()
            defer { previewLoading.remove(item.id) }
            if let message = try? await message(for: item) {
                let p = await Self.lagPreview(message)
                previewCache[item.id] = p
                // Samles og legges inn i lista i ÉN endring: før regnet lista samtaler og datogrupper ut på
                // nytt én gang per rad som rullet inn (yt-brev-02)
                PreviewDisk.set(p, for: item)
                ventendePreview[item.id] = p
                nyttUtdrag(item)
                if !previewFlushPlanlagt {
                    previewFlushPlanlagt = true
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .milliseconds(180))
                        self?.leggInnVentendePreview()
                    }
                }
            } else {
                // Kunne ikke hentes nå: ingen grå strek. Prøves igjen neste gang lista lastes.
                update(item.id) { $0.preview = "" }
            }
        }
    }

    private var ventendePreview: [String: String] = [:]
    private var previewFlushPlanlagt = false

    private func leggInnVentendePreview() {
        previewFlushPlanlagt = false
        let alle = ventendePreview
        ventendePreview = [:]
        guard !alle.isEmpty else { return }
        func bruk(_ liste: inout [MailItem]) -> Bool {
            var endret = false
            for i in liste.indices {
                if let p = alle[liste[i].id], liste[i].preview != p { liste[i].preview = p; endret = true }
            }
            return endret
        }
        var s = searchResults
        if bruk(&s) { searchResults = s }
        var f = festetUtenforInnboks
        if bruk(&f) { festetUtenforInnboks = f }
        var a = items
        if bruk(&a) { items = a }
        var mapper = folderItems
        var mappeEndret = false
        for nøkkel in Array(mapper.keys) {
            if var liste = mapper[nøkkel], bruk(&liste) { mapper[nøkkel] = liste; mappeEndret = true }
        }
        if mappeEndret { folderItems = mapper }
    }

    /// Setter forhåndsvisningen på e-posten og lagrer den på telefonen
    private func setPreview(_ item: MailItem, _ message: Message) async {
        setPreview(item, await Self.lagPreview(message))
    }

    private func setPreview(_ item: MailItem, _ p: String) {
        update(item.id) { $0.preview = p }
        PreviewDisk.set(p, for: item)
    }

    /// Forhåndsvisningen laget utenfor hovedtråden (Tor 9.12.2026: Mac-en frøs etter oppvåkning mens
    /// den laget forhåndsvisninger av opptil 40 store nyhetsbrev på rad på hovedtråden)
    nonisolated static func lagPreview(_ message: Message) async -> String {
        await Task.detached(priority: .userInitiated) { preview(of: message) }.value
    }

    nonisolated static func preview(of message: Message) -> String {
        // Reaksjon (Tor 6.12.2026): kort og tydelig i stedet for «… reagerte via Gmail»
        if let emoji = Reaksjon.emoji(i: message) { return "Reagerte med \(emoji)" }
        // Bare starten trengs til første linje – hele nyhetsbrev (flere hundre kB) gjennom
        // regex-rensingen tok sekunder (Tor 9.12.2026)
        let html = message.htmlBody.map { HTMLText.plain(String($0.prefix(150_000))) }.map { String($0.prefix(8000)) }
        var raw = (message.textBody.map { String($0.prefix(8000)) }) ?? html ?? ""
        // Nyhetsbrev (Tor 7.12.2026, Nei til EU): tekstdelen er ofte bare en reservetekst
        // («Hello, You have received a newsletter … can't display HTML») som aldri vises i e-posten.
        // Da brukes teksten fra HTML-en, så første linje er det du faktisk ser når du åpner den.
        if let tekst = message.textBody, let html, !html.isEmpty, erReservetekst(tekst, html: html) { raw = html }
        return String(renForhandsvisning(String(raw.prefix(4000))).prefix(160))
    }

    /// Kjente reservetekster for e-postprogrammer uten HTML (engelsk og norsk)
    nonisolated private static let reservefraser = [
        "you have received a newsletter", "you have received an email", "you have received a message",
        "can't display html", "cannot display html", "can not display html", "does not support html",
        "doesn't support html", "unable to display html", "not able to display html",
        "view this email in your browser", "kan ikke vise html", "støtter ikke html", "har mottatt et nyhetsbrev"
    ]

    /// Er tekstdelen en reservetekst i stedet for innholdet? Ja hvis den inneholder en kjent frase,
    /// eller hvis nesten ingen av de første ordene finnes i HTML-teksten (tekstdelen handler om noe annet).
    nonisolated static func erReservetekst(_ tekst: String, html: String) -> Bool {
        let start = String(tekst.prefix(400)).lowercased()
        if reservefraser.contains(where: { start.contains($0) }) { return true }
        func ord(_ s: String) -> [String] {
            s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { $0.count >= 4 }
        }
        let forste = Array(ord(renForhandsvisning(String(tekst.prefix(600)))).prefix(15))
        guard forste.count >= 6 else { return false }
        let iHtml = Set(ord(html))
        let treff = forste.filter { iHtml.contains($0) }.count
        return Double(treff) / Double(forste.count) < 0.25
    }

    /// Forhåndsvisninger lagret før 7.12.2026 kan være en slik reservetekst – de hentes på nytt
    nonisolated static func erLagretReservetekst(_ p: String) -> Bool {
        let t = String(p.prefix(400)).lowercased()
        return reservefraser.contains(where: { t.contains($0) })
    }

    /// Tar bort lenker og HTML-rester fra første linje (Tor 7.12.2026: Fiken-varselet startet med
    /// «<https://www.fiken.no/>» – vil ikke se HTML-kode i lista). Tekstversjonen av nyhetsbrev har
    /// lenkene som <https://…>, ( https://… ) eller [image: …]; teksten rundt beholdes.
    nonisolated static func renForhandsvisning(_ tekst: String) -> String {
        // HTML-tegn og usynlige fylltegn (Tor 10.12.2026: Booking.com viste bare «&zwnj; &zwnj; …»)
        var t = HTMLText.rensTegn(tekst)
        // balanse-ok: «)» i tegnklassen under er med vilje
        // HTML-attributter i tekstdelen (Tor 15.12.2026: Make viste «Make ( href=" ) Webversjon ( href=" )»)
        t = t.replacingOccurrences(of: "\\b(href|src)\\s*=\\s*(\"[^\"\\s]{0,600}\"|'[^'\\s]{0,600}'|[^\\s)>]+)?", with: " ", options: [.regularExpression, .caseInsensitive])
        // Markdown (Tor 8.12.2026: Hypersys/Lillestrøm SV sender tekstdelen som markdown –
        // «![logo](https://…) --- | | | # --- Hei, alle»). Bilder bort, lenketekst beholdes.
        // Lenka kan ha mellomrom eller linjeskift inni seg (Akershus SV 11.12.2026: «![logo]( RGB_Logo….png)»)
        t = t.replacingOccurrences(of: "!\\[[^\\]]{0,200}\\]\\([^)]{0,600}\\)", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "!\\[[^\\]]{0,200}\\]", with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: "\\[([^\\]]{1,200})\\]\\([^)]{0,600}\\)", with: "$1", options: .regularExpression)
        let bort = [
            "\\|",                                          // tabellstreker
            "(^|\\s)[-=_*]{3,}(?=\\s|$)",                // --- skillelinjer
            "(^|\\s)#{1,6}(?=\\s|$)",                    // # overskrifter
            "\\*\\*|__",                                    // fet skrift
            "<[a-zA-Z][a-zA-Z0-9+.-]*:[^>\\s]*>",          // <https://…>, <mailto:…>
            "</?[a-zA-Z][^<>]{0,200}>",                       // <br>, <div …> o.l.
            "\\[(image|cid|bilde)[^\\]]*\\]",               // [image: Logo]
            "\\b(https?|mailto):[^\\s<>()\\[\\]]+",          // nakne lenker
            "\\(\\s*\\)", "\\[\\s*\\]"                   // tomme parenteser som ble igjen
        ]
        for m in bort {
            t = t.replacingOccurrences(of: m, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        return t
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Innlogging må du gjøre noe med, så den vises med en gang. Nettfeil (tidsavbrudd o.l.) vises
    /// først når tre hentinger på rad har feilet, og da som en rolig linje – Brev prøver igjen selv.
    private func noteFailure(_ id: UUID, _ error: Error) {
        guard !KalenderFeil.avbrutt(error) else { return }
        let count = (failureCounts[id] ?? 0) + 1
        failureCounts[id] = count
        if Self.needsUser(error) {
            accountErrors[id] = Self.describe(error)
        } else if count >= 3 {
            accountErrors[id] = "Får ikke kontakt akkurat nå – prøver igjen"
        }
    }

    static func needsUser(_ error: Error) -> Bool {
        if error is GoogleAuthError { return true }
        if case MailError.missingPassword = error { return true }
        let text = råTekst(error).lowercased()
        return text.contains("authenticationfailed") || text.contains("invalid credentials")
            || text.contains("logg inn") || text.contains("passord")
    }

    /// Lukker alle tilkoblinger når appen går i bakgrunnen; iOS kutter dem uansett, og en død
    /// tilkobling gir tidsavbrudd neste gang appen åpnes.
    func dropConnections() async {
        for service in services.values { await service.disconnect() }
        for t in søkTjenester.values { await t.disconnect() }
        for g in gmailSøk.values { await g.søk.kobleFra() }
        await Indeksbygger.delt.stopp()
    }

    /// Tjeneste og feilkode for feilbanneret. Bruker feilen describe() så sist (samme øyeblikk), ellers teksten.
    static func feilKilde(for tekst: String) -> (String, String) {
        if let s = sisteFeil, Date().timeIntervalSince(s.tid) < 2 { return (s.tjeneste, s.kode) }
        let t = tekst.lowercased()
        if t.contains("fiken") { return ("Fiken", "FIKEN") }
        if t.contains("regnskap") { return ("Regnskap", "REGNSKAP") }
        if t.contains("kladd") { return ("Kladder", "KLADD") }
        if t.contains("vedlegg") || t.contains("bilde") || t.contains("filer") { return ("Vedlegg", "VEDLEGG") }
        if t.contains("utboks") || t.contains("sendes") || t.contains("sendt") { return ("Sending", "SENDING") }
        if t.contains("serveren") || t.contains("nett") { return ("E-postserveren", "SERVER") }
        if t.contains("flyttet") || t.contains("innboksen") { return ("Flytting", "FLYTT") }
        return ("Brev", "BREV")
    }
    nonisolated(unsafe) private static var sisteFeil: (tjeneste: String, kode: String, tid: Date)?

    /// «Prøv igjen» i feilbanneret: feil med egen handling gjør den, sending prøver utboksen på nytt,
    /// alt annet henter fra serverne igjen.
    func provIgjenEtterFeil() async {
        let tjeneste = feilTjeneste
        let prov = feilProv
        actionError = nil
        switch prov {
        case .egen(let handling): await handling(); return
        case .ingen: return
        case .standard: break
        }
        if !utboksAvbrytes.isEmpty { await fullførAvbrytinger() }
        if tjeneste == "Sending", !outbox.isEmpty { await flushOutbox() } else { await refresh() }
    }

    static func describe(_ error: Error) -> String {
        sisteFeil = { () -> (tjeneste: String, kode: String, tid: Date) in
            if let url = error as? URLError { return ("Nett", "URL \(url.code.rawValue)", Date()) }
            if let m = error as? MailError {
                switch m {
                case .missingPassword: return ("E-postkontoen", "PASSORD", Date())
                case .tidsavbrudd: return ("E-postserveren", "TIDSAVBRUDD", Date())
                }
            }
            let ns = error as NSError
            let typeNavn = String(describing: type(of: error))
            if ns.domain.contains("SwiftMail") || typeNavn.contains("IMAP") || typeNavn.contains("SMTP") {
                return ("E-postserveren", "\(typeNavn) \(ns.code)", Date())
            }
            return ("Brev", "\(typeNavn) \(ns.code)", Date())
        }()
        // Nettfeil på norsk, ikke hele NSError-dumpen (Tor 4.12.2026)
        if let url = error as? URLError {
            switch url.code {
            case .networkConnectionLost: return "Forbindelsen brøt underveis. Prøv igjen."
            case .notConnectedToInternet, .dataNotAllowed: return "Ingen nettforbindelse."
            case .timedOut: return "Det tok for lang tid. Prøv igjen."
            case .cancelled: return "Avbrutt."
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: return "Fikk ikke kontakt med serveren."
            default: return "Nettfeil (\(url.code.rawValue)). Prøv igjen."
            }
        }
        let rå = råTekst(error)
        // Svar fra e-postbiblioteket og ukjente feil er på engelsk eller tekniske: Tor får en norsk setning, og den
        // rå teksten lagres i app_feil (designgjennomgang 22.12.2026; «Norsk overalt», 30.11.2026)
        let bibliotek = String(reflecting: type(of: error))
        guard bibliotek.hasPrefix("SwiftMail") || bibliotek.hasPrefix("NIO") || !(error is LocalizedError) else { return rå }
        if error is CancellationError { return "Avbrutt." }
        let t = rå.lowercased()
        let norsk: String
        if SendeFeil.nettbrudd(t) || t.contains("timed out") || t.contains("timeout") || t.contains("connection") {
            norsk = "Mistet forbindelsen til e-postserveren. Prøv igjen."
        } else if t.contains("auth") || t.contains("credentials") || t.contains("login") {
            norsk = "E-postserveren godtok ikke innloggingen. Sjekk kontoen i Innstillinger."
        } else if bibliotek.hasPrefix("SwiftMail") || bibliotek.hasPrefix("NIO") {
            norsk = "E-postserveren svarte med en feil. Prøv igjen."
        } else {
            let ns = error as NSError
            norsk = ns.domain == NSCocoaErrorDomain ? ns.localizedDescription : "Det gikk ikke, og tjenesten forklarte ikke hvorfor (feilkode \(ns.code))."
        }
        Feillogg.logg("rå feil", norsk, detaljer: ["feil": String(rå.prefix(1000)), "type": bibliotek])
        return norsk
    }

    /// Teksten `SendeFeil` tolker: nettfeil på norsk som før, ellers det serveren skrev
    static func sendetekst(_ error: Error) -> String { error is URLError ? describe(error) : råTekst(error) }

    /// Feilen slik biblioteket eller serveren skrev den. Bare til logikk og logg, aldri på skjermen.
    static func råTekst(_ error: Error) -> String {
        if let local = error as? LocalizedError, let text = local.errorDescription { return text }
        return String(describing: error)
    }
}

enum HTMLText {
    /// Grov HTML → tekst, nok til forhåndsvisning og sitat i svar.
    /// Resultatet huskes for de siste e-postene: leseren (kalenderforslag, EHF, signaturvarsel) ba om det samme
    /// ved HVER tegning, og hver gang var sju regex-runder over hele HTML-en (yt-brev-22). NSCache er trådsikker.
    nonisolated(unsafe) private static let plainHusk: NSCache<NSString, NSString> = {
        let c = NSCache<NSString, NSString>()
        c.countLimit = 60
        c.totalCostLimit = 20_000_000
        return c
    }()

    static func plain(_ html: String) -> String {
        let nøkkel = html as NSString
        if let ferdig = plainHusk.object(forKey: nøkkel) { return ferdig as String }
        let tekst = plainUtenHusk(html)
        plainHusk.setObject(tekst as NSString, forKey: nøkkel, cost: nøkkel.length * 2 + tekst.utf16.count * 2)
        return tekst
    }

    private static func plainUtenHusk(_ html: String) -> String {
        var s = html
        // Én tagg om gangen: med tilbakereferanse (\\1) kunne store nyhetsbrev ta sekunder (Tor 9.12.2026)
        for tagg in ["style", "script", "head"] {
            s = s.replacingOccurrences(of: "(?is)<\(tagg)\\b[^>]*>.*?</\(tagg)\\s*>", with: "", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "(?i)<br\\s*/?>|</p>|</div>|</tr>|</li>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = rensTegn(s)
        s = s.replacingOccurrences(of: "\n[ \t]*\n[\\s]*", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let navngitte: [String: String] = [
        "nbsp": " ", "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "aring": "å", "Aring": "Å", "oslash": "ø", "Oslash": "Ø", "aelig": "æ", "AElig": "Æ",
        "eacute": "é", "egrave": "è", "auml": "ä", "ouml": "ö", "uuml": "ü", "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü",
        "hellip": "…", "ndash": "–", "mdash": "—", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“",
        "laquo": "«", "raquo": "»", "bull": "•", "middot": "·", "copy": "©", "reg": "®", "trade": "™", "euro": "€",
        "zwnj": "", "zwj": "", "shy": "", "lrm": "", "rlm": "", "ensp": " ", "emsp": " ", "thinsp": " ",
    ]
    private static let entitet = try! NSRegularExpression(pattern: "&(#[xX][0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z]{2,8});")

    /// HTML-tegn (også dobbelt kodede som &amp;zwnj;) gjøres om, og usynlige fylltegn som nyhetsbrev
    /// stapper i forhåndsteksten (zwnj, zwsp, CGJ, myk bindestrek) fjernes (Tor 10.12.2026, Booking.com).
    static func rensTegn(_ tekst: String) -> String {
        var s = tekst
        for _ in 0..<2 where s.contains("&") {
            let ns = s as NSString
            var ut = ""
            var forrige = 0
            for m in entitet.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
                ut += ns.substring(with: NSRange(location: forrige, length: m.range.location - forrige))
                let navn = ns.substring(with: m.range(at: 1))
                if navn.hasPrefix("#") {
                    let tall = navn.dropFirst()
                    let kode = tall.first == "x" || tall.first == "X" ? UInt32(tall.dropFirst(), radix: 16) : UInt32(tall)
                    ut += kode.flatMap { Unicode.Scalar($0) }.map { String(Character($0)) } ?? " "
                } else {
                    ut += navngitte[navn] ?? navngitte[navn.lowercased()] ?? ns.substring(with: m.range)
                }
                forrige = m.range.location + m.range.length
            }
            ut += ns.substring(from: forrige)
            s = ut
        }
        s = s.replacingOccurrences(of: "[\\u00AD\\u034F\\u061C\\u115F\\u1160\\u17B4\\u17B5\\u180E\\u200B-\\u200F\\u202A-\\u202E\\u2060-\\u206F\\u3164\\uFEFF\\uFFA0]",
                                   with: "", options: .regularExpression)
        return s.replacingOccurrences(of: "[\\u00A0\\u2000-\\u200A\\u202F\\u205F\\u3000]", with: " ", options: .regularExpression)
    }
}


/// Husker hvilke e-poster som er sjekket for hendelser, så de ikke skannes på nytt.
struct ScanCache: Codable {
    var found: [String: EventSuggestion] = [:]
    var none: [String] = []
    var dismissed: [String] = []
    /// Øk når gjenkjenningen blir bedre, så e-post uten treff sjekkes på nytt
    var versjon: Int?
    static let gjeldende = 7   // 7 (21.12.2026): Claude Haiku avgjør møteforslag – alt sjekkes på nytt. 6 (20.12.2026): «Dato:» på egen linje i teksten fjernes ikke lenger. 5 (17.12.2026): datoer fra svarlinjer brukes ikke, og datoen må stå i teksten

    private static let key = "brev.scanCache"

    func isChecked(_ id: String) -> Bool { found[id] != nil || none.contains(id) }

    static func load() -> ScanCache {
        guard let data = UserDefaults.standard.data(forKey: key),
              var cache = try? JSONDecoder().decode(ScanCache.self, from: data) else { return ScanCache(versjon: gjeldende) }
        // 0.45: konferanser og arrangementer (f.eks. «Jernbaneforum 3. mars 2027») ble ikke foreslått før (Tor 2.12.2026)
        // 4 (3.12.2026): møter som alt står i kalenderen vises med «Står i kalenderen». 3: PDF-vedlegg leses og kalenderen sjekkes – sjekk alt på nytt, også gamle forslag (f.eks. gjettet kl. 09:00)
        if cache.versjon != gjeldende { cache.none = []; cache.found = [:]; cache.versjon = gjeldende }
        return cache
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    mutating func trim() {
        if none.count > 1500 { none.removeFirst(none.count - 1000) }
        if dismissed.count > 1500 { dismissed.removeFirst(dismissed.count - 1000) }
        if found.count > 800 {
            let old = found.filter { $0.value.end < Date() }.map(\.key)
            old.forEach { found[$0] = nil }
        }
    }
}


extension Notification.Name {
    /// Et gjøremål ble huket av fordi svaret på e-posten ble sendt (userInfo: id, t)
    static let brevGjoremalFullfort = Notification.Name("brevGjoremalFullfort")
}

/// Lest/ulest og festet/løsnet som ikke har nådd serveren ennå (kontroll 22.12.2026). Én post per e-post; ny verdi
/// erstatter den gamle. Lagres på enheten, så det overlever at appen lukkes.
struct MerkeKø {
    struct Post: Codable, Equatable {
        var itemID: String
        var accountID: UUID
        var uid: UInt32
        var folder: String
        var lest: Bool?
        var festet: Bool?
        var laget = Date()
    }
    private static let nøkkel = "brev.merkeKø"
    private(set) var poster: [String: Post]
    var alle: [Post] { poster.values.sorted { $0.laget < $1.laget } }

    init() {
        poster = UserDefaults.standard.data(forKey: Self.nøkkel)
            .flatMap { try? JSONDecoder().decode([String: Post].self, from: $0) } ?? [:]
    }

    mutating func legg(_ item: MailItem, lest: Bool? = nil, festet: Bool? = nil) {
        var p = poster[item.id] ?? Post(itemID: item.id, accountID: item.accountID, uid: item.uid, folder: item.folder)
        if let lest { p.lest = lest }
        if let festet { p.festet = festet }
        p.laget = Date()
        poster[item.id] = p
        lagre()
    }

    mutating func glem(_ item: MailItem, lest: Bool = false, festet: Bool = false) {
        guard var p = poster[item.id] else { return }
        if lest { p.lest = nil }
        if festet { p.festet = nil }
        poster[item.id] = p.lest == nil && p.festet == nil ? nil : p
        lagre()
    }

    /// Sendt: tas ut, men ikke hvis Tor endret den igjen mens den ble sendt
    mutating func ferdig(_ p: Post) {
        guard poster[p.itemID] == p else { return }
        poster[p.itemID] = nil
        lagre()
    }

    private func lagre() {
        guard !poster.isEmpty else { UserDefaults.standard.removeObject(forKey: Self.nøkkel); return }
        if let d = try? JSONEncoder().encode(poster) { UserDefaults.standard.set(d, forKey: Self.nøkkel) }
    }
}

/// Kø for koblinger til Regnskap (regnskap_bilag_kobling_ny) som ikke kom fram (feiljakt 12.12.2026).
/// Fra 22.12.2026 også søknader om utgiftsdekning som ble levert fra utboksen (med navnet på kallet i `rpcNøkkel`).
enum KontingentKø {
    private static let nøkkel = "brev.kontingentKø"
    static let rpcNøkkel = "_rpc"

    static func alle() -> [[String: Any]] {
        guard let data = UserDefaults.standard.data(forKey: nøkkel),
              let liste = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return liste
    }

    static func legg(_ params: [String: Any]) {
        var liste = alle()
        let id = params["p_message_id"] as? String
        let rpc = params[rpcNøkkel] as? String
        liste.removeAll { id != nil && ($0["p_message_id"] as? String) == id && ($0[rpcNøkkel] as? String) == rpc }
        liste.append(params)
        lagre(liste)
    }

    /// Fjerner raden med samme message-id (eller samme filnavn og dato når id mangler)
    static func fjern(_ params: [String: Any]) {
        let id = params["p_message_id"] as? String
        let fil = params["p_filnavn"] as? String, dato = params["p_epost_dato"] as? String
        var liste = alle()
        if let id {
            let rpc = params[rpcNøkkel] as? String
            liste.removeAll { ($0["p_message_id"] as? String) == id && ($0[rpcNøkkel] as? String) == rpc }
        } else if let i = liste.firstIndex(where: { ($0["p_message_id"] as? String) == nil && ($0["p_filnavn"] as? String) == fil && ($0["p_epost_dato"] as? String) == dato }) {
            liste.remove(at: i)
        }
        lagre(liste)
    }

    private static func lagre(_ liste: [[String: Any]]) {
        guard let data = try? JSONSerialization.data(withJSONObject: liste) else { return }
        UserDefaults.standard.set(data, forKey: nøkkel)
    }
}


/// Det Regnskap skal vite om en «Send til Fiken» som ligger i utboksen. Lagres på enheten og flyttes til køen over når
/// e-posten er levert. Slettes e-posten fra Utboks, blir den liggende uten å bli brukt (nytt trykk skriver over den).
enum FikenEtterarbeid {
    private static let nøkkel = "brev.fiken.etterarbeid"

    private static func alle() -> [String: [[String: Any]]] {
        guard let d = UserDefaults.standard.data(forKey: nøkkel) else { return [:] }
        return (try? JSONSerialization.jsonObject(with: d) as? [String: [[String: Any]]]) ?? [:]
    }
    private static func lagre(_ a: [String: [[String: Any]]]) {
        guard let d = try? JSONSerialization.data(withJSONObject: a) else { return }
        UserDefaults.standard.set(d, forKey: nøkkel)
    }

    static func vent(_ kilde: String, _ jobber: [[String: Any]]) {
        guard !jobber.isEmpty else { return }
        var a = alle()
        a[kilde] = jobber
        lagre(a)
    }

    /// Levert: legg jobbene i køen. Svarer om det var noen.
    static func levert(_ kilde: String) -> Bool {
        var a = alle()
        guard let jobber = a.removeValue(forKey: kilde) else { return false }
        jobber.forEach { KontingentKø.legg($0) }
        lagre(a)
        return true
    }
}
