import WidgetKit
import SwiftUI

// B på klokka (Tor 7.12.2026): Smart Stack og urskiven – oppmøtet og første gjøremål,
// under vakta det neste. Samme innhold som låseskjerm-widgeten på iPhonen.

struct KlokkeEntry: TimelineEntry {
    let date: Date
    let data: JobbWidgetData
    var okt: JobbWidgetOkt? { data.gjeldende(date) }
}

struct KlokkeProvider: TimelineProvider {
    func placeholder(in context: Context) -> KlokkeEntry {
        let opp = Date.now.addingTimeInterval(6 * 3600)
        let okt = JobbWidgetOkt(oppmote: opp, slutt: opp.addingTimeInterval(30000), sted: "Alnabru", dv: "70", oppg: [
            JobbWidgetOppg(tittel: "Uttak 185-696", sub: "Alnabru", start: opp.addingTimeInterval(900), slutt: opp.addingTimeInterval(3600), tog: "")])
        return KlokkeEntry(date: .now, data: JobbWidgetData(tog: [], okt: okt))
    }
    func getSnapshot(in context: Context, completion: @escaping (KlokkeEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : KlokkeEntry(date: .now, data: .les()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<KlokkeEntry>) -> Void) {
        let d = JobbWidgetData.les()
        // Samme «nå» i lista og i filteret – ellers falt nå-visningen ut, og widgeten viste «På vakt» før oppmøte
        // (gjennomgang 12.12.2026)
        let naa = Date.now
        var tider: [Date] = [naa]
        if let o = d.okt { tider += [o.oppmote, o.slutt] + o.oppg.flatMap { [$0.start, $0.slutt] } }
        tider += d.tog.flatMap { [$0.oppmote ?? $0.start, $0.slutt] }
        let fram = Array(Set(tider.filter { $0 >= naa })).sorted().prefix(40)
        let siste = fram.count > 1 ? fram.last! : Date.now.addingTimeInterval(3600)
        completion(Timeline(entries: fram.map { KlokkeEntry(date: $0, data: d) }, policy: .after(siste)))
    }
}

struct KlokkeWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: KlokkeEntry

    var body: some View {
        if let okt = entry.okt {
            let naa = entry.date
            let paVakt = okt.oppmote <= naa
            let (pagar, neste) = okt.naa(naa)
            switch family {
            case .accessoryInline:
                if paVakt, let n = neste { Text("\(JobbTekst.kl(n.start)) \(n.tittel)") }
                else { Text("\(JobbTekst.kl(okt.oppmote)) \(okt.sted)") }
            default:
                VStack(alignment: .leading, spacing: 1) {
                    HStack {
                        Text("JOBB").font(.caption2.weight(.semibold)).foregroundStyle(.orange)
                        Spacer()
                        if !paVakt { Text(okt.oppmote, style: .relative).font(.caption2).foregroundStyle(.secondary) }
                    }
                    if paVakt {
                        Text(neste.map { JobbTekst.kl($0.start) } ?? "Ferdig").font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                        Text(neste?.tittel ?? pagar?.tittel ?? "").font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    } else {
                        Text(JobbTekst.kl(okt.oppmote)).font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
                        Text(okt.oppg.first?.tittel ?? okt.sted).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Label("Ingen vakt", systemImage: "tram.fill")
        }
    }
}

@main
struct JobbKlokkeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JobbKlokkeOppmote", provider: KlokkeProvider()) { entry in
            KlokkeWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Oppmøte")
        .description("Oppmøtet og første gjøremål. Under vakta: det neste.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}
