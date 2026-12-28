import Felles
import SwiftUI

/// En flis i fullskjerm, med «Lukk». Den lukker seg selv etter 15 minutter. Låsing er tatt bort (Tor 28.12.2026: Besøk er nok).
struct FullFlis<Innhold: View>: View {
    let flis: VeggFlis
    @ViewBuilder var innhold: Innhold
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 8) {
            if flis.type == .bilder {
                BildeGalleri(flis: flis) { lukk }
            } else {
                HStack(spacing: 8) { Spacer(); lukk }
                innhold.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(10)
        .background(Color(.systemGroupedBackground))
        .dynamicTypeSize(.xxLarge ... .accessibility3)
        .interactiveDismissDisabled()
        .task {
            try? await Task.sleep(for: .seconds(15 * 60))
            if !Task.isCancelled { dismiss() }
        }
    }

    private var lukk: some View {
        Button { dismiss() } label: { KnappEtikett(tekst: "Lukk", symbol: "xmark") }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
    }
}

/// Det veggen henter jevnlig: gjøremål, kalender og e-post. Brukes av alle veggvisningene.
struct VeggHenting: ViewModifier {
    @ObservedObject private var data = MacData.shared

    func body(content: Content) -> some View {
        content
            .task {
                // Hent på nytt hvert annet minutt, så ferdige avtaler forsvinner og «i morgen» følger med over midnatt
                while !Task.isCancelled {
                    await data.lastOppgaver()
                    await VeggKalender.shared.hent()
                    await VeggBrev.shared.hent()
                    try? await Task.sleep(for: .seconds(120))
                }
            }
            // Fliser flyttet på den andre skjermen kommer med en gang
            .task { await VeggSynk.shared.lytt() }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                Task { await data.lastOppgaver(); await VeggKalender.shared.hent() }
            }
            // Teller, ikke av/på: når to veggvisninger bytter plass, kommer den nye fram før den gamle er borte
            .onAppear { data.alleIDagTeller += 1; Berøring.shared.fest() }
            .onDisappear { data.alleIDagTeller -= 1 }
    }
}
