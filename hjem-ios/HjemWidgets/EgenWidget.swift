import AppIntents
import SwiftUI
import WidgetKit

// Dine egne fliser som widget (Tor 28.12.2026). Tegner den samme beskrivelsen som veggen (Delt/EgenFlis.swift), så en ny
// widget lages på veggen, ikke i et nytt bygg. Appen legger inn det som trengs; dager og klokkeslett regnes ut her.

struct EgenValg: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Flis"
    static let defaultQuery = EgenSok()
    let id: String
    let navn: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(navn)") }
}
struct EgenSok: EntityQuery {
    func entities(for ider: [String]) async throws -> [EgenValg] { EgneFliser.les().filter { ider.contains($0.id) }.map { EgenValg(id: $0.id, navn: $0.navn) } }
    func suggestedEntities() async throws -> [EgenValg] { EgneFliser.les().map { EgenValg(id: $0.id, navn: $0.navn) } }
    func defaultResult() async -> EgenValg? { EgneFliser.les().first.map { EgenValg(id: $0.id, navn: $0.navn) } }
}
struct EgenOppsett: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Velg flis"
    @Parameter(title: "Flis") var flis: EgenValg?
}

/// Knappen som teller, rett i widgeten. Sendes av appen neste gang den er framme.
struct EgenTell: AppIntent {
    static let title: LocalizedStringResource = "Tell"
    static let isDiscoverable = false
    @Parameter(title: "Flis") var flis: String
    @Parameter(title: "Teller") var teller: String
    @Parameter(title: "Antall") var antall: Double
    init() {}
    init(flis: String, teller: String, antall: Double) { self.flis = flis; self.teller = teller; self.antall = antall }
    func perform() async throws -> some IntentResult {
        EgneFliser.trykk(flis, .init(id: UUID().uuidString.lowercased(), t: teller, n: antall, tid: (Date().timeIntervalSince1970 * 1000).rounded()))
        return .result()
    }
}

struct EgenEntry: TimelineEntry { let date: Date; let flis: EgenFlisData? }

struct EgenProvider: AppIntentTimelineProvider {
    private func hent(_ o: EgenOppsett) -> EgenFlisData? {
        let alle = EgneFliser.les()
        guard let valgt = o.flis else { return alle.first }
        return alle.first { $0.id == valgt.id }
    }
    func placeholder(in context: Context) -> EgenEntry { EgenEntry(date: .now, flis: nil) }
    func snapshot(for o: EgenOppsett, in context: Context) async -> EgenEntry { EgenEntry(date: .now, flis: hent(o)) }
    func timeline(for o: EgenOppsett, in context: Context) async -> Timeline<EgenEntry> {
        // Ett bilde for hver time, så dager, klokkeslett og regler stemmer også når appen ikke er åpnet
        let f = hent(o), nå = Date.now
        let time = Calendar.current.dateInterval(of: .hour, for: nå)?.end ?? nå.addingTimeInterval(3600)
        let tider = [nå] + (0..<24).map { time.addingTimeInterval(Double($0) * 3600) }
        return Timeline(entries: tider.map { EgenEntry(date: $0, flis: f) }, policy: .atEnd)
    }
}

struct EgenWidgetView: View {
    @Environment(\.widgetFamily) private var familie
    let entry: EgenEntry

