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
                            NavigationLink { OvelseFremgang(navn: r.navn) } label: { RadEllerStabel {
                                Text(r.navn)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                HStack {
                                    Text("\(Format.kg(r.kg)) × \(r.reps)").monospacedDigit()
                                    Text("1RM \(Int(r.e1rm))").font(.caption).foregroundStyle(Farge.dempet)
                                }
                            } }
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
            .huskerRullested("fremgang")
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
        // Viser den lagrede utgaven, så rettinger synes med en gang.
        let okt = lager.okter.first { $0.id == self.okt.id } ?? self.okt
        List {
            Section { Resultatkort(okt: okt).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
            if let t = okt.oppsummering { Section { Label(t, systemImage: "sparkles") } }
            ForEach(okt.ovelser) { ov in
                Section {
                    ForEach(ov.ferdigeSett) { s in
                        // Retting av ferdige økter (designgjennomgangen 20.12.2026): trykk rett på kg eller reps.
                        RadEllerStabel {
                          HStack(spacing: 6) {
                            tallfelt(Format.kg(s.kg), "kg") { lager.rettSett(okt.id, ov.id, s.id, kg: Double($0.replacingOccurrences(of: ",", with: "."))) }
                            Text("kg ×").foregroundStyle(Farge.dempet).fixedSize()
                            tallfelt("\(s.reps)", "reps") { lager.rettSett(okt.id, ov.id, s.id, reps: Int($0)) }
                          }
                          HStack(spacing: 6) {
                            if !s.merknad.isEmpty { Text(s.merknad).font(.caption).foregroundStyle(Farge.dempet) }
                            Spacer(minLength: 0)
                            if s.rekord { Image(systemName: "trophy").foregroundStyle(Farge.rekord) }
                            Button { lager.slettSett(okt.id, ov.id, s.id) } label: { Image(systemName: "trash") }
                                .buttonStyle(.borderless).foregroundStyle(Farge.dempet)
                                .frame(minWidth: 44, minHeight: 44)
                                .accessibilityLabel("Slett settet")
                          }
                        }
                        .swipeActions { Button(role: .destructive) { lager.slettSett(okt.id, ov.id, s.id) } label: { Label("Slett settet", systemImage: "trash") } }
                        .contextMenu { Button(role: .destructive) { lager.slettSett(okt.id, ov.id, s.id) } label: { Label("Slett settet", systemImage: "trash") } }
                    }
                    if let n = ov.notat, !n.isEmpty { Label(n, systemImage: "note.text").font(.subheadline).foregroundStyle(Farge.dempet) }
                    NavigationLink { OvelseFremgang(navn: ov.navn) } label: {
                        Label("Fremgang i \(ov.navn)", systemImage: "chart.line.uptrend.xyaxis").foregroundStyle(Farge.handling)
                    }
                } header: { Text(ov.navn) }
            }
            if !okt.endringer.isEmpty {
                Section("Coachen justerte") { ForEach(okt.endringer, id: \.self) { Text($0.tekst) } }
            }
        }
        .scrollDismissesKeyboard(.interactively)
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

/// Lite felt for kg eller reps som ser redigerbart ut og lagres mens du skriver.
private struct Tallfelt: View {
    var verdi: String
    var navn: String
    var lagre: (String) -> Void
    @State var tekst = ""
    @ScaledMetric(relativeTo: .body) private var bredde: CGFloat = 58
    var body: some View {
        TextField(navn, text: $tekst)
            .keyboardType(.decimalPad)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .frame(width: bredde)
            .padding(.vertical, 4).padding(.horizontal, 6)
            .background(Farge.kort2, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .onAppear { tekst = verdi }
            .onChange(of: tekst) { _, ny in if ny != verdi, !ny.isEmpty { lagre(ny) } }
            .accessibilityLabel(navn)
    }
}

extension OktDetalj {
    fileprivate func tallfelt(_ verdi: String, _ navn: String, lagre: @escaping (String) -> Void) -> some View {
        Tallfelt(verdi: verdi, navn: navn, lagre: lagre)
    }
}

/// Fremgang for én øvelse (designgjennomgangen 20.12.2026, som i Hevy): graf for estimert 1RM, tyngste sett
/// eller volum per økt, rekordene og hver gang du har gjort den.
struct OvelseFremgang: View {
    @EnvironmentObject var lager: Lager
    var navn: String
    @State var maal = "1RM"
    @Environment(\.dynamicTypeSize) private var skrift

    struct Gang: Identifiable { var id: UUID; var dato: Date; var sett: [Sett]; var e1rm: Double; var tyngst: Double; var volum: Double }

    private var ganger: [Gang] {
        lager.okter.compactMap { o -> Gang? in
            let sett = o.ovelser.filter { $0.navn.lowercased() == navn.lowercased() }.flatMap(\.ferdigeSett)
            guard !sett.isEmpty else { return nil }
            return Gang(id: o.id, dato: o.start, sett: sett, e1rm: sett.map(Lager.e1rm).max() ?? 0,
                        tyngst: sett.map(\.kg).max() ?? 0, volum: sett.reduce(0) { $0 + $1.kg * Double($1.reps) })
        }
        .sorted { $0.dato < $1.dato }
    }

    var body: some View {
        let g = ganger
        List {
            Section {
                Picker("Mål", selection: $maal) {
                    Text("Estimert 1RM").tag("1RM")
                    Text("Tyngste").tag("Tyngste")
                    Text("Volum").tag("Volum")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                if g.count < 2 {
                    Text("Grafen kommer når du har gjort \(navn) minst to ganger.").font(.subheadline).foregroundStyle(Farge.dempet)
                } else {
                    Chart(g) { p in
                        let v = verdi(p)
                        LineMark(x: .value("Dato", p.dato), y: .value(maal, v)).foregroundStyle(Farge.kropp)
                        PointMark(x: .value("Dato", p.dato), y: .value(maal, v)).foregroundStyle(Farge.kropp)
                    }
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: skrift.isAccessibilitySize ? 2 : 5)) {
                            AxisGridLine(); AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .chartYAxisLabel(maal == "Volum" ? "kg totalt" : "kg")
                    .frame(height: 180)
                    .sensoryFeedback(.selection, trigger: maal)
                }
            }
            if let beste = g.max(by: { $0.e1rm < $1.e1rm }), let tyngst = g.max(by: { $0.tyngst < $1.tyngst }) {
                Section("Rekorder") {
                    LabeledContent("Beste estimerte 1RM", value: "\(Int(beste.e1rm.rounded())) kg")
                    LabeledContent("Tyngste sett", value: "\(Format.kg(tyngst.tyngst)) kg")
                    LabeledContent("Mest volum på én økt", value: Format.tonn(g.map(\.volum).max() ?? 0))
                    LabeledContent("Ganger", value: "\(g.count)")
                }
            }
            Section("Hver gang") {
                ForEach(g.reversed()) { p in
                    if let o = lager.okter.first(where: { $0.id == p.id }) {
                        NavigationLink { OktDetalj(okt: o) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.dato.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()))
                                Text(p.sett.map { "\(Format.kg($0.kg)) × \($0.reps)" }.joined(separator: ", "))
                                    .font(.caption).foregroundStyle(Farge.dempet).monospacedDigit()
                            }
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Farge.bakgrunn)
        .navigationTitle(navn)
    }

    private func verdi(_ p: Gang) -> Double {
        switch maal {
        case "Tyngste": return p.tyngst
        case "Volum": return p.volum
        default: return p.e1rm.rounded()
        }
    }
}
