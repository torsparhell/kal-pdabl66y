// Indre skjerm (skissen 17.12.2026, Tor: «Ja»): hvordan Safari-sider legges ut når telefonen er brettet ut.
// Ett valg for alle sider; enkeltnettsteder byttes i menyen i Safari og vises under Nettsteder.
// Lagres i det du trykker. Den ytre skjermen er som før.
import SwiftUI

struct IndreSkjerm: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        Form {
            Section {
                ForEach(IndreVisning.valg, id: \.0) { valg in
                    Button {
                        lager.innst.indre = valg.0
                    } label: {
                        HStack {
                            Text(valg.1).foregroundStyle(Color.primary) // .primary alene blir knappens farge
                            Spacer()
                            if lager.innst.indre == valg.0 {
                                Image(systemName: "checkmark").foregroundStyle(.tint).fontWeight(.semibold)
                            }
                        }
                    }
                }
            } header: {
                Text("Visning")
            } footer: {
                Text(forklaring).fixedSize(horizontal: false, vertical: true)
            }

            if lager.innst.indre != "safari" {
                Section("Størrelse når Ro zoomer ut") {
                    HStack(spacing: 12) {
                        Image(systemName: "textformat.size.smaller")
                        Slider(value: Binding(
                            get: { Double(lager.innst.indreZoom) },
                            set: { lager.innst.indreZoom = Int($0.rounded()) }), in: 50...100, step: 5)
                            .accessibilityLabel("Størrelse når Ro zoomer ut")
                        Image(systemName: "textformat.size.larger")
                        Text("\(lager.innst.indreZoom) %").monospacedDigit().foregroundStyle(.secondary)
                    }
                }
                Section {
                    Toggle("Mindre overskrifter", isOn: $lager.innst.indreOverskrifter)
                } header: {
                    Text("Oppsett")
                } footer: {
                    Text("Gjelder bare når telefonen er brettet ut. Den ytre skjermen er som før.")
                }
            }
        }
        .medFeilbanner()
        .sensoryFeedback(.selection, trigger: lager.innst.indre)
        .defaultScrollAnchor(Skjermbilde.anker)
        .navigationTitle("Indre skjerm")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var forklaring: String {
        switch lager.innst.indre {
        case "pc": return "Siden legges ut som i et PC-vindu. Sender siden likevel mobilutgaven, zoomer Ro ut i stedet."
        case "zoom": return "Alt på siden blir mindre, så mer får plass."
        default: return "Safari bestemmer selv, som før."
        }
    }
}
