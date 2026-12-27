import Charts
import Felles
import SwiftUI
import WebKit

/// Flisene Jobb, Sparemål, Formue og Budsjett (Tor godkjente skissen 27.12.2026).
/// Pengene tegnes bare når en Apple-enhet er helt nær, også under redigering.

// MARK: Budsjettdata (bare i minnet)

@MainActor
final class VeggBudsjett: ObservableObject {
    static let shared = VeggBudsjett()
    nonisolated static let standard = ["Dagligvarer", "Diverse", "Strøm"]

    struct Kategori: Decodable, Identifiable {
        let id: String; let navn: String; let spesial: String?; let kort_konto_id: String?
        let aktivitet: Double; let tilgjengelig: Double
    }
    private struct Gruppe: Decodable { let kategorier: [Kategori]? }
    private struct Oversikt: Decodable { let grupper: [Gruppe] }
    struct Netto: Decodable, Identifiable {
        let maned: String; let sum: Double
        var id: String { maned }
        var dag: Date { Dato.fraDag(String(maned.prefix(10))) ?? Date() }
    }
    private struct Historikk: Decodable { let nettoformue: [Netto] }

    @Published private(set) var kategorier: [Kategori] = []
    @Published private(set) var formue: [Netto] = []
    @Published private(set) var feil: String?
    private var hentet = Date.distantPast

    func hent(tving: Bool = false) async {
        guard tving || Date().timeIntervalSince(hentet) > 90 else { return }
        hentet = Date()
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-01"; f.locale = Locale(identifier: "en_US_POSIX")
        do {
            let o = try JSONDecoder().decode(Oversikt.self, from: await API.shared.budsjett("oversikt", ["maned": f.string(from: Date())]))
            kategorier = o.grupper.flatMap { $0.kategorier ?? [] }.filter { $0.spesial == nil && $0.kort_konto_id == nil }
            formue = try JSONDecoder().decode(Historikk.self, from: await API.shared.budsjett("historikk", ["maneder": 24])).nettoformue
            feil = nil
        } catch {
            hentet = .distantPast
            if erAvbrutt(error) { return }
            let tekst = "\(hjemFeiltekst(error)) (\(hjemFeilkode(error)))"
            feil = tekst
            Feillogg.logg("vegg.budsjett", "Budsjett: \(tekst)", feil: error)
        }
    }
}

/// Viser innholdet bare når Tor er nær, og henter tallene da
private struct BareNær<Innhold: View>: View {
    @ViewBuilder var innhold: Innhold
    @ObservedObject private var nærhet = Naerhet.shared

    var body: some View {
        if nærhet.nær {
            VStack(alignment: .leading, spacing: 10) { innhold }
        } else {
            Button { nærhet.medFinger() } label: { Label("Vises når du er nær, eller trykk for finger", systemImage: "touchid").font(.title3).foregroundStyle(.secondary)
                .contentShape(.rect) }
                .buttonStyle(.plain)
        }
    }
}

private struct BudsjettFeil: View {
    @ObservedObject private var data = VeggBudsjett.shared
    var body: some View {
        if let f = data.feil {
            Text("Budsjett: \(f)").font(.callout).foregroundStyle(.orange)
            Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await data.hent(tving: true) } }
                .buttonStyle(.bordered)
        }
    }
}

// MARK: Budsjett mot poster

