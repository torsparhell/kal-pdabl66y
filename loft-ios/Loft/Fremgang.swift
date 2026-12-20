import Charts
import SwiftUI

/// Fremgang: styrkescore over tid, rekorder per øvelse og alle øktene.
struct Fremgang: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        NavigationStack {
            List {
                Section {
                    let punkter = (0..<12).reversed().map { u in
                        Punkt(uke: u, score: lager.styrkescore(per: Date().addingTimeInterval(-Double(u) * 7 * 86400)))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Styrkescore").font(.caption).foregroundStyle(Farge.dempet)
                        Text("\(lager.styrkescore())").font(.system(.largeTitle, design: .rounded).weight(.heavy)).foregroundStyle(Farge.kropp)
                        Chart(punkter) { p in
                            AreaMark(x: .value("Uke", -p.uke), y: .value("Score", p.score)).foregroundStyle(Farge.kropp.opacity(0.2))
                            LineMark(x: .value("Uke", -p.uke), y: .value("Score", p.score)).foregroundStyle(Farge.kropp)
                        }
                        .chartXAxis(.hidden)
                        .frame(height: 120)
                        Text("Summen av beste estimerte 1RM i de fem øvelsene du gjør mest, siste 30 dager.").font(.caption).foregroundStyle(Farge.dempet)
                    }
                }
                let rekorder = rekordliste
                if !rekorder.isEmpty {
                    Section("Rekorder") {
                        ForEach(rekorder, id: \.navn) { r in
                            HStack {
                                Text(r.navn)
                                Spacer()
                                Text("\(Format.kg(r.kg)) × \(r.reps)").monospacedDigit()
                                Text("1RM \(Int(r.e1rm))").font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                    }
                }
                Section(lager.okter.isEmpty ? "" : "Økter") {
                    if lager.okter.isEmpty {
                        Text("Øktene dine kommer her.").foregroundStyle(Farge.dempet)
                    }
                    ForEach(lager.okter) { o in
                        NavigationLink { OktDetalj(okt: o) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(o.navn)
                                Text("\(o.start.formatted(.dateTime.day().month().hour().minute())) · \(Format.tonn(o.volum)) · \(o.antallSett) sett")
                                    .font(.caption).foregroundStyle(Farge.dempet)
                            }
                        }
                        .swipeActions { Button(role: .destructive) { lager.slett(o) } label: { Label("Slett", systemImage: "trash") } }
                        .contextMenu {
                            Button { lager.gjenta(o) } label: { Label("Gjenta økta", systemImage: "arrow.clockwise") }
                            Button { lager.lagreSomRutine(o) } label: { Label("Lagre som rutine", systemImage: "square.and.arrow.down.on.square") }
                            Button(role: .destructive) { lager.slett(o) } label: { Label("Slett", systemImage: "trash") }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Farge.bakgrunn)
            .refreshable { await lager.hent() }
            .navigationTitle("Fremgang")
        }
    }

    struct Rekord { var navn: String; var kg: Double; var reps: Int; var e1rm: Double }

    private var rekordliste: [Rekord] {
        var beste: [String: Rekord] = [:]
        for o in lager.okter {
            for ov in o.ovelser {
                for s in ov.ferdigeSett where s.kg > 0 {
                    let e = Lager.e1rm(s)
                    if e > (beste[ov.navn]?.e1rm ?? 0) { beste[ov.navn] = Rekord(navn: ov.navn, kg: s.kg, reps: s.reps, e1rm: e) }
                }
            }
        }
        return beste.values.sorted { $0.e1rm > $1.e1rm }
    }
}

struct OktDetalj: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    var okt: Okt
    var body: some View {
        List {
            Section { Resultatkort(okt: okt).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            if let t = okt.oppsummering { Section { Label(t, systemImage: "sparkles") } }
            ForEach(okt.ovelser) { ov in
                Section(ov.navn) {
                    ForEach(ov.ferdigeSett) { s in
                        HStack {
                            Text("\(Format.kg(s.kg)) kg × \(s.reps)").monospacedDigit()
                            if s.rekord { Image(systemName: "trophy").foregroundStyle(Farge.rekord) }
                        }
                    }
                }
            }
            if !okt.endringer.isEmpty {
                Section("Coachen justerte") { ForEach(okt.endringer, id: \.self) { Text($0.tekst) } }
            }
        }
        .navigationTitle(okt.navn)
        .navigationSubtitle(okt.start.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { lager.gjenta(okt) } label: { Label("Gjenta", systemImage: "arrow.clockwise") }
                Button { lager.lagreSomRutine(okt) } label: { Label("Lagre som rutine", systemImage: "square.and.arrow.down.on.square") }
                Button(role: .destructive) { lager.slett(okt); lukk() } label: { Label("Slett", systemImage: "trash") }
            }
        }
    }
}
