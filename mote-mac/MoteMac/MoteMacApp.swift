import CoreSpotlight
import Felles
import SwiftUI

/// Møter for Mac. Bruker de samme skjermene og dataene som iPhone-appen (mote-ios/Mote),
/// så alt du gjør på Macen er på telefonen med en gang, og omvendt (samme Supabase).
@main
struct MoteMacApp: App {
    @State private var store = Store()
    @State private var innlogget = API.shared.isLoggedIn
    @State private var importFil: URL?
    @Environment(\.scenePhase) private var fase

    init() { Krasjrapport.start(app: "mote"); Feillogg.tilgang = { try? await API.shared.token() } }

    var body: some Scene {
        WindowGroup("Møter", id: "hoved") {
            Group {
                if innlogget {
                    Hovedvisning()
                        .task { await store.lastMoter() }
                        // Live (Tor 9.12.2026): endringer fra telefonen, artefakten og Claude skyves hit fra Supabase
                        // med en gang, også når et annet program er i forgrunnen.
                        .task { Live.shared.start(store) }
                        .task { Varsler.shared.start(store) }  // varsel om møtestart og nye sakspapirer (Tor: ja 20.12.2026)
                } else {
                    LoginView { innlogget = true }
                        .frame(width: 440, height: 400)
                }
            }
            .environment(store)
            .frame(minWidth: 820, minHeight: 540)
            .onReceive(NotificationCenter.default.publisher(for: .loggetUt)) { _ in innlogget = false; Live.shared.stopp(); store.ryddEtterUtlogging() }
            // ⌘Q innen ett sekund etter siste tastetrykk: lagre notatet før appen lukkes (feiljakt gk-mote-13)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in store.lagreAltNa() }
            .onChange(of: fase) { _, f in
                // Notatet som venter på autolagringen, lagres med en gang (feiljakt gk-mote-13)
                if f != .active { store.lagreAltNa(straks: f == .background) }
                // oppfriskAlt starter selv med møtelista – før ble den hentet to ganger ved hvert fokusbytte (gk-mote-2-12)
                if f == .active, innlogget { Live.shared.start(store); Task { await store.oppfriskAlt() } }
                if f == .background { OpptakStore.shared.fullforSlettinger() }
            }
            // Filer som slippes på Dock-ikonet eller åpnes med Møter: velg møtet, så leser Claude dem inn.
            .onOpenURL { url in
                if url.isFileURL { importFil = url } else { Dokumentlenke.shared.apne(url, store: store) }
            }
            // Trykk på et møte i Spotlight (Snarveier.swift)
            .onContinueUserActivity(CSSearchableItemActionType) { a in
                if let u = MoteSpotlight.lenke(a) { Dokumentlenke.shared.apne(u, store: store) }
            }
            .dokumentlenkeStatus()
            .sheet(item: $importFil) { fil in
                ImportArk(fil: fil).environment(store)
            }
        }
        .defaultSize(width: 1280, height: 820)
        .commands { MoteKommandoer(store: store, innlogget: innlogget) }

        Settings {
            // Samme side som tannhjulet på iPhone (mote-ios/Mote/Innstillinger.swift)
            Innstillinger()
                .environment(store)
        }
    }
}

/// Menylinja: Nytt møte, Oppdater og hurtigtaster til fanene.
struct MoteKommandoer: Commands {
    let store: Store
    let innlogget: Bool
    /// Møtet som er åpent i vinduet (settes i MoterView), så Del og Skriv ut virker i både Magasin og klassisk liste
    @FocusedValue(\.aapentMote) private var aapentMote: String?

    private var motet: Mote? { innlogget ? aapentMote.flatMap { store.mote($0) } : nil }

    var body: some Commands {
        // Arkiv: del og skriv ut notatene til møtet som er åpent (12.12.2026). Innholdet hentes når du velger punktet.
        CommandGroup(replacing: .importExport) {
            Button("Del notatene mine") {
                guard let m = motet else { return }
                DelNotater.delFraMenyen(mote: m, notat: m.mine_notater, saker: store.saker[m.id] ?? [])
            }
            .disabled(motet == nil)
        }
        CommandGroup(replacing: .printItem) {
            Button("Skriv ut sakslista med notater") {
                guard let m = motet else { return }
                DelNotater.skrivUt(mote: m, notat: m.mine_notater, saker: store.saker[m.id] ?? [])
            }
            .keyboardShortcut("p")
            .disabled(motet == nil)
        }
        CommandGroup(replacing: .newItem) {
            Button("Nytt møte") {
                NotificationCenter.default.post(name: .visFane, object: "moter")
                NotificationCenter.default.post(name: .nyttMote, object: nil)
            }
            .keyboardShortcut("n")
            .disabled(!innlogget)
        }
        CommandGroup(after: .sidebar) {
            Button("Oppdater") { Task { await store.lastMoter() } }
                .keyboardShortcut("r")
                .disabled(!innlogget)
            Divider()
            Button("Møter") { NotificationCenter.default.post(name: .visFane, object: "moter") }
                .keyboardShortcut("1")
            Button("Ta stilling") { NotificationCenter.default.post(name: .visFane, object: "stilling") }
                .keyboardShortcut("2")
            Button("Spør") { NotificationCenter.default.post(name: .visFane, object: "spor") }
                .keyboardShortcut("3")
            Button("Politikk") { NotificationCenter.default.post(name: .visFane, object: "politikk") }
                .keyboardShortcut("4")
            Button("Søk") { NotificationCenter.default.post(name: .visFane, object: "sok") }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            // ⌘F (skisse 12, 12.12.2026): markøren i søkefeltet – møtelista, eller Søk når den fanen er framme
            Button("Finn") { NotificationCenter.default.post(name: .finn, object: nil) }
                .keyboardShortcut("f")
                .disabled(!innlogget)
        }
        // Fet, kursiv og understrek i notatfeltene (Tor 9.12.2026). Virker der markøren står i et notat (NotatFelt.swift).
        CommandMenu("Format") {
            Button("Fet") { NSApp.sendAction(#selector(NotatNSTextView.notatFet(_:)), to: nil, from: nil) }
                .keyboardShortcut("b")
            Button("Kursiv") { NSApp.sendAction(#selector(NotatNSTextView.notatKursiv(_:)), to: nil, from: nil) }
                .keyboardShortcut("i")
            Button("Understrek") { NSApp.sendAction(#selector(NotatNSTextView.notatUnderstrek(_:)), to: nil, from: nil) }
                .keyboardShortcut("u")
        }
    }
}
