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
                // Kalendersett (Tor 7.12.2026): samme ikon som på iPhonen, grått i stedet for knallblått.
                // Er et sett med eget ikon valgt (Jobb = tog, Privat = person), vises det ikonet, fylt.
                ToolbarItem(placement: .topBarTrailing) {
                    Button { visSett = true } label: {
                        Image(systemName: settIkon)
                            .font(.footnote.weight(.semibold))
                    }
                    .tint(.gray)
                    .accessibilityLabel("Kalendersett")
                    .accessibilityValue(settNavn)
                    .disabled(mottak.snapshot == nil)
                }
            }
            .sheet(isPresented: $visSett) { SettVelger() }
        }
    }

    /// Settet som vises på klokka nå (nil = alle kalendere)
    private var aktivtSett: WidgetSnapshot.CalSet? {
        guard let snap = mottak.snapshot else { return nil }
        let id = (mottak.sett == nil || mottak.sett == "app") ? snap.activeSetID : mottak.sett
        return snap.sets.first { $0.id == id }
    }

    private var settIkon: String {
        if let ikon = aktivtSett?.ikon { return ikon + ".fill" }
        return "square.stack.3d.up"
    }

    private var settNavn: String { aktivtSett?.name ?? "Alle kalendere" }
}
