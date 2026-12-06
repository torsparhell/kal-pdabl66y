import SwiftUI

/// Almanakk på Apple Watch (6.12.2026): samme utseende som månedsvisningen i appen,
/// men med én ukesrad og tre dagskolonner. Bla med kronen eller sveip sidelengs.
@main
struct AlmanakkWatchApp: App {
    @StateObject private var mottak = KlokkeMottak()

    var body: some Scene {
        WindowGroup {
            KlokkeRot()
                .environmentObject(mottak)
                .tint(KlokkeTema.accent)
                .task { mottak.start() }
        }
    }
}

struct KlokkeRot: View {
    @EnvironmentObject var mottak: KlokkeMottak
    @State private var visSett = false

    var body: some View {
        NavigationStack {
            Group {
                if let snap = mottak.snapshot {
                    TreDagersKalender(snap: snap)
                } else {
                    ContentUnavailableView {
                        Label("Åpne Almanakk på iPhonen", systemImage: "iphone")
                    } description: {
                        Text("Kalenderen kommer fra iPhonen og vises her når den er sendt.")
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { visSett = true } label: {
                        Label("Kalendersett", systemImage: "square.stack")
                    }
                    .disabled(mottak.snapshot == nil)
                }
            }
            .sheet(isPresented: $visSett) { SettVelger() }
        }
    }
}