    var body: some View {
        if let d = entry.flis, let f = EgenFlis(d, nå: entry.date) {
            let u = f.utseende
            innhold(f, d.id, EgenFlis.symboler[u.symbol] ?? "star.fill")
                .opacity(f.vises ? 1 : 0.45)
                .containerBackground(for: .widget) { Color(hexWidget: EgenFlis.farger[u.farge] ?? "#3A3A3C") }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "square.grid.2x2").font(.title2)
                Text(entry.flis == nil ? "Lag en egen flis på veggen i Hjemme" : "Oppdater appen for å se flisa").font(.footnote).multilineTextAlignment(.center)
            }
            .containerBackground(.fill.tertiary, for: .widget)
        }
    }

    @ViewBuilder private func innhold(_ f: EgenFlis, _ id: String, _ symbol: String) -> some View {
        switch familie {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: symbol)
                    if let k = f.kort { Text(k).font(.headline).minimumScaleFactor(0.5) }
                }
            }
        case .accessoryInline: Label([f.navn, f.kort].compactMap { $0 }.joined(separator: " "), systemImage: symbol)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Label(f.navn, systemImage: symbol).font(.caption.weight(.semibold))
                if let forst = f.deler(.liten).vis.first { DelView(del: forst, liten: true, rader: 2) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        default: flate(f, id, symbol)
        }
    }

    private func flate(_ f: EgenFlis, _ id: String, _ symbol: String) -> some View {
        let størrelse: EgenFlis.Størrelse = familie == .systemSmall ? .liten : familie == .systemMedium ? .middels : .stor
        let d = f.deler(størrelse), rader = størrelse == .stor ? 5 : 3
        return VStack(alignment: .leading, spacing: 8) {
            Label(f.navn, systemImage: symbol).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if d.vis.isEmpty { Image(systemName: symbol).font(.largeTitle).imageScale(.large).frame(maxWidth: .infinity) }
            if størrelse == .middels, d.vis.count > 1 {
                HStack(alignment: .top, spacing: 18) {
                    ForEach(d.vis.indices, id: \.self) { i in DelView(del: d.vis[i], liten: i > 0, rader: rader).frame(maxWidth: .infinity, alignment: .leading) }
                }
            } else {
                ForEach(d.vis.indices, id: \.self) { i in DelView(del: d.vis[i], liten: i > 0, rader: rader) }
            }
            Spacer(minLength: 0)
            if !d.knapper.isEmpty { HStack(spacing: 8) { ForEach(d.knapper.indices, id: \.self) { i in knapp(d.knapper[i], id) } } }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func knapp(_ d: EgenFlis.Del, _ id: String) -> some View {
        if case .knapp(let tekst, let symbol, let teller, let antall, let app) = d {
            let etikett = Label(tekst, systemImage: symbol ?? "plus").font(.subheadline.weight(.semibold)).padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 34).background(.white.opacity(0.22), in: .capsule)
            if let teller { Button(intent: EgenTell(flis: id, teller: teller, antall: antall)) { etikett }.buttonStyle(.plain) }
            else if let app, let url = URL(string: app + "://") { Link(destination: url) { etikett } }
            else { etikett }   // et trykk på widgeten åpner Hjemme
        }
    }
}

private struct DelView: View {
    let del: EgenFlis.Del
    let liten: Bool
    let rader: Int

    var body: some View {
        switch del {
        case .tall(let stor, let enhet, let under):
            VStack(alignment: .leading, spacing: 0) {
                if !stor.isEmpty {
                    Text(stor).font(liten ? .title2.weight(.bold) : .largeTitle.weight(.heavy)).monospacedDigit()
                        .minimumScaleFactor(0.4).lineLimit(1)   // kutt-ok: tallet krymper, det kuttes ikke
                }
                if !enhet.isEmpty { Text(enhet).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true) }
                if let under { Text(under).font(.caption).opacity(0.85).fixedSize(horizontal: false, vertical: true) }
            }
        case .tekst(let t, let stor): Text(t).font(stor ? .title2.weight(.bold) : .subheadline).fixedSize(horizontal: false, vertical: true)
        case .symbol(let s): Image(systemName: s).font(liten ? .title : .largeTitle).imageScale(.large)
        case .ring(let andel, let t, let enhet, let stolpe): ring(andel, t, enhet, stolpe || liten)
        case .liste(let l, let tom):
            if l.isEmpty { Text(tom).font(.subheadline) } else {
                // Så mange hele rader som får plass. Aldri «og N til».
                ViewThatFits(in: .vertical) { ForEach(Array((1...min(rader, l.count)).reversed()), id: \.self) { n in liste(Array(l.prefix(n))) } }
            }
        case .knapp: EmptyView()
        }
    }

    @ViewBuilder private func ring(_ andel: Double, _ t: String, _ enhet: String, _ stolpe: Bool) -> some View {
        if stolpe {
            VStack(alignment: .leading, spacing: 4) {
                Text([t, enhet].filter { !$0.isEmpty }.joined(separator: " ")).font(.headline)
                ProgressView(value: andel).tint(.white)
            }
        } else {
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(.white.opacity(0.25), lineWidth: 8)
                    Circle().trim(from: 0, to: andel).stroke(.white, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading) { Text(t).font(.headline); if !enhet.isEmpty { Text(enhet).font(.caption) } }
            }
        }
    }

    private func liste(_ l: [(String, String)]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(l.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 0) {
                    Text(l[i].0).font(.subheadline.weight(.semibold))
                    if !l[i].1.isEmpty { Text(l[i].1).font(.caption).opacity(0.85) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private extension Color {
    init(hexWidget h: String) {
        let n = UInt32(h.dropFirst(), radix: 16) ?? 0x3A3A3C
        self.init(red: Double(n >> 16 & 255) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
    }
}

struct EgenWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "HjemEgen", intent: EgenOppsett.self, provider: EgenProvider()) { EgenWidgetView(entry: $0) }
            .configurationDisplayName("Din egen flis")
            .description("En av flisene du har laget på veggen.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
