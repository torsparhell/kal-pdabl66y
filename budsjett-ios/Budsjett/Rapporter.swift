import SwiftUI
import Charts

// Tor sa ja 20.12.2026:
// To rapporter som i YNAB, delt mellom iPhone og Mac (fila er med i begge prosjektene):
// «Inntekt mot utgift» (søyler per måned og hva som ble til overs) og «Alder på pengene» (hvor gamle kronene
// var da de ble brukt, måned for måned). Forbruk per kategori over tid finnes fra før i «Over tid» i Plan.

struct PengealderHistorikk: Decodable {
    struct Punkt: Decodable, Hashable { var maned: String; var dager: Int }
    var alder: [Punkt]
}

/// Inntekt og utgift per måned, med «til overs» under grafen
struct InntektMotUtgiftView: View {
    @EnvironmentObject var store: Store
    @State private var data: Historikk?
    @State private var feil = false

    struct Mnd: Identifiable { let maned: Date; let inn: Double; let ut: Double; var id: Date { maned } }

    private var maneder: [Mnd] {
        guard let d = data else { return [] }
        let inn = Dictionary(grouping: d.inntekt, by: \.maned).mapValues { $0.reduce(0) { $0 + $1.sum } }
        let ut = Dictionary(grouping: d.utgifter, by: \.maned).mapValues { $0.reduce(0) { $0 + $1.sum } }
        return d.maneder.compactMap { m in
            Fmt.dag(m).map { Mnd(maned: $0, inn: inn[m] ?? 0, ut: ut[m] ?? 0) }
        }
    }
    private var tomt: Bool { data.map { $0.inntekt.isEmpty && $0.utgifter.isEmpty } ?? false }
    private var snittOver: Double {
        let hele = maneder.dropLast()   // inneværende måned er ikke ferdig
        guard !hele.isEmpty else { return 0 }
        return hele.reduce(0) { $0 + $1.inn - $1.ut } / Double(hele.count)
    }

    var body: some View {
        List {
            Section {
                if data == nil {
                    lasteRad
                } else if tomt {
                    IngenTall()
                } else {
                    Chart {
                        ForEach(maneder) { m in
                            BarMark(x: .value("Måned", m.maned, unit: .month), y: .value("Beløp", m.inn))
                                .foregroundStyle(by: .value("Type", "Inntekt"))
                                .position(by: .value("Type", "Inntekt"))
                            BarMark(x: .value("Måned", m.maned, unit: .month), y: .value("Beløp", m.ut))
                                .foregroundStyle(by: .value("Type", "Utgift"))
                                .position(by: .value("Type", "Utgift"))
                        }
                    }
                    .chartForegroundStyleScale(["Inntekt": Color.green, "Utgift": Color.blue])
                    .chartYAxis { AxisMarks { v in AxisGridLine(); AxisValueLabel { Text(Fmt.kolonne(v.as(Double.self) ?? 0)) } } }
                    .frame(height: 220)
                    LabeledContent("Til overs i snitt per måned") {
                        Text(Fmt.belop(snittOver)).monospacedDigit().fontWeight(.semibold)
                            .foregroundStyle(snittOver < 0 ? Color.orange : Color.green)
                    }
                }
            } footer: {
                Text("Inntekt er lønn og annen inntekt på budsjettkontoene. Utgift er alt som er ført på kategorier, uten overføringer.")
            }
            if !tomt {
                Section("Måned for måned") {
                    ForEach(maneder.reversed()) { m in
                        HStack {
                            Text(Fmt.manedNavn(m.maned))
                            Spacer()
                            Text(Fmt.belop(m.inn - m.ut)).monospacedDigit()
                                .foregroundStyle(m.inn - m.ut < 0 ? Color.orange : Color.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Inntekt mot utgift")
        .refreshable { await last() }
        .task { await last() }
    }

    private var lasteRad: some View {
        Group {
            if feil {
                IkkeHentet { Task { await last() } }
            } else { ProgressView() }
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }

    private func last() async {
        do { data = try await API.shared.hent(Historikk.self, "historikk", ["maneder": 18]); feil = false }
        catch { feil = true; store.vis(error) }
    }
}

/// Alder på pengene over tid: høyere er bedre (YNAB-målet er 30 dager eller mer)
struct PengealderView: View {
    @EnvironmentObject var store: Store
    @State private var data: [PengealderHistorikk.Punkt]?
    @State private var feil = false

    struct P: Identifiable { let maned: Date; let dager: Int; var id: Date { maned } }
    private var punkter: [P] { (data ?? []).compactMap { p in Fmt.dag(p.maned).map { P(maned: $0, dager: p.dager) } } }

    var body: some View {
        List {
            Section {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(store.oversikt?.pengealder ?? 0)")
                        .font(.largeTitle.bold()).monospacedDigit()
                    Text("dager nå").foregroundStyle(.secondary)
                }
                if data == nil {
                    Group {
                        if feil {
                            IkkeHentet { Task { await last() } }
                        } else { ProgressView() }
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    Chart {
                        ForEach(punkter) { p in
                            LineMark(x: .value("Måned", p.maned, unit: .month), y: .value("Dager", p.dager))
                                .interpolationMethod(.monotone)
                            PointMark(x: .value("Måned", p.maned, unit: .month), y: .value("Dager", p.dager))
                        }
                        RuleMark(y: .value("Mål", 30))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .leading) { Text("30 dager").font(.caption2).foregroundStyle(.secondary) }
                    }
                    .frame(height: 220)
                }
            } footer: {
                Text("Hvor mange dager det i snitt gikk fra en krone kom inn til den ble brukt. Over 30 dager betyr at du lever på forrige måneds lønn.")
            }
        }
        .navigationTitle("Alder på pengene")
        .refreshable { await last() }
        .task { await last() }
    }

    private func last() async {
        do { data = try await API.shared.hent(PengealderHistorikk.self, "pengealder_historikk", ["maneder": 18]).alder; feil = false }
        catch { feil = true; store.vis(error) }
    }
}

// MARK: - Fargene og forklaringen i «Over tid» (iPhone og Mac)

/// Egne farger og egen forklaring under grafen: systemets forklaring tok plassen fra selve grafen, og navn stakk ut
enum OverTidFarger {
    private static let alle: [Color] = [.blue, .orange, .green, .purple, .teal, .brown]
    static func farger(_ serier: [String]) -> [Color] {
        serier.enumerated().map { $0.element == OverTid.resten ? .gray : alle[$0.offset % alle.count] }
    }
}

struct OverTidForklaring: View {
    let serier: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), alignment: .topLeading)], alignment: .leading, spacing: 4) {
            ForEach(Array(zip(serier, OverTidFarger.farger(serier))), id: \.0) { navn, farge in
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Circle().fill(farge).frame(width: 8, height: 8)
                    Text(navn).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
