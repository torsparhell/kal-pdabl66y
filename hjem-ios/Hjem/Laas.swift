import Felles
import LocalAuthentication
import SwiftUI
import UIKit

// Låst flis (Tor 27.12.2026): én flis i fullskjerm, for når han holder på med noe eller har besøk.
// Ut kommer man bare med Touch ID (eller iPadens kode). Guidet tilgang er iPadens egen sak.

/// Hvilken flis skjermen er låst til. Lagres, så den står låst også etter omstart.
@MainActor
final class Laas: ObservableObject {
    static let shared = Laas()
    private static let nøkkel = "hjem.vegg.laast"

    @Published private(set) var flis: VeggFlis? = UserDefaults.standard.data(forKey: "hjem.vegg.laast")
        .flatMap { try? JSONDecoder().decode(VeggFlis.self, from: $0) }
    @Published private(set) var feil: String?
    private var spør = false

    /// Uten kode på iPaden finnes det ingen vei ut igjen, så da vises ikke «Lås»
    static var kanLåse: Bool { LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) }

    func lås(_ f: VeggFlis) { sett(f) }

    func låsOpp() {
        guard !spør else { return }
        spør = true
        feil = nil
        let kontekst = LAContext()
        Task {
            defer { spør = false }
            do {
                if try await kontekst.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Lås opp veggskjermen") { sett(nil) }
            } catch let f as LAError where [.userCancel, .systemCancel, .appCancel].contains(f.code) {
                return
            } catch let f as LAError where f.code == .passcodeNotSet {
                // Koden er fjernet i iPadens Innstillinger: da er det ingenting å sjekke mot
                sett(nil)
            } catch {
                feil = "Kunne ikke låse opp: \(error.localizedDescription)"
                Feillogg.logg("vegg.laas", "\(error)")
            }
        }
    }

    private func sett(_ f: VeggFlis?) {
        if let f {
            UserDefaults.standard.set(try? JSONEncoder().encode(f), forKey: Self.nøkkel)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.nøkkel)
        }
        feil = nil
        flis = f
    }
}

extension EnvironmentValues {
    /// Skjermen er låst til én flis: ingenting får åpne ark eller andre sider
    @Entry var veggLaast = false
}

/// En flis i fullskjerm. Ulåst: «Lås» og «Lukk», og den lukker seg selv etter 15 minutter.
/// Låst: bare «Lås opp».
struct FullFlis<Innhold: View>: View {
    let flis: VeggFlis
    var laast = false
    @ViewBuilder var innhold: Innhold
    @ObservedObject private var lås = Laas.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 8) {
            if let f = lås.feil, laast {
                Text(f).font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .trailing)
            }
            if flis.type == .bilder {
                BildeGalleri(flis: flis) { knapper }
            } else {
                HStack(spacing: 8) { Spacer(); knapper }
                innhold.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(10)
        .background(Color(.systemGroupedBackground))
        .dynamicTypeSize(.xxLarge ... .accessibility3)
        .interactiveDismissDisabled()
        .task {
            guard !laast else { return }
            try? await Task.sleep(for: .seconds(15 * 60))
            if !Task.isCancelled { dismiss() }
        }
    }

    @ViewBuilder private var knapper: some View {
        if laast {
            Button { lås.låsOpp() } label: { KnappEtikett(tekst: "Lås opp", symbol: "lock.open") }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        } else {
            if Laas.kanLåse {
                Button {
                    // Arket lukkes, og hele veggen byttes ut med den låste flisa
                    dismiss()
                    lås.lås(flis)
                } label: { KnappEtikett(tekst: "Lås", symbol: "lock") }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
            Button { dismiss() } label: { KnappEtikett(tekst: "Lukk", symbol: "xmark") }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }
}

/// Det eneste som finnes på skjermen mens den er låst: veggen bak er ikke der i det hele tatt.
struct LaastVegg: View {
    let flis: VeggFlis
    @EnvironmentObject private var store: Store

    var body: some View {
        FullFlis(flis: flis, laast: true) { VeggInnholdAlene(flis: flis) }
            .overlay(alignment: .bottom) { AngreBobler() }
            .environmentObject(MacData.shared)
            .environment(\.veggLaast, true)
            .statusBarHidden(true)
            .persistentSystemOverlays(.hidden)
            .modifier(VeggHenting())
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { store.oppdaterSkjermlas() }
    }
}

/// Det veggen henter jevnlig: gjøremål, kalender og e-post. Brukes av veggen og av den låste flisa.
struct VeggHenting: ViewModifier {
    @ObservedObject private var data = MacData.shared

    func body(content: Content) -> some View {
        content
            .task {
                // Hent på nytt hvert annet minutt, så ferdige avtaler forsvinner og «i morgen» følger med over midnatt
                while !Task.isCancelled {
                    data.alleIDag = true
                    await data.lastOppgaver()
                    await VeggKalender.shared.hent()
                    await VeggBrev.shared.hent()
                    try? await Task.sleep(for: .seconds(120))
                }
            }
            // Fliser flyttet på den andre skjermen, og trykk på klokka, kommer med en gang
            .task { await VeggSynk.shared.lytt() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                Task { await data.lastOppgaver(); await VeggKalender.shared.hent() }
            }
            .onDisappear { data.alleIDag = false }
    }
}