struct VeggBudsjettInnhold: View {
    let flis: VeggFlis
    @ObservedObject private var data = VeggBudsjett.shared
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBredde) private var bredde

    var body: some View {
        BareNær {
            let valgt = flis.poster ?? VeggBudsjett.standard
            let alle = data.kategorier.filter { valgt.contains($0.navn) }
                .sorted { (valgt.firstIndex(of: $0.navn) ?? 0) < (valgt.firstIndex(of: $1.navn) ?? 0) }
            // Brede fliser får to spalter
            let spalter = bredde > 1 ? 2 : 1
            let plass = (høyde >= 4 ? 10 : (høyde == 3 ? 7 : (høyde == 2 ? 3 : 1))) * spalter
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .top), count: spalter), spacing: 12) {
                ForEach(alle.prefix(plass)) { rad($0) }
            }
            if alle.count > plass { Text("og \(alle.count - plass) til").font(.callout).foregroundStyle(.secondary) }
            BudsjettFeil()
        }
        .task { while !Task.isCancelled { if Naerhet.shared.nær { await data.hent() }; try? await Task.sleep(for: .seconds(5)) } }
    }

    private func rad(_ k: VeggBudsjett.Kategori) -> some View {
        let brukt = max(0, -k.aktivitet)
        let budsjett = max(0, k.tilgjengelig - k.aktivitet)
        let over = k.tilgjengelig < -0.5
        let andel = budsjett > 0 ? min(1, brukt / budsjett) : (brukt > 0 ? 1 : 0)
        let tekst: String = switch flis.visning ?? "igjen" {
        case "brukt": "\(Penger.kr(brukt)) av \(Penger.kr(budsjett))"
        case "prosent": budsjett > 0 ? "\(Int((brukt / budsjett * 100).rounded())) %" : Penger.kr(brukt)
        default: over ? "\(Penger.kr(-k.tilgjengelig)) over" : "\(Penger.kr(k.tilgjengelig)) igjen"
        }
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack { Text(k.navn).fixedSize(); Spacer(); Text(tekst).monospacedDigit().fixedSize() }
                VStack(alignment: .leading, spacing: 0) { Text(k.navn); Text(tekst).monospacedDigit() }
            }
            .font(.title3.weight(.medium))
            .foregroundStyle(over ? Color.orange : Color.primary)
            ProgressView(value: andel).tint(over ? .orange : .blue)
        }
    }
}

struct BudsjettValg: View {
    @Binding var poster: [String]
    @Binding var visning: String
    @ObservedObject private var data = VeggBudsjett.shared

    var body: some View {
        Section("Vis") {
            Picker("Vis", selection: $visning) {
                Text("Igjen").tag("igjen")
                Text("Brukt av budsjett").tag("brukt")
                Text("Prosent").tag("prosent")
            }
            .pickerStyle(.segmented)
        }
        Section("Poster") {
            if data.kategorier.isEmpty { Text("Hentes fra Budsjett").foregroundStyle(.secondary) }
            ForEach(data.kategorier) { k in
                Toggle(k.navn, isOn: Binding(
                    get: { poster.contains(k.navn) },
                    set: { på in
                        if på { poster.append(k.navn) } else { poster.removeAll { $0 == k.navn } }
                    }))
            }
        }
        .task { await data.hent() }
    }
}

// MARK: Formue

struct VeggFormueInnhold: View {
    let maneder: Int
    @ObservedObject private var data = VeggBudsjett.shared
    @Environment(\.flisHoyde) private var høyde

    var body: some View {
        BareNær {
            let punkter = Array(data.formue.suffix(maneder))
            if let siste = punkter.last, let første = punkter.first {
                Text(Penger.kr(siste.sum)).font(.title.weight(.bold)).monospacedDigit()
                if høyde > 1 {
                    Chart(punkter) { LineMark(x: .value("Måned", $0.dag), y: .value("Formue", $0.sum)) }
                        .chartYScale(domain: .automatic(includesZero: false))
                        .chartYAxis(.hidden)
                        .frame(maxHeight: .infinity)
                }
                let endring = siste.sum - første.sum
                Text("\(endring >= 0 ? "+" : "")\(Penger.kr(endring)) på \(punkter.count) mnd")
                    .font(.callout)
                    .foregroundStyle(endring >= 0 ? Color.secondary : Color.orange)
            }
            BudsjettFeil()
        }
        .task { while !Task.isCancelled { if Naerhet.shared.nær { await data.hent() }; try? await Task.sleep(for: .seconds(5)) } }
    }
}

// MARK: Sparemål (de samme som på Sparing-siden)

