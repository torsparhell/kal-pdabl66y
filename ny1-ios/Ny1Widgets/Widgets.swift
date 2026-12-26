import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct Ny1WidgetBundle: WidgetBundle {
    var body: some Widget { KortWidget(); LasteWidget(); SnakkKontroll() }
}

struct Innslag: TimelineEntry { let date: Date; let data: Widgetdata }
struct Kilde: TimelineProvider {
    func placeholder(in c: Context) -> Innslag { Innslag(date: Date(), data: Widgetdata(totalt: 16, ledig: 6, deler: [.init(navn: "Gemma 4 12B", gb: 8, modell: true), .init(navn: "Andre programmer", gb: 2, modell: false)], linje: "Gemma 4 12B er klar", tid: Date())) }
    func getSnapshot(in c: Context, completion f: @escaping (Innslag) -> Void) { f(c.isPreview ? placeholder(in: c) : Innslag(date: Date(), data: .les())) }
    func getTimeline(in c: Context, completion f: @escaping (Timeline<Innslag>) -> Void) { f(Timeline(entries: [Innslag(date: Date(), data: .les())], policy: .never)) }
}

struct KortWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "no.sparhell.ny1.kort", provider: Kilde()) { KortVisning(d: $0.data).containerBackground(.background, for: .widget) }
            .configurationDisplayName("Lokal KI").description("Skjermkortet på PC-en, og rett inn til å skrive eller snakke.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
struct KortVisning: View {
    let d: Widgetdata
    @Environment(\.widgetFamily) private var storrelse
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(d.linje).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.8)
            if d.totalt > 0 {
                GeometryReader { g in
                    HStack(spacing: 2) {
                        ForEach(d.deler.indices, id: \.self) { i in RoundedRectangle(cornerRadius: 3).fill(d.deler[i].modell ? Color.accentColor : Color.secondary.opacity(0.5)).frame(width: max(3, g.size.width * d.deler[i].gb / d.totalt)) }
                        RoundedRectangle(cornerRadius: 3).strokeBorder(.secondary, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .frame(height: 14)
                HStack {
                    Text("\(Int(d.ledig)) GB ledig")
                    if storrelse != .systemSmall { Spacer(); Text(d.tid, format: .dateTime.hour().minute().locale(Locale(identifier: "nb_NO"))) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) { knapp("Skriv", "square.and.pencil", .skriv); knapp("Snakk", "waveform", .snakk) }
        }
    }
    private func knapp(_ t: String, _ s: String, _ i: Inngang) -> some View {
        Link(destination: i.url) {
            HStack(spacing: 5) { Image(systemName: s); if storrelse != .systemSmall { Text(t) } }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.tint).frame(maxWidth: .infinity, minHeight: 38)
                .background(Color.accentColor.opacity(0.15), in: Capsule())
        }
        .accessibilityLabel(t)
    }
}

struct LasteWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LasteAktivitet.self) { c in
            HStack(spacing: 14) {
                Lastering(s: c.state).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tittel(c.attributes.navn, c.state)).font(.headline)
                    under(c.state).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16).widgetURL(Inngang.modeller.url)
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Lastering(s: c.state).frame(width: 34, height: 34) }
                DynamicIslandExpandedRegion(.center) { Text(tittel(c.attributes.navn, c.state)).font(.headline) }
                DynamicIslandExpandedRegion(.bottom) { under(c.state).font(.subheadline).foregroundStyle(.secondary) }
            } compactLeading: { Lastering(s: c.state).frame(width: 20, height: 20) } compactTrailing: {
                if let k = c.state.klar, !c.state.ferdig, k > Date() { Text(timerInterval: Date()...k, countsDown: true).monospacedDigit().frame(maxWidth: 44) } else { Image(systemName: c.state.ferdig ? "checkmark" : "hourglass") }
            } minimal: { Lastering(s: c.state).frame(width: 20, height: 20) }
                .widgetURL(Inngang.modeller.url)
        }
    }
    private func tittel(_ n: String, _ s: LasteAktivitet.ContentState) -> String {
        s.ferdig ? "\(n) er klar" : s.framdrift.map { "\(n) lastes inn, \(Int($0 * 100)) %" } ?? "\(n) lastes inn"
    }
    @ViewBuilder private func under(_ s: LasteAktivitet.ContentState) -> some View {
        let venter = s.spmVenter ? " Spørsmålet ditt venter." : ""
        if s.ferdig { Text(s.spmVenter ? "Åpne appen, så sendes spørsmålet ditt." : "Klar til bruk") }
        else if let k = s.klar { Text("Klar om ca. \(max(1, Int((k.timeIntervalSinceNow / 60).rounded(.up)))) min.\(venter)") }
        else if s.spmVenter { Text("Spørsmålet ditt venter.") }
    }
}
/// Ringen fylles av seg selv fram mot anslaget, også når appen er lagt bort
struct Lastering: View {
    let s: LasteAktivitet.ContentState
    var body: some View {
        if s.ferdig { Image(systemName: "checkmark.circle.fill").resizable().scaledToFit().foregroundStyle(.tint) }
        else if let k = s.klar, k > s.startet { ProgressView(timerInterval: s.startet...k, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.circular).tint(.accentColor) }
        else { ProgressView(value: s.framdrift ?? 0.1).progressViewStyle(.circular).tint(.accentColor) }
    }
}

struct SnakkKontroll: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "no.sparhell.ny1.snakk") { ControlWidgetButton(action: SnakkIntent()) { Label("Snakk", systemImage: "waveform") } }
            .displayName("Snakk med Lokal KI").description("Åpner appen, klar til å høre.")
    }
}
