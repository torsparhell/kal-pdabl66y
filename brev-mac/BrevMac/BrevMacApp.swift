import SwiftUI
import AppKit
import SwiftMail
import UserNotifications

@main
struct BrevMacApp: App {
    /// Ekte push: tar imot push-tokenet fra macOS (MacPush.swift, Tor 8.12.2026)
    @NSApplicationDelegateAdaptor(BrevMacAppDelegate.self) private var appDelegate
    @StateObject private var accounts: AccountStore
    @StateObject private var settings: SettingsStore
    @StateObject private var mail: MailStore
    @StateObject private var state = MacState()
    @StateObject private var calendar: CalendarStore
    @StateObject private var tasks: TaskStore
    /// Været i kalendervinduet (felles Mac-skjermer fra Almanakk, 3.12.2026)
    @StateObject private var weather: WeatherStore

    init() {
        BrevFelles.start()
        // Regnskaps føringsside («Betal i Fiken», felles/Regnskap) bruker Brevs innlogging i gjørelista
        API.innlogging = GjorelisteInnlogging.lagret
        let store = AccountStore()
        let prefs = SettingsStore()
        _accounts = StateObject(wrappedValue: store)
        _settings = StateObject(wrappedValue: prefs)
        _weather = StateObject(wrappedValue: WeatherStore(settings: prefs))
        Ferdigstiller.leser = MacHTMLView.tilFerdigstiller   // e-postene settes opp før de åpnes (Tor 23.12.2026)
        let postkasse = MailStore(accounts: store, settings: prefs)
        _mail = StateObject(wrappedValue: postkasse)
        let kalender = CalendarStore(accounts: store, settings: prefs)
        _calendar = StateObject(wrappedValue: kalender)
        // Forslag fra e-post sjekkes mot kalenderen før de vises (Tor 3.12.2026)
        HendelseAI.kalender = { [weak kalender] in kalender?.utdrag() ?? [] }
        EventDetector.finnesIKalender = { [weak kalender] s in await kalender?.finnes(s) }
        let gjoremal = TaskStore(settings: prefs)
        _tasks = StateObject(wrappedValue: gjoremal)
        // Poeng i Brev, i samme system som Gjøreliste (Tor 3.12.2026)
        PoengStore.shared.tasks = gjoremal
        NesteGjoremalStore.shared.tasks = gjoremal
        _ = NotificationManager.shared
        // Push som kommer mens Brev kjører, henter e-posten inn i lista (prefetch trenger MailStore)
        NotificationManager.shared.configure(accounts: store, mail: postkasse)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MacState.avslutter = true
            // Kladder som ligger i køen for å bli skrevet, skrives før Brev avsluttes (yt-brev-26)
            LocalDrafts.ventTilSkrevet()
            // Forhåndsvisninger som venter på å bli skrevet (yt-brev-12)
            MainActor.assumeIsolated {
                PreviewDisk.skrivNå(synkront: true)
            }
        }
    }

    var body: some Scene {
        Window("Brev", id: "main") {
            MainView()
                .environmentObject(accounts)
                .environmentObject(settings)
                .environmentObject(mail)
                .environmentObject(state)
                .environmentObject(calendar)
                .environmentObject(tasks)
                .tint(Theme.accent)
                .preferredColorScheme(colorScheme)
                .frame(minWidth: 900, minHeight: 560)
                // «Åpne e-posten» fra Almanakk: brev://epost?id=…&mid=… (Tor 7.12.2026)
                .onOpenURL { url in NotificationManager.shared.apne(url) }
                // Kontoer lagt til eller endret på iPhone kommer hit via iCloud-nøkkelringen
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    accounts.syncFromCloudIBakgrunnen()
                }
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            BrevCommands(mail: mail, state: state, settings: settings)
            // Format-menyen (⌘B, ⌘I, ⌘U) for formatert tekst i skrivevinduet
            TextFormattingCommands()
        }

        // Månedskalenderen, som på iPhone (Tor 2.12.2026)
        Window("Kalender", id: "kalender") {
            MacKalenderVindu()
                // Menykommandoene (⌘⌫, ⌘R …) skal ikke virke på e-posten som er markert i hovedvinduet bak
                .focusedSceneValue(\.brevAnnetVindu, true)
                .environmentObject(accounts)
                .environmentObject(settings)
                .environmentObject(calendar)
                .environmentObject(weather)
                // Kontakter fra e-posten i skjemaet, og forslaget fjernes når hendelsen er lagt inn
                .environment(\.kalenderTillegg, KalenderTillegg(
                    kontakter: { [mail] tekst in
                        var sett = Set<String>()
                        return mail.items.compactMap { item -> (navn: String, adresse: String)? in
                            let adresse = item.senderAddress.lowercased()
                            guard adresse.contains(tekst) || item.senderName.lowercased().contains(tekst),
                                  sett.insert(adresse).inserted else { return nil }
                            return (navn: item.senderName, adresse: item.senderAddress)
                        }.prefix(4).map { $0 }
                    },
                    lagret: { [mail] draft in
                        if let kilde = draft.sourceItemID { mail.dismissSuggestion(kilde) }
                    }))
                .tint(Theme.accent)
                .preferredColorScheme(colorScheme)
                .frame(minWidth: 900, minHeight: 600)
        }
        .defaultSize(width: 1200, height: 800)
        .keyboardShortcut("k", modifiers: [.command, .option])

        // Dobbeltklikk på en e-post åpner den i eget vindu, som i Apple Mail (Tor 2.12.2026)
        WindowGroup("E-post", id: "reader", for: String.self) { $id in
            if let id, let item = mail.item(id) {
                ReaderView(item: item, iEgetVindu: true)
                    .brevFeilbanner(mail, kunNårAktivt: true)
                    .focusedSceneValue(\.brevAnnetVindu, true)
                    .environmentObject(accounts)
                    .environmentObject(settings)
                    .environmentObject(mail)
                    .environmentObject(state)
                    .environmentObject(calendar)
                    .environmentObject(tasks)
                    .tint(Theme.accent)
                    .preferredColorScheme(colorScheme)
                    .frame(minWidth: 560, minHeight: 480)
                    .navigationTitle(item.subject)
            } else {
                ContentUnavailableView("E-posten finnes ikke lenger", systemImage: "envelope")
            }
        }
        .defaultSize(width: 820, height: 760)

        // Hver e-post du skriver får sitt eget vindu, som i Apple Mail
        // Lenker fra e-post åpnes i Brev (Tor 3.12.2026)
        WindowGroup("Nettside", id: "nettleser", for: URL.self) { $url in
            if let url { MacNettleser(start: url).focusedSceneValue(\.brevAnnetVindu, true) }
        }
        .defaultSize(width: 1100, height: 800)
        WindowGroup("Ny e-post", id: "compose", for: UUID.self) { $id in
            if let id, let context = state.composeContexts[id] {
                MacComposeView(windowID: id, initial: context)
                    .brevFeilbanner(mail, kunNårAktivt: true)
                    .focusedSceneValue(\.brevAnnetVindu, true)
                    .environmentObject(tasks)
                    .environmentObject(accounts)
                    .environmentObject(settings)
                    .environmentObject(mail)
                    .environmentObject(state)
                    .tint(Theme.accent)
                    .preferredColorScheme(colorScheme)
            } else {
                // Vinduet er ferdig (sendt, lagret eller slettet): lukk det i stedet for å vise et tomt vindu
                TomtSkrivevindu(id: id)
            }
        }
        .defaultSize(width: 680, height: 560)

        Settings {
            MacSettingsView()
                .focusedSceneValue(\.brevAnnetVindu, true)
                .environmentObject(accounts)
                .environmentObject(settings)
                .environmentObject(mail)
                .tint(Theme.accent)
                .preferredColorScheme(colorScheme)
        }
    }

    private var colorScheme: ColorScheme? {
        switch settings.appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

/// Felles tilstand for vinduene: valgt postkasse, valgt e-post og åpne skrivevinduer
@MainActor
final class MacState: ObservableObject {
    /// Brev åpner alltid i Innboks (Tor 22.12.2026). Sto du i Innboks sist, er e-posten du sto på, fortsatt valgt
    /// (gk-brev-4-22, Tor 13.12.2026: «aldri bytt hvor på en side jeg ser når appen åpner»)
    @Published var sidebar: SidebarItem? = .inbox(nil) {
        didSet { if let d = try? JSONEncoder().encode(sidebar) { UserDefaults.standard.set(d, forKey: "brev.mac.postkasse") } }
    }
    private static func lagretPostkasse() -> SidebarItem? {
        guard let d = UserDefaults.standard.data(forKey: "brev.mac.postkasse"),
              let s = try? JSONDecoder().decode(SidebarItem?.self, from: d) else { return .inbox(nil) }
        return s ?? .inbox(nil)
    }
    /// Mappen «Fra Claude» – Claudes utkast til deg (Tor 15.12.2026)
    @Published var visFraClaude = false
    @Published var selection: Set<String> = MacState.lagretPostkasse() == .inbox(nil)
        ? Set(UserDefaults.standard.stringArray(forKey: "brev.mac.valgt") ?? []) : [] {
        didSet { UserDefaults.standard.set(Array(selection.prefix(1)), forKey: "brev.mac.valgt") }
    }
    /// Startverdiene over går ikke via didSet. Uten dette ble «Sendt» o.l. stående som sist brukte postkasse når du
    /// startet i Innboks og ble der, og e-posten du sto på, var ikke valgt neste gang (kontroll 22.12.2026)
    init() {
        if let d = try? JSONEncoder().encode(sidebar) { UserDefaults.standard.set(d, forKey: "brev.mac.postkasse") }
        UserDefaults.standard.set(Array(selection.prefix(1)), forKey: "brev.mac.valgt")
    }
    /// Innhold til skrivevinduene (nøkkel: vindu-ID)
    @Published var composeContexts: [UUID: ComposeContext] = [:]
    /// E-post som skal utsettes (viser valg)
    @Published var snoozing: MailItem?
    /// Ny regel fra en e-post (høyreklikk → «Lag regel for …»)
    @Published var ruleDraft: MailRule?
    /// «Lag regel» med Claudes forslag, fra en e-post
    @Published var ruleBuilderItem: MailItem?
    /// Økes når du klikker i sidemenyen (også på mappen du står i), så søket avsluttes
    @Published var avsluttSøk = 0
    /// Økes av «Søk» (⌘F) i menyen Postkasse: markøren settes i søkefeltet over lista (12.12.2026)
    @Published var fokuserSøk = 0
    /// Logget inn i gjørelista? Vises tydelig i hovedvinduet når den mangler (Tor 2.12.2026)
    @Published var gjoreInnlogget = GjorelisteInnlogging.innloggetSom != nil
    @Published var visInnlogging = false
    /// E-post som er på vei ut av lista (arkivert/slettet): skjules med en gang med animasjon,
    /// før serveren er ferdig, så raden krymper bort jevnt som i Spark og Mail (Tor 3.12.2026)
    /// Ligger i RadUtgang, som bare lista følger: før tegnet hele vinduet seg på nytt – også leseren med
    /// e-posten – for hvert steg i animasjonen, og arkivering hakket (Tor 17.12.2026: «1-2 fps»)
    var fjernes: Set<String> {
        get { RadUtgang.shared.fjernes }
        set { RadUtgang.shared.fjernes = newValue }
    }
    /// Rader som glir ut akkurat nå (tastatur og meny), med hva som skjer med dem
    var utgang: [String: SwipeAction] {
        get { RadUtgang.shared.utgang }
        set { RadUtgang.shared.utgang = newValue }
    }
    /// Mappen som lastes nå; stoppes når du bytter mappe før den er ferdig (Tor 17.12.2026)
    var mappeLasting: Task<Void, Never>?
    /// Radene i lista slik de vises (settes av lista), for å velge neste e-post etter arkivering
    var rekkefølge: [String] = []
    /// Mappene per konto, til «Flytt til mappe» i høyreklikkmenyen og leseren (12.12.2026).
    /// Hentes i bakgrunnen, så menyen har dem klare når den åpnes.
    @Published var mapper: [UUID: [String]] = [:]

    /// Kontoens egne mapper, uten spesialmappene og innboksen (til sidemenyen og Magasin-menyen)
    func egneMapper(_ konto: UUID) -> [String] {
        let spesial = ["inbox", "drafts", "sent", "trash", "junk", "spam", "archive", "all mail", "starred", "important",
                       "kladd", "sendt", "papirkurv", "søppelpost", "arkiv", "utkast", "sent mail", "deleted items", "sent items"]
        return (mapper[konto] ?? []).filter { navn in
            let siste = (navn.split(separator: "/").last.map(String.init) ?? navn).lowercased()
            return !navn.hasPrefix("[Gmail]") && !spesial.contains(siste) && navn.uppercased() != "INBOX"
        }
    }

    /// Slipp av e-post fra lista på en mappe i sidemenyen (forslag 20.12.2026). `ider` er radenes id-er;
    /// er raden en del av et utvalg, flyttes hele utvalget, og hele samtalen som ellers.
    func slipp(_ ider: [String], _ mail: MailStore, i konto: UUID, til mål: SlippMål) -> Bool {
        let rader = ider.flatMap { $0.split(separator: "\n").map(String.init) }
        let alle = helSamtale(rader.compactMap { mail.item($0) }, mail).filter { $0.accountID == konto }
        guard !alle.isEmpty else { return false }
        switch mål {
        case .arkiv: fjern(alle) { await mail.archive($0) }
        case .papirkurv: fjern(alle, som: .trash) { await mail.trash($0) }
        case .mappe(let navn):
            let ute = alle.filter { $0.folder != navn }
            guard !ute.isEmpty else { return false }
            fjern(ute, som: .move) { await mail.move($0, to: navn) }
        }
        return true
    }
    private var henterMapper: Set<UUID> = []

    func hentMapper(_ mail: MailStore, for konto: UUID) {
        guard mapper[konto] == nil, !henterMapper.contains(konto) else { return }
        henterMapper.insert(konto)
        Task { @MainActor in
            let liste = await mail.mapperStille(for: konto)
            henterMapper.remove(konto)
            if !liste.isEmpty { mapper[konto] = liste }
        }
    }
    /// Samtalene i lista (regnes én gang per endring), også for hurtigtastene
    let samtaler = SamtaleBuffer()

    /// Hele samtalen bak de valgte radene, med ferske flagg fra MailStore. E, Delete, lest og fest gjelder
    /// alle e-postene i samtalen, som sveip og høyreklikk (Tor 7.12.2026: E arkiverte bare én e-post i tråden).
    func helSamtale(_ valgte: [MailItem], _ mail: MailStore) -> [MailItem] {
        var sett = Set<String>()
        return valgte.flatMap { samtaler.medlemmer[$0.id] ?? [$0] }
            .filter { sett.insert($0.id).inserted }
            .map { mail.item($0.id) ?? $0 }
    }
    /// Innstillingen «Etter arkivering»: gå til neste e-post (settes av lista)
    var gåTilNeste = true

    /// Arkiver/slett/utsett med en jevn animasjon: raden krymper bort, de under glir opp,
    /// og styreflaten gir et lite «klikk».
    /// `glid`: raden glir ut med farge og ikon først (E, Delete, meny). Ved sveip gjør systemet det selv.
    func fjern(_ alle: [MailItem], som: SwipeAction = .archive, glid: Bool = true, ogsåRader: Set<String> = [],
               _ handling: @escaping (MailItem) async -> Void) {
        let ider = Set(alle.map(\.id)).union(ogsåRader)
        guard !ider.isEmpty else { return }
        // Som Mail og innstillingen «Etter arkivering»: neste e-post blir valgt (Tor 3.12.2026)
        if !selection.isDisjoint(with: ider) {
            let gjenværende = rekkefølge.filter { !ider.contains($0) && !fjernes.contains($0) }
            let sisteIndeks = rekkefølge.lastIndex(where: { ider.contains($0) }) ?? 0
            let neste = rekkefølge[min(sisteIndeks + 1, rekkefølge.count)...].first { !ider.contains($0) && !fjernes.contains($0) }
                ?? gjenværende.last
            selection = gåTilNeste ? (neste.map { [$0] } ?? []) : selection.subtracting(ider)
        }
        selection.subtract(ider)
        NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
        Task { @MainActor in
            if glid {
                // 1: raden blir farget (grønn = arkiv, rød = slett) med ikon, og innholdet glir ut til venstre
                withAnimation(.easeIn(duration: 0.22)) { for id in ider { utgang[id] = som } }
                try? await Task.sleep(for: .milliseconds(240))
            }
            // 2: raden krymper bort og de under glir opp
            withAnimation(.smooth(duration: 0.28)) { fjernes.formUnion(ider) }
            for id in ider { utgang[id] = nil }
            // La animasjonen gå ferdig før lista under endres
            try? await Task.sleep(for: .milliseconds(300))
            for i in alle { await handling(i) }
            try? await Task.sleep(for: .seconds(1))
            fjernes.subtract(ider)
        }
    }

    // MARK: Skrivevinduer som var åpne da Brev ble avsluttet (Tor 7.12.2026)
    // Før ble ALLE lokale kladder fra de siste 14 dagene åpnet ved oppstart – også svar du bare
    // begynte på og gikk fra – så det sto mange gamle kladder åpne hver gang.

    /// Settes når Brev avsluttes, så vinduene som lukkes da huskes som åpne
    nonisolated(unsafe) static var avslutter = false
    private static let åpneNøkkel = "brev.mac.apneSkrivevinduer"

    static func merkÅpent(_ kladd: UUID, _ åpent: Bool) {
        var sett = Set(UserDefaults.standard.stringArray(forKey: åpneNøkkel) ?? [])
        if åpent { sett.insert(kladd.uuidString) } else { sett.remove(kladd.uuidString) }
        UserDefaults.standard.set(Array(sett), forKey: åpneNøkkel)
    }

    /// Kladdene som sto i eget vindu da Brev ble avsluttet. Lista tømmes; vinduene som åpnes, merker seg selv igjen.
    static func taÅpneVinduer() -> Set<String> {
        let sett = Set(UserDefaults.standard.stringArray(forKey: åpneNøkkel) ?? [])
        UserDefaults.standard.removeObject(forKey: åpneNøkkel)
        return sett
    }

    func newCompose(_ context: ComposeContext) -> UUID {
        let id = UUID()
        composeContexts[id] = context
        return id
    }

    /// Svar eller videresending under e-posten i hovedvinduet, som i Gmail (Tor 3.12.2026)
    struct InlineSvar: Equatable { let id: UUID; let itemID: String }
    @Published var inlineSvar: InlineSvar?
    /// Svar under e-posten som står på skjermen nå. Det du skriver i dem ligger bare i skrivefeltet til det lukkes,
    /// så composeContexts er gammel for dem (gk-brevmac-06). Ikke @Published: endres når visningen kommer og går.
    var synligeInline = Set<UUID>()
    /// Svar som ble byttet ut med et nytt mens de sto på skjermen: skrivefeltet avgjør selv når det lukkes
    /// om det skal til eget vindu (med teksten slik den er da)
    var byttetUtInline = Set<UUID>()

    /// Starter et svar under e-posten. Er det alt et påbegynt svar et annet sted, flyttes det til eget vindu så ingenting går tapt.
    func svarInline(_ context: ComposeContext, itemID: String, openWindow: OpenWindowAction, mail: MailStore? = nil) {
        if let gammel = inlineSvar, synligeInline.contains(gammel.id) {
            // Står på skjermen (svar/⌘R en gang til på samme e-post): før ble den gamle, tomme utgaven sjekket her,
            // og det du hadde skrevet forsvant til Kladd. Nå avgjør skrivefeltet det i onDisappear.
            byttetUtInline.insert(gammel.id)
        } else if let gammel = inlineSvar, let c = composeContexts[gammel.id] {
            let tekst = c.body.replacingOccurrences(of: c.insertedSignature ?? "", with: "")
            if !tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !c.attachments.isEmpty {
                // Et halvskrevet svar fra før legges i Kladd i stedet for å åpnes som nytt vindu ved siden av
                // det nye svaret nederst (Tor 17.12.2026: «åpnet svar både i bunn og som nytt vindu»).
                // Bare om det ikke kan lagres, åpnes det i eget vindu, så ingenting går tapt.
                // Lagres utenfor hovedtråden (yt-brev-26); resten kjøres når kladden er skrevet
                let gammelID = gammel.id
                LocalDrafts.lagreIBakgrunnen(c) { [weak self] _ in
                    if let mail, LocalDrafts.tilKladdEllerFjern(c.draftKey, mail: mail) {
                        self?.composeContexts[gammelID] = nil
                    } else {
                        openWindow(id: "compose", value: gammelID)
                    }
                }
            } else {
                composeContexts[gammel.id] = nil
            }
        }
        inlineSvar = InlineSvar(id: newCompose(context), itemID: itemID)
    }
}

/// Det som kan velges i sidemenyen
enum SidebarItem: Hashable, Codable {
    case inbox(UUID?)              // nil = alle innbokser
    case unread, pinned, snoozed
    /// VIP-avsendere (forslag 20.12.2026)
    case vip
    /// Utboks: det som venter på å bli sendt eller er planlagt (vises i stedet for lista)
    case outbox
    /// Venter på svar: «Påminn meg hvis ingen svarer» (Tor 17.12.2026), vises i stedet for lista
    case oppfolging
    /// Smart filter (egen postkasse)
    case filter(UUID)
    case folder(SpecialFolder)     // alle kontoer
    case accountFolder(UUID, SpecialFolder)
    /// En av kontoens egne IMAP-mapper (forslag 20.12.2026)
    case egenMappe(UUID, String)

    var scope: MailboxScope {
        switch self {
        case .inbox: return .all
        case .unread: return .unread
        case .pinned: return .flagged
        case .snoozed: return .snoozed
        case .vip: return .vip
        case .outbox, .oppfolging: return .all
        case .filter(let id): return .filter(id)
        case .folder(let f), .accountFolder(_, let f): return .folder(f)
        case .egenMappe(let id, let navn): return .egenMappe(id, navn)
        }
    }

    var accountFilter: UUID? {
        switch self {
        case .inbox(let id): return id
        case .accountFolder(let id, _), .egenMappe(let id, _): return id
        default: return nil
        }
    }
}

/// Lukker et skrivevindu som ikke har noe innhold (lenger)
private struct TomtSkrivevindu: View {
    let id: UUID?
    @Environment(\.dismissWindow) private var dismissWindow
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .onAppear {
                if let id { dismissWindow(id: "compose", value: id) } else { dismiss() }
            }
    }
}


