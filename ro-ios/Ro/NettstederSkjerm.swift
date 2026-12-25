// Fanen Nettsteder: det du har gjort for enkeltnettsteder fra menyen i Safari (låst mørk/lys, fjernede ting,
// pause). Hver ting kan endres eller angres her (skisse 4, teksten under menyen).
import SwiftUI

struct NettstederSkjerm: View {
    @EnvironmentObject var lager: Lager

    private var sider: [String] { lager.innst.sider.keys.sorted() }

    var body: some View {
        RoListe {
            if sider.isEmpty {
                ContentUnavailableView {
                    Label("Ingenting ennå", systemImage: "globe")
                } description: {
#if os(macOS)
                    Text("I Safari:\n1. Trykk på Ro-knappen i verktøylinja\n2. Lås mørk modus, fjern noe eller sett siden på pause")
#else
                    Text("I Safari:\n1. Trykk på puslebiten i adressefeltet\n2. Velg Ro\n3. Lås mørk modus, fjern noe eller sett siden på pause")
#endif
                }
                .listRowBackground(Color.clear)
            }
            ForEach(sider, id: \.self) { side in
                NavigationLink(value: side) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(side).fixedSize(horizontal: false, vertical: true)
                        Text(oppsummering(lager.innst.sider[side] ?? Justering()))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .swipeActions {
                    Button("Nullstill", systemImage: "arrow.uturn.backward", role: .destructive) { nullstill(side) }
                }
            }
        }
        .navigationTitle("Nettsteder")
        .navigationDestination(for: String.self) { NettstedSkjerm(side: $0) }
        .refreshable { lager.hentPaaNytt() }
    }

    private func nullstill(_ side: String) {
        lager.endre("\(side) er nullstilt") { $0.sider[side] = nil }
    }

    private func oppsummering(_ j: Justering) -> String {
        var deler: [String] = []
        if j.pauset { deler.append("På pause") }
        if let m = j.mork { deler.append(m == "mork" ? "Alltid mørk" : "Alltid lys") }
        if let v = j.indre { deler.append("Indre skjerm: \(IndreVisning.navn(v))") }
        if !j.fjernet.isEmpty { deler.append(j.fjernet.count == 1 ? "1 ting fjernet" : "\(j.fjernet.count) ting fjernet") }
        return deler.joined(separator: " · ")
    }
}

/// Ett nettsted. Trykk rett på valgene; fjernede ting tas tilbake med Vis igjen (angres i boblen).
struct NettstedSkjerm: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    let side: String

    private var j: Binding<Justering> {
        Binding(
            get: { lager.innst.sider[side] ?? Justering() },
            set: { ny in lager.innst.sider[side] = ny.tom ? nil : ny })
    }

    var body: some View {
        Form {
            if LangtNavn.gjelder(side) {
                Section { Text(side).fixedSize(horizontal: false, vertical: true) }
            }
            Section {
                Picker("Mørk modus her", selection: Binding(
                    get: { j.wrappedValue.mork ?? "folg" },
                    set: { j.wrappedValue.mork = $0 == "folg" ? nil : $0 })) {
                    Text("Følg").tag("folg")
                    Text("Mørk").tag("mork")
                    Text("Lys").tag("lys")
                }
#if os(iOS)
                Picker("Indre skjerm her", selection: Binding(
                    get: { j.wrappedValue.indre ?? "folg" },
                    set: { j.wrappedValue.indre = $0 == "folg" ? nil : $0 })) {
                    Text("Følg appen").tag("folg")
                    ForEach(IndreVisning.valg, id: \.0) { Text($0.1).tag($0.0) }
                }
#endif
                Toggle("Pause verktøyene her", isOn: j.pauset)
            }
            Section {
                if j.wrappedValue.fjernet.isEmpty {
                    Text("Ingenting fjernet.").foregroundStyle(.secondary)
                }
                ForEach(j.wrappedValue.fjernet, id: \.self) { v in
                    HStack {
                        // Lesbar beskrivelse i stedet for rå CSS-velger (kodegjennomgang 21.12.2026, ro-5).
                        Text(j.wrappedValue.beskrivelse(v))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Vis igjen") {
                            lager.endre("Vises igjen på \(side)") { i in
                                var ny = i.sider[side] ?? Justering()
                                ny.fjernet.removeAll { $0 == v }
                                ny.navn[v] = nil
                                i.sider[side] = ny.tom ? nil : ny
                            }
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } header: {
                Text("Fjernet fra siden")
            }
            // Synlig Nullstill i tillegg til sveipet i lista (designgjennomgang 20.12.2026); angres i boblen.
            Section {
                Button("Nullstill", systemImage: "arrow.uturn.backward", role: .destructive) {
                    lager.endre("\(side) er nullstilt") { $0.sider[side] = nil }
                    lukk()
                }
            }
        }
<<<<<<< ours
        .roSkjema()
=======
        .defaultScrollAnchor(Skjermbilde.anker)
>>>>>>> theirs
        .medFeilbanner()
        .navigationTitle(LangtNavn.tittel(side))
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
    }
}
