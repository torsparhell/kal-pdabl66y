import Charts
import SwiftUI

/// Uka (den første skissen 22.12.2026, skjerm 4): sju dager, dagene med trening i gult, protein på treningsdager og vekta.
struct Uka: View {
    @EnvironmentObject var lager: Lager
    @EnvironmentObject var helse: Helse
    @Environment(\.dynamicTypeSize) private var skrift
    @State private var sti: [Date] = Skjermbilde.er("uka-dag") ? [Calendar.current.startOfDay(for: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)] : []
    private static let kort = Date.FormatStyle(locale: Locale(identifier: "nb_NO")).weekday(.abbreviated)

    private var dager: [Date] {
        let iDag = Calendar.current.startOfDay(for: Date())
        return (0..<7).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: iDag) }
    }

    var body: some View {
        NavigationStack(path: $sti) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    let d = dager
                    let ferdigeDager = Array(d.dropLast())
                    FeilBanner()
                    if let s = Regler.snitt(lager.maltider, .kcal, dager: ferdigeDager) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(Regler.tall(s, .kcal)).font(.system(.largeTitle, design: .rounded).weight(.heavy))
                            Text("kcal per dag, snitt").foregroundStyle(Farge.dempet)
                        }
                    }
                    if d.allSatisfy({ Regler.paaDag(lager.maltider, $0).isEmpty }) {
                        ContentUnavailableView("Ingen mat logget", systemImage: "chart.bar", description: Text("Grafen kommer når du har logget noe."))
                    } else {
                        soyler(d)
                        HStack(spacing: 7) { Circle().fill(Farge.gul).frame(width: 9, height: 9); Text("Dager du trente i Løft") }.font(.caption).foregroundStyle(Farge.dempet)
                    }
                    funn(ferdigeDager)
                    dagliste
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .testbunn()
            .background(Farge.bakgrunn)
            .navigationTitle("Uka")
            .refreshable { await lager.hent(); await helse.hentVekt() }
            .task { await helse.hentVekt() }
            .navigationDestination(for: Date.self) { DagSide(dag: $0) }
        }
    }

    private func trente(_ d: Date) -> Bool { lager.okter.contains { Calendar.current.isDate($0, inSameDayAs: d) } }

    private func soyler(_ d: [Date]) -> some View {
        Chart(d, id: \.self) { dag in
            BarMark(x: .value("Dag", dag.formatted(Self.kort)), y: .value("kcal", Regler.sum(Regler.paaDag(lager.maltider, dag), .kcal)), width: .ratio(0.7))
                .foregroundStyle(trente(dag) ? Farge.gul : Farge.rolig)
                .cornerRadius(6)
                .opacity(Calendar.current.isDateInToday(dag) ? 0.6 : 1)
                .accessibilityLabel(dag.formatted(.dateTime.weekday(.wide)) + (trente(dag) ? ", trening" : ""))
        }
        .chartYAxis { AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { AxisGridLine().foregroundStyle(Farge.spor); AxisValueLabel().foregroundStyle(Farge.dempet) } }
        // Stor skrift: to bokstaver per dag, så navnene ikke går i hverandre
        .chartXAxis { AxisMarks { v in AxisValueLabel { if let d = v.as(String.self) { Text(skrift.isAccessibilitySize ? String(d.prefix(2)) : d).foregroundStyle(Farge.dempet) } } } }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(height: 170)
    }

    @ViewBuilder private func funn(_ d: [Date]) -> some View {
        let med = Regler.snitt(lager.maltider, .protein, dager: d.filter(trente)), uten = Regler.snitt(lager.maltider, .protein, dager: d.filter { !trente($0) })
        if med != nil || helse.vekt != nil {
            Kort {
                VStack(alignment: .leading, spacing: 0) {
                    if let med {
                        rad("dumbbell", "\(Regler.tall(med, .protein)) g protein på treningsdager", uten.map { "\(Regler.tall($0, .protein)) g ellers" })
                    }
                    if med != nil, helse.vekt != nil { Strek().padding(.vertical, 9) }
                    if let v = helse.vekt {
                        rad("scalemass", "\(v.naa.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "nb_NO")))) kg", v.for30.map { "\($0.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "nb_NO")))) kg for 30 dager siden, fra Helse" } ?? "Fra Helse")
                    }
                }
            }
        }
        let n = d.reduce(0) { $0 + Regler.paaDag(lager.maltider, $1).count }
        if dager.contains(where: { !Regler.paaDag(lager.maltider, $0).isEmpty }) { Text(n == 0 ? "Tallene kommer når du har logget en hel dag." : "Bygger på \(n) måltider du har logget.").font(.caption).foregroundStyle(Farge.dempet) }
    }

    private func rad(_ symbol: String, _ tekst: String, _ under: String?) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Farge.gul).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(tekst)
                if let under { Text(under).font(.caption).foregroundStyle(Farge.dempet) }
            }
        }
    }

    /// Alle dagene med noe logget, så en glemt middag i går kan legges inn og rettes.
    private var dagliste: some View {
        let k = Calendar.current
        let iDag = k.startOfDay(for: Date())
        let alle = Set(lager.maltider.map { k.startOfDay(for: $0.tid) }).union(dager).filter { $0 < iDag }.sorted(by: >)
        return Kort {
            LazyVStack(spacing: 0) {
                ForEach(alle, id: \.self) { d in
                    NavigationLink(value: d) {
                        HStack {
                            Text(d.formatted(Date.FormatStyle(locale: Locale(identifier: "nb_NO")).weekday(.wide).day().month(.wide)))
                            Spacer()
                            let s = Regler.sum(Regler.paaDag(lager.maltider, d), .kcal)
                            Text(s > 0 ? "\(Regler.tall(s, .kcal)) kcal" : "Legg inn").monospacedDigit().foregroundStyle(Farge.dempet)
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Farge.dempet)
                        }
                        .padding(.vertical, 10).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if d != alle.last { Strek() }
                }
            }
        }
    }
}

/// En tidligere dag: samme tall, samme fire valg og samme liste som I dag.
struct DagSide: View {
    @EnvironmentObject var lager: Lager
    var dag: Date
    @State private var ark: Ark?
    @State private var kamera = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                FeilBanner()
                Dagstall(dag: dag)
                LoggValg(ark: $ark, kamera: $kamera, dag: dag)
                Maltidsliste(dag: dag, ark: $ark)
            }
            .padding(.horizontal, 16).padding(.bottom, 24)
        }
        .background(Farge.bakgrunn)
        .navigationTitle(dag.formatted(Date.FormatStyle(locale: Locale(identifier: "nb_NO")).weekday(.wide).day().month(.wide)))
        .navigationBarTitleDisplayMode(.inline)
        .loggArk($ark, kamera: $kamera, dag: dag)
    }
}
