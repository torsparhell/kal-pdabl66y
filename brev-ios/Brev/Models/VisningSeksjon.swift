import SwiftUI

/// Innstillinger → «Søk i e-postkopien»: kobler søket til kopien på PC-en Visning (Tor 22.12.2026). Felles for iPhone og Mac.
/// iPhone skanner koden som vises på PC-en. Mac får det samme gjennom iCloud-nøkkelringen, og har derfor ingen skanner.
struct VisningSeksjon: View {
    @Binding var angre: Angring?
    @State private var oppsett: VisningSok.Oppsett?
    @State private var kontakt: VisningSok.Kontakt?
    @State private var sjekket = false
    @State private var skanner = false

    var body: some View {
        Section {
            if let o = oppsett {
                statusrad(o)
                if kontakt == .feilNøkkel { skannKnapp }
                Toggle("Søk også i e-postkopien", isOn: Binding(get: { o.på }, set: { sett(VisningSok.Oppsett(på: $0, adresse: o.adresse, nøkkel: o.nøkkel)) }))
                Button("Fjern", systemImage: "minus.circle", role: .destructive) { fjern(o) }
                    .accessibilityLabel("Fjern koblingen til Visning")
            } else {
                skannKnapp
            }
        } header: {
            // Følger med mens siden er åpen, også når koblingen kommer fra den andre enheten
            Text("Søk i e-postkopien").task {
                while !Task.isCancelled {
                    await oppdater()
                    try? await Task.sleep(for: .seconds(15))
                }
            }
        } footer: {
            Text(oppsett == nil
                 ? "Da finner søket også ord inne i gamle vedlegg, fra kopien på PC-en Visning. Koden vises på PC-en når søket er slått på der."
                 : "Finner også ord inne i vedlegg. Er PC-en av, virker søket ellers som før. Er «Søk i vedlegg» på, står det da «uten e-postkopien» ved antallet treff. Valgene gjelder både iPhone og Mac.")
                .font(fotskrift).foregroundStyle(.secondary)
        }
    }

    private var fotskrift: Font {
        #if os(macOS)
        .callout
        #else
        .footnote
        #endif
    }

    @ViewBuilder private var skannKnapp: some View {
        #if os(iOS)
        Button("Skann kode", systemImage: "qrcode.viewfinder") { skanner = true }
            .sheet(isPresented: $skanner, onDismiss: { Task { await oppdater() } }) {
                KodeSkanner(app: "Brev") { tekst in
                    guard let nytt = VisningSok.tolkKode(tekst) else { return false }
                    VisningSok.lagre(nytt)
                    return true
                }
            }
        #else
        Label("Skann koden i Brev på iPhone. Da kobles Mac-en til av seg selv.", systemImage: "iphone")
        #endif
    }

    private func statusrad(_ o: VisningSok.Oppsett) -> some View {
        let (tekst, symbol, farge, mer) = status(o)
        return Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(tekst)
                if let mer { Text(mer).font(fotskrift).foregroundStyle(.secondary) }
            }
        } icon: {
            Image(systemName: symbol).foregroundStyle(farge)
        }
        .accessibilityElement(children: .combine)
    }

    private func status(_ o: VisningSok.Oppsett) -> (String, String, Color, String?) {
        guard o.på else { return ("Slått av", "pause.circle", .secondary, nil) }
        guard sjekket, let kontakt else { return ("Sjekker kontakten", "circle.dotted", .secondary, nil) }
        switch kontakt {
        case .koblet(let klare, let alle):
            return ("Koblet til Visning", "checkmark.circle.fill", .green,
                    klare < alle ? "Klargjør søket: \(klare.formatted()) av \(alle.formatted()) e-poster" : nil)
        case .lagerIndeks: return ("Koblet til Visning", "checkmark.circle.fill", .green, "Klargjør søket på PC-en")
        case .ingen: return ("Får ikke kontakt nå", "wifi.slash", .orange, "PC-en må være på, og Tailscale må være på her.")
        case .feilNøkkel: return ("Koden gjelder ikke lenger", "exclamationmark.circle", .orange, "Vis koden på PC-en på nytt, og skann den.")
        }
    }

    private func oppdater() async {
        let nytt = VisningSok.lagret()
        if nytt != oppsett { oppsett = nytt; kontakt = nil; sjekket = false }
        guard nytt?.på == true else { return }
        let svar = await VisningSok.delt.sjekk()
        guard !Task.isCancelled, nytt == oppsett else { return }
        kontakt = svar
        sjekket = true
    }

    private func sett(_ nytt: VisningSok.Oppsett?) {
        VisningSok.lagre(nytt)
        oppsett = nytt
        kontakt = nil
        sjekket = false
        Task { await oppdater() }
    }

    private func fjern(_ gammelt: VisningSok.Oppsett) {
        sett(nil)
        withAnimation { angre = Angring(tekst: "Koblingen til Visning er fjernet", fjernet: [], tilbake: { sett(gammelt) }) }
    }
}