/// Samtalene i lista regnes ut én gang per endring i lista, ikke flere ganger for hver tegning og rad
/// (Tor 7.12.2026: Mac-en hakket; feiljakt b10-03). Nøkkelen tar med alt som endrer radene
/// (lest, festet, forhåndsvisning), så resultatet er nøyaktig det samme som å regne på nytt.
@MainActor
final class SamtaleBuffer {
    private var nøkkel: Int?
    private var resultat: (rows: [MailItem], members: [String: [MailItem]]) = ([], [:])
    private(set) var medlemmer: [String: [MailItem]] = [:]

    private var sistVersjon: Int?

    /// `versjon`: endres når noe i lista kan ha endret seg (MailStore.endringer m.m.). Er den lik forrige gang,
    /// gis forrige svar uten å gå gjennom alle e-postene (gk-brev-4-09: lista ble hashet flere ganger per tegning).
    func samtaler(versjon: Int, _ items: () -> [MailItem]) -> (rows: [MailItem], members: [String: [MailItem]]) {
        if versjon == sistVersjon, nøkkel != nil { return resultat }
        sistVersjon = versjon
        return samtaler(items())
    }

    func samtaler(_ items: [MailItem]) -> (rows: [MailItem], members: [String: [MailItem]]) {
        var h = Hasher()
        h.combine(items.count)
        for i in items {
            h.combine(i.id)
            h.combine(i.subject)
            h.combine(i.isSeen)
            h.combine(i.isFlagged)
            h.combine(i.preview)
        }
        let ny = h.finalize()
        if ny != nøkkel {
            resultat = MailStore.collapseThreads(items)
            nøkkel = ny
        }
        medlemmer = resultat.members
        return resultat
    }

    /// Lista viser ikke samtaler (søk, kladd, utsatt, innstillingen av)
    func ingen() { medlemmer = [:]; sistVersjon = nil }
}


/// Radene som er på vei ut av lista (arkiver/slett). Egen observerbar, så bare lista tegnes på nytt
/// mens de glir ut og krymper bort – ikke leseren, sidemenyen og verktøylinja (Tor 17.12.2026).
@MainActor final class RadUtgang: ObservableObject {
    static let shared = RadUtgang()
    @Published var fjernes: Set<String> = []
    @Published var utgang: [String: SwipeAction] = [:]
}

/// Hvor e-post som slippes i sidemenyen havner (forslag 20.12.2026)
enum SlippMål { case arkiv, papirkurv, mappe(String) }
