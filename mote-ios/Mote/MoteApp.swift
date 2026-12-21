import CoreSpotlight
import Felles
import SwiftUI

@main
struct MoteApp: App {
    @State private var store = Store()
    @State private var innlogget = API.shared.isLoggedIn
    @State private var importFil: URL?
    @Environment(\.scenePhase) private var fase

    init() { Krasjrapport.start(app: "mote"); Feillogg.tilgang = { try? await API.shared.token() } }

    var body: some Scene {
        WindowGroup {
            Group {
                if innlogget {
                    Hovedvisning()
                        .task { await store.lastMoter() }
                        .task { Live.shared.start(store) }   // endringer skyves hit fra Supabase (Tor 9.12.2026)
                        .task { Varsler.shared.start(store) }  // varsel om møtestart og nye sakspapirer (Tor: ja 20.12.2026)
                } else {
                    LoginView { innlogget = true }
                }
            }
            .environment(store)
            .onReceive(NotificationCenter.default.publisher(for: .loggetUt)) { _ in innlogget = false; Live.shared.stopp(); store.ryddEtterUtlogging() }
            .onChange(of: fase) { _, f in
                // Notatet som venter på autolagringen, lagres før appen kan bli drept (feiljakt gk-mote-13)
                if f != .active { store.lagreAltNa(straks: f == .background) }
                if f == .active, innlogget {
                    Live.shared.start(store)
                    Task { await store.oppfriskAlt() }   // starter selv med møtelista – før ble den hentet to ganger (gk-mote-1-14)
                } else if f == .background {
                    Live.shared.stopp()
                    OpptakStore.shared.fullforSlettinger()   // slettede opptak tas bort i skyen før appen kan bli drept
                }
            }
            // «Del» → «Møter» fra Mail, Filer osv. Fila kopieres inn og Tor velger møtet.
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
    }
}
