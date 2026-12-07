import SwiftUI

/// «Fortsett i Regnskap» fra Brev (Tor 7.12.2026): Brev har sendt fakturaen til Fiken-innboksen og åpner
/// regnskap://bokfor?d=… med det Tor alt hadde fylt ut. Her finner vi bilaget i innboksen og åpner den samme
/// føringssiden (BokforView) med utfyllingen lagt over appens eget forslag. Ingen ny side – samme side som i Innboks.
struct FraBrevView: View {
    let utfylling: Forhandsutfylling
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var lukk
    @State private var bilag: Bilag?
    @State private var leter = true
    @State private var forsok = 0

    var body: some View {
        NavigationStack {
            Group {
                if let bilag {
                    BokforView(kilde: .fiken(bilag), forhand: utfylling)
                } else if leter {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Henter «\(utfylling.filnavn)» fra Fiken-innboksen …").foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding()
                } else {
                    ContentUnavailableView {
                        Label("Fakturaen er ikke i Fiken-innboksen ennå", systemImage: "tray")
                    } description: {
                        Text("Brev sendte «\(utfylling.filnavn)» til Fiken. Det kan ta et minutt før den dukker opp.")
                    } actions: {
                        Button("Prøv igjen") { Task { await finn() } }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .toolbar {
                if bilag == nil {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                }
            }
        }
        .task { await finn() }
    }

    private func treff() -> Bilag? {
        let navn = utfylling.filnavn.fikenTrygg.lowercased()
        let stamme = (navn as NSString).deletingPathExtension
        return store.data.innboks
            .filter { b in [b.filnavn, b.navn].compactMap { $0?.fikenTrygg.lowercased() }.contains { $0 == navn || ($0 as NSString).deletingPathExtension == stamme } }
            .max { ($0.opprettet ?? "") < ($1.opprettet ?? "") }
    }

    /// Ser i innboksen vi har; finnes den ikke, bes Supabase hente Fiken på nytt (opptil tre ganger)
    private func finn() async {
        leter = true
        defer { leter = false }
        if let b = treff() { bilag = b; return }
        for _ in 0..<3 {
            forsok += 1
            await store.oppdaterFraFiken()
            if let b = treff() { bilag = b; return }
        }
    }
}