struct VeggSparemalInnhold: View {
    let flis: VeggFlis
    @ObservedObject private var data = MacData.shared
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBredde) private var bredde

    var body: some View {
        BareNær {
            let mål = data.sparemal.filter { !(flis.skjulte ?? []).contains($0.id) }
            let spalter = bredde > 1 ? 2 : 1
            let plass = (høyde >= 4 ? 10 : (høyde == 3 ? 7 : (høyde == 2 ? 3 : 1))) * spalter
            if mål.isEmpty { Text("Ingen sparemål.").font(.title3).foregroundStyle(.secondary) }
            if case .feil(let f) = data.sparing { Text(f).font(.callout).foregroundStyle(.orange) }
            if case .klar = data.sparing {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20, alignment: .top), count: spalter), spacing: 12) {
                    ForEach(mål.prefix(plass)) { rad($0) }
                }
            }
            if mål.count > plass { Text("og \(mål.count - plass) til").font(.callout).foregroundStyle(.secondary) }
        }
        .task {
            while !Task.isCancelled {
                await data.lastSparing(); await data.lastInnstillinger()
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    private func rad(_ m: Sparemal) -> some View {
        let nå = data.saldo(m.konto)
        let andel = m.belop > 0 ? max(0, nå / m.belop) : 0
        let tekst = flis.visning == "belop" ? "\(Penger.kort(nå)) av \(Penger.kort(m.belop))" : "\(Int((andel * 100).rounded())) %"
        let navn = m.navn.isEmpty ? "Mål" : m.navn
        return VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack { Text(navn).fixedSize(); Spacer(); Text(tekst).monospacedDigit().fixedSize() }
                VStack(alignment: .leading, spacing: 0) { Text(navn); Text(tekst).monospacedDigit() }
            }
            .font(.title3.weight(.medium))
            ProgressView(value: min(1, andel)).tint(.green)
        }
    }
}

struct SparemalValg: View {
    @Binding var skjulte: [String]
    @Binding var visning: String
    @ObservedObject private var data = MacData.shared

    var body: some View {
        Section("Vis") {
            Picker("Vis", selection: $visning) {
                Text("Prosent").tag("prosent")
                Text("Beløp").tag("belop")
            }
            .pickerStyle(.segmented)
        }
        Section("Sparemål") {
            ForEach(data.sparemal) { m in
                Toggle(m.navn.isEmpty ? "Mål" : m.navn, isOn: Binding(
                    get: { !skjulte.contains(m.id) },
                    set: { på in
                        if på { skjulte.removeAll { $0 == m.id } } else { skjulte.append(m.id) }
                    }))
            }
        }
    }
}

// MARK: Jobb (Dagsverk og TPO fra Jobb-appen gjennom iCloud-nøkkelringen, ellers jobbkalenderen)

