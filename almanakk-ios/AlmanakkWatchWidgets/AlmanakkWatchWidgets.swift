import SwiftUI
import WidgetKit

/// Smart Stack på Apple Watch: bare neste hendelse (Tor 5.12.2026).
/// Leser det iPhonen sist sendte til klokka, i kalendersettet som er valgt i klokke-appen.
@main
struct AlmanakkWatchWidgets: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AlmanakkKlokkeNeste", provider: NesteProvider()) { entry in
            NesteVisning(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Neste hendelse")
        .description("Neste avtale i Almanakk.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct NesteEntry: TimelineEntry {
    let date: Date
    let neste: WidgetSnapshot.Event?
    let hex: String
    let harData: Bool
    let relevance: TimelineEntryRelevance?
}

struct NesteProvider: TimelineProvider {
    func placeholder(in context: Context) -> NesteEntry {
        let nå = Date()
        let eksempel = WidgetSnapshot.Event(id: "x", calendarKey: "", title: "Styremøte",
                                            start: nå.addingTimeInterval(3600), end: nå.addingTimeInterval(7200),
                                            allDay: false, location: "Oslo", birthday: false)
        return NesteEntry(date: nå, neste: eksempel, hex: "#2173F2", harData: true, relevance: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NesteEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : entry(at: Date()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NesteEntry>) -> Void) {
        let nå = Date()
        // Nye oppføringer når en hendelse starter eller slutter, og en time før start (Smart Stack løfter den da)
        var punkter: [Date] = [nå]
        // Lastes én gang for hele tidslinjen, ikke per oppføring (gjennomgang 21.12.2026)
        let snap = WidgetSnapshot.load()
        if let snap {
            let grense = nå.addingTimeInterval(24 * 3600)
            for e in snap.events where !e.allDay {
                for t in [e.start.addingTimeInterval(-3600), e.start, e.end] where t > nå && t < grense {
                    punkter.append(t)
                }
            }
        }
        let tider = Array(Set(punkter)).sorted().prefix(30)
        // Valgt sett leses fra nøkkelringen én gang for hele tidslinjen, ikke for hver av opptil 30 oppføringer (ytelse 22.12.2026)
        let sett = KlokkeValg.hent()
        let entries = tider.map { entry(at: $0, snap: .some(snap), sett: .some(sett)) }
        let neste = KlokkeFormat.cal.date(byAdding: .hour, value: 6, to: nå) ?? nå
        completion(Timeline(entries: entries, policy: .after(tider.count > 1 ? (tider.last ?? neste) : neste)))
    }

    private func entry(at nå: Date, snap lastet: WidgetSnapshot?? = nil, sett valgt: String?? = nil) -> NesteEntry {
        guard let snap = lastet ?? WidgetSnapshot.load() else {
            return NesteEntry(date: nå, neste: nil, hex: "#2173F2", harData: false, relevance: nil)
        }
        let neste = snap.nesteHendelse(sett: valgt ?? KlokkeValg.hent(), etter: nå)
        return NesteEntry(date: nå, neste: neste, hex: neste.map { snap.hex(for: $0.calendarKey) } ?? "#2173F2",
                          harData: true, relevance: relevans(neste, nå: nå))
    }

    /// Høyest i Smart Stack fra en time før og mens hendelsen pågår
    private func relevans(_ e: WidgetSnapshot.Event?, nå: Date) -> TimelineEntryRelevance? {
        guard let e else { return TimelineEntryRelevance(score: 0) }
        let tilStart = e.start.timeIntervalSince(nå)
        if tilStart <= 3600 {
            return TimelineEntryRelevance(score: 100, duration: max(60, e.end.timeIntervalSince(nå)))
        }
        return TimelineEntryRelevance(score: 10)
    }
}

struct NesteVisning: View {
    let entry: NesteEntry

    var body: some View {
        if let e = entry.neste {
            HStack(spacing: 6) {
                Capsule()
                    .fill(Color(widgetHex: entry.hex))
                    .frame(width: 4)
                    .widgetAccentable()
                VStack(alignment: .leading, spacing: 1) {
                    Text(KlokkeFormat.når(e, nå: entry.date))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KlokkeTema.lysTekst(entry.hex))
                        .widgetAccentable()
                        .utenEllipse()
                    Text(e.title)
                        .font(.headline)
                        .utenEllipse()
                    if let sted = e.location, !sted.isEmpty {
                        Text(sted).font(.footnote).foregroundStyle(.secondary).utenEllipse()
                    } else {
                        Text(KlokkeFormat.tidsrom(e)).font(.footnote).foregroundStyle(.secondary).utenEllipse()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 1) {
                Label("Almanakk", systemImage: "calendar")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(KlokkeTema.accent)
                    .widgetAccentable()
                Text(entry.harData ? "Ingen flere avtaler" : "Åpne Almanakk på iPhonen")
                    .font(.headline)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}


/// Aldri «…» (Tor 11.12.2026): teksten krympes litt først, og det som fortsatt ikke får plass, klippes uten
/// ellipse – trykk åpner hendelseskortet med hele teksten (gjennomgang 21.12.2026).
fileprivate extension View {
    func utenEllipse(_ krymp: CGFloat = 0.8) -> some View {
        self.lineLimit(1) // kutt-ok: ingen «…» – fixedSize + clipped under klipper uten ellipse
            .minimumScaleFactor(krymp)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
    }
}
