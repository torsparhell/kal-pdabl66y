import SwiftUI
#if os(macOS)
import AppKit
#endif

// MARK: - Autolagring (felles fra 21.12.2026)
//
// Tor 7.12.2026: alt han skriver eller endrer skal lagres, så Tilbake, lukking og appbytte aldri mister noe.
// «Avbryt» lagrer ikke. To mønstre som appene hadde hver sin kopi av:
//   • UtsattLagring – lagre litt etter siste tastetrykk (fra Møter, feiljakt gk-mote-13)
//   • .lagreVedBortgang – lagre når skjermen forsvinner eller appen legges bort (fra Budsjett)
// (Regnskaps `Autolagring` er noe annet: kladdelageret til føringssiden, i felles/Regnskap.)

/// Kjører en lagring litt etter siste kall med samme nøkkel, så det ikke lagres for hvert tastetrykk. Ventetiden
/// ligger her og ikke i hver skjerm, så alt som venter kan lagres med en gang når appen går i bakgrunnen eller avsluttes.
@MainActor
public final class UtsattLagring {
    private let ventetid: Double
    private var venter: [String: () -> Void] = [:]
    private var oppgaver: [String: Task<Void, Never>] = [:]

    public init(sekunder: Double = 1) { ventetid = sekunder }

    /// Kjører `lagre` etter ventetiden. Et nytt kall med samme nøkkel (for eksempel «sak-<id>») starter tiden på nytt.
    public func snart(_ nokkel: String, _ lagre: @escaping () -> Void) {
        oppgaver[nokkel]?.cancel()
        venter[nokkel] = lagre
        oppgaver[nokkel] = Task { [weak self, ventetid] in
            try? await Task.sleep(for: .seconds(ventetid))
            guard !Task.isCancelled, let self else { return }
            self.oppgaver[nokkel] = nil
            self.venter.removeValue(forKey: nokkel)?()
        }
    }

    /// Lagrer det som venter for én nøkkel med en gang (feltet forsvinner fra skjermen)
    public func na(_ nokkel: String) {
        oppgaver.removeValue(forKey: nokkel)?.cancel()
        venter.removeValue(forKey: nokkel)?()
    }

    /// Glemmer det som venter (skjermen lagret det selv)
    public func avbryt(_ nokkel: String) {
        oppgaver.removeValue(forKey: nokkel)?.cancel()
        venter[nokkel] = nil
    }

    /// Lagrer alt som venter, med en gang – appen går i bakgrunnen eller avsluttes
    public func altNa() {
        for t in oppgaver.values { t.cancel() }
        oppgaver = [:]
        let alle = venter
        venter = [:]
        for f in alle.values { f() }
    }
}

private struct LagreVedBortgang: ViewModifier {
    let lagre: () -> Void
    #if os(iOS)
    @Environment(\.scenePhase) private var fase
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onDisappear { lagre() }
            .onChange(of: fase) { _, ny in if ny != .active { lagre() } }
        #elseif os(macOS)
        content
            .onDisappear { lagre() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in lagre() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in lagre() }
        #else
        content.onDisappear { lagre() }
        #endif
    }
}

public extension View {
    /// Autolagring for et skjema Tor har fra før: `lagre` kalles når skjermen forsvinner (Tilbake, sveip ned), når appen
    /// legges bort (iPhone: appveksleren og bakgrunnen; Mac: en annen app får fokus) og når Mac-appen avsluttes.
    /// `lagre` kan bli kalt flere ganger og må selv la være når ingenting er endret – eller når Tor trykket «Avbryt».
    func lagreVedBortgang(_ lagre: @escaping () -> Void) -> some View {
        modifier(LagreVedBortgang(lagre: lagre))
    }
}