struct VeggJobbInnhold: View {
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBredde) private var bredde

    var body: some View {
        TimelineView(.everyMinute) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                // Nøkkelringen leses hvert minutt; iCloud henter endringene av seg selv
                if let d = JobbDeling.les(), let v = d.vakter.first(where: { $0.slutt > ctx.date }) {
                    fraJobb(v, d, ctx.date)
                } else if let e = neste(ctx.date) {
                    vakt(e, ctx.date)
                } else {
                    Text("Fant ingen vakt i jobbkalenderen.").font(.title3).foregroundStyle(.secondary)
                }
                if let f = vegg.feil ?? lager.error { Text(f).font(.callout).foregroundStyle(.orange) }
            }
        }
    }

    /// Den pågående eller neste vakta i Tors egen jobbkalender
    private func neste(_ nå: Date) -> CalEvent? {
        for i in 0..<31 {
            guard let dag = Calendar.current.date(byAdding: .day, value: i, to: nå) else { continue }
            let treff = lager.events(on: dag).filter { e in
                guard let k = lager.calendar(e.calendarKey) else { return false }
                return k.eier == true && JobbNotat.erJobb(k.name) && !e.allDay && e.end > nå
            }.min { $0.start < $1.start }
            if let treff { return treff }
        }
        return nil
    }

    private func når(_ start: Date, _ nå: Date) -> String {
        let kal = Calendar.current
        let dager = kal.dateComponents([.day], from: kal.startOfDay(for: nå), to: kal.startOfDay(for: start)).day ?? 0
        let ukedag = start.formatted(.dateTime.weekday(.wide).locale(Dato.norsk))
        switch dager {
        case ..<1: return start <= nå ? "Nå" : "I dag"
        case 1: return "I morgen"
        case 2...7: return "Neste \(ukedag)"
        default: return start.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Dato.norsk))
        }
    }

    @ViewBuilder private func vakt(_ e: CalEvent, _ nå: Date) -> some View {
        let (egne, jobb) = JobbNotat.del(e.notes ?? "")
        // Uten «Fra Jobb»-delen (Almanakk har ikke skrevet den ennå) vises strekning og tog fra notatet
        let linjer = (jobb.isEmpty ? JobbNotat.egneLinjer(egne).filter(JobbNotat.erStrekningEllerTog) : jobb)
            .filter { !$0.isEmpty && !$0.hasPrefix("TPO-") && !$0.hasPrefix("⚠️") }
        let maks = høyde >= 4 ? 18 : (høyde == 3 ? 12 : (høyde == 2 ? 6 : 0))
        let tid = e.start.formatted(date: .omitted, time: .shortened)
        Text("\(når(e.start, nå)) \(tid)").font(.title.weight(.bold)).monospacedDigit()
        Text("\(e.title) · \(e.start.formatted(.dateTime.day().month(.abbreviated).locale(Dato.norsk))) · ferdig \(e.end.formatted(date: .omitted, time: .shortened))")
            .font(.title3).foregroundStyle(.secondary)
        if (e.notes ?? "").contains("ENDRET I TPO") {
            Label("Endret i TPO", systemImage: "exclamationmark.triangle.fill").font(.title3.weight(.semibold)).foregroundStyle(.orange)
        }
        ForEach(Array(linjer.prefix(maks).enumerated()), id: \.offset) { _, l in
            Text(l).font(.title3)
        }
        if maks > 0, linjer.count > maks { Text("og \(linjer.count - maks) til").font(.callout).foregroundStyle(.secondary) }
    }

    /// Vakta slik Jobb har den: hele Dagsverk-skjermen på store fliser, ellers oppgavene fra TPO
    @ViewBuilder private func fraJobb(_ v: JobbDeling.Vakt, _ d: JobbDeling, _ nå: Date) -> some View {
        let tid = v.start.formatted(date: .omitted, time: .shortened)
        Text("\(når(v.start, nå)) \(tid)").font(.title.weight(.bold)).monospacedDigit()
        Text("Dagsverk \(v.nummer) · \(v.fra)–\(v.til) · ferdig \(v.slutt.formatted(date: .omitted, time: .shortened))")
            .font(.title3).foregroundStyle(.secondary)
        if let html = d.skjermer[v.dato], høyde >= 3, bredde >= 2 {
            DagsverkSkjerm(html: html)
        } else {
            let maks = høyde >= 4 ? 12 : (høyde == 3 ? 8 : (høyde == 2 ? 4 : 0))
            ForEach(Array(v.oppgaver.prefix(maks).enumerated()), id: \.offset) { _, o in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if !o.tid.isEmpty { Text(o.tid).font(.headline).monospacedDigit() }
                    Text([o.strekning, o.tekst].filter { !$0.isEmpty }.joined(separator: " · ")).font(.title3)
                }
            }
            if maks > 0, v.oppgaver.count > maks { Text("og \(v.oppgaver.count - maks) til").font(.callout).foregroundStyle(.secondary) }
        }
        if let h = d.hentet {
            Text("Fra Jobb \(h.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Dato.norsk)))")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// Dagsverk-skjermen fra Jobb (ferdig HTML). Ingen skript kjøres og ingen lenker åpnes.
struct DagsverkSkjerm: UIViewRepresentable {
    let html: String

    func makeCoordinator() -> Sist { Sist() }
    final class Sist { var html = "" }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        cfg.dataDetectorTypes = []
        let v = WKWebView(frame: .zero, configuration: cfg)
        v.isOpaque = false
        v.backgroundColor = .clear
        v.scrollView.backgroundColor = .clear
        return v
    }

    func updateUIView(_ v: WKWebView, context: Context) {
        guard context.coordinator.html != html else { return }
        context.coordinator.html = html
        v.loadHTMLString("""
            <!doctype html><html lang="nb"><head><meta charset="utf-8">
            <meta name="viewport" content="width=device-width,initial-scale=1">
            <style>a,button{pointer-events:none}</style></head><body style="margin:0">\(html)</body></html>
            """, baseURL: nil)
    }
}
