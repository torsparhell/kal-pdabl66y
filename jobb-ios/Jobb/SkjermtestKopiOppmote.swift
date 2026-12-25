#if DEBUG
import WidgetKit
import SwiftUI

// Widgetene «Oppmøte» (A: liten + låseskjerm) og «Brief» (D: middels), Tor 7.12.2026.
// Før vakta: oppmøtet stort og første oppgave. Under vakta: oppgaven som pågår og den neste.
// Trykk åpner Dagsverk på riktig dag.

struct OktEntry: TimelineEntry {
    let date: Date
    let data: JobbWidgetData
    var okt: JobbWidgetOkt? { data.gjeldende(date) }
}

struct OktProvider: TimelineProvider {
    static let eksempel: JobbWidgetData = {
        let opp = Date.now.addingTimeInterval(6 * 3600)
        let t = JobbWidgetTog(id: "4100", start: opp.addingTimeInterval(4200), slutt: opp.addingTimeInterval(16000),
                              oppmote: opp, fra: "Alnabru", til: "Hamar", dv: "70", lok: "lok 185-696", lokSted: "Alnabru, spor R52",
                              lengde: 640, vekt: 1450)
        let okt = JobbWidgetOkt(oppmote: opp, slutt: opp.addingTimeInterval(30000), sted: "Alnabru", dv: "70", oppg: [
            JobbWidgetOppg(tittel: "Uttak 185-696", sub: "Alnabru", start: opp.addingTimeInterval(900), slutt: opp.addingTimeInterval(3600), tog: ""),
            JobbWidgetOppg(tittel: "Kjør 4100", sub: "Alnabru → Hamar", start: t.start, slutt: t.slutt, tog: "4100")])
        return JobbWidgetData(tog: [t], okt: okt)
    }()

    func placeholder(in context: Context) -> OktEntry { OktEntry(date: .now, data: Self.eksempel) }
    func getSnapshot(in context: Context, completion: @escaping (OktEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : OktEntry(date: .now, data: .les()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<OktEntry>) -> Void) {
        let d = JobbWidgetData.les()
        // Ny visning ved oppmøte, ved hver oppgave og når økta er slutt
        // Samme «nå» i lista og i filteret – ellers falt nå-visningen ut, og widgeten viste «På vakt» før oppmøte
        // (gjennomgang 12.12.2026)
        let naa = Date.now
        var tider: [Date] = [naa]
        if let o = d.okt {
            tider += [o.oppmote, o.slutt] + o.oppg.flatMap { [$0.start, $0.slutt] }
        }
        tider += d.tog.flatMap { [$0.oppmote ?? $0.start, $0.slutt] }
        let fram = Array(Set(tider.filter { $0 >= naa })).sorted().prefix(40)
        let siste = fram.count > 1 ? fram.last! : Date.now.addingTimeInterval(3600)
        completion(Timeline(entries: fram.map { OktEntry(date: $0, data: d) }, policy: .after(siste)))
    }
}

// MARK: - Felles biter

private let oransje = Color.orange

/// Hva widgeten skal si ved et tidspunkt
private struct Status {
    let okt: JobbWidgetOkt
    let data: JobbWidgetData
    let naa: Date
    var paVakt: Bool { okt.oppmote <= naa }
    var forste: JobbWidgetOppg? { okt.oppg.first }
    var pagar: JobbWidgetOppg? { okt.naa(naa).pagar }
    var neste: JobbWidgetOppg? { okt.naa(naa).neste }
    /// Oppgaven som gjelder: før vakta den første, under vakta den som pågår, ellers den neste
    var aktuell: JobbWidgetOppg? { paVakt ? (pagar ?? neste) : forste }
    var tog: JobbWidgetTog? { data.togTil(aktuell) ?? data.forsteTog(i: okt) }
    var dvTekst: String { okt.dv.isEmpty ? "" : "dv \(okt.dv)" }
    var stedDv: String { [okt.sted, dvTekst].filter { !$0.isEmpty }.joined(separator: " · ") }
}

private struct Tom: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("Jobb", systemImage: "tram.fill").font(.caption.weight(.semibold)).foregroundStyle(oransje)
            Text("Ingen vakt lagt inn").font(.subheadline)
            Text("Åpne Jobb for å hente dagsverket.").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// `hjemme`: stedet du møter. Er oppgaven der, står bare oppgaven – stedet står alt i widgeten.
private func oppgTekst(_ o: JobbWidgetOppg?, hjemme: String) -> String {
    guard let o else { return "–" }
    return o.sub.isEmpty || o.sub == hjemme || o.tittel.hasPrefix("Kjør") ? o.tittel : "\(o.tittel) · \(o.sub)"
}

// MARK: - A: Oppmøte (liten, låseskjerm og linje)

struct OppmoteView: View {
    var family: WidgetFamily = .systemSmall
    let entry: OktEntry

    var body: some View {
        if let okt = entry.okt {
            let s = Status(okt: okt, data: entry.data, naa: entry.date)
            switch family {
            case .accessoryRectangular: rektangel(s)
            case .accessoryInline: linje(s)
            default: liten(s)
            }
        } else {
            switch family {
            case .accessoryRectangular, .accessoryInline: Label("Ingen vakt", systemImage: "tram.fill")
            default: Tom()
            }
        }
    }

    private func liten(_ s: Status) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(s.paVakt ? "På vakt" : "Oppmøte \(JobbTekst.dag(s.okt.oppmote, fra: s.naa))", systemImage: "tram.fill")
                .font(.caption.weight(.semibold)).foregroundStyle(oransje).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            if s.paVakt, let n = s.neste {
                Text(JobbTekst.kl(n.start)).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                Text(n.tittel).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            } else if s.paVakt {
                Text(JobbTekst.kl(s.okt.slutt)).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                Text("Ferdig").font(.caption).foregroundStyle(.secondary)
            } else {
                Text(JobbTekst.kl(s.okt.oppmote)).font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                Text(s.stedDv).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            }
            Spacer(minLength: 0)
            Divider()
            Text(s.paVakt ? (s.pagar != nil ? "Nå" : "Neste") : "Først").font(.caption2).foregroundStyle(.secondary)
            Text(oppgTekst(s.paVakt ? (s.pagar ?? s.neste) : s.forste, hjemme: s.okt.sted)).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            if let l = JobbTekst.lok(s.tog) { Text(l).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) } // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
        }
    }

    private func rektangel(_ s: Status) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            if s.paVakt {
                Label(s.neste.map { "\(JobbTekst.kl($0.start)) \($0.tittel)" } ?? "Ferdig \(JobbTekst.kl(s.okt.slutt))", systemImage: "tram.fill")
                    .font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                if let n = s.neste { Text(n.start, style: .relative).font(.caption) }
                Text("Nå: \(oppgTekst(s.pagar, hjemme: s.okt.sted))").font(.caption).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            } else {
                Label("\(JobbTekst.kl(s.okt.oppmote)) \(s.okt.sted)", systemImage: "tram.fill").font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                Text("om ") .font(.caption) + Text(s.okt.oppmote, style: .relative).font(.caption)
                Text("Først: \(oppgTekst(s.forste, hjemme: s.okt.sted))").font(.caption).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func linje(_ s: Status) -> some View {
        if s.paVakt, let n = s.neste {
            Text("\(JobbTekst.kl(n.start)) \(n.tittel)")
        } else {
            Text("\(JobbTekst.kl(s.okt.oppmote)) \(s.okt.sted) · \(s.forste?.tittel ?? "")")
        }
    }
}

struct OppmoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JobbOppmote", provider: OktProvider()) { entry in
            OppmoteView(entry: entry)
                .widgetURL(JobbTekst.lenke(entry.okt))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Oppmøte")
        .description("Oppmøtet og første gjøremål. Under vakta: det som pågår og det neste.")
        .supportedFamilies([.systemSmall, .accessoryRectangular, .accessoryInline])
    }
}

// MARK: - D: Brief før jobb (middels)

struct BriefView: View {
    let entry: OktEntry

    var body: some View {
        if let okt = entry.okt {
            let s = Status(okt: okt, data: entry.data, naa: entry.date)
            let forsteTog = entry.data.forsteTog(i: okt)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(s.paVakt ? "På vakt" : "Oppmøte \(JobbTekst.dag(okt.oppmote, fra: s.naa))", systemImage: "tram.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(oransje).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                    Text(JobbTekst.kl(s.paVakt ? (s.neste?.start ?? okt.slutt) : okt.oppmote))
                        .font(.system(.largeTitle, design: .rounded).weight(.bold)).monospacedDigit()
                    Text(s.paVakt ? (s.neste?.tittel ?? "Ferdig") : s.stedDv).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Spacer(minLength: 0)
                    if s.paVakt, !okt.oppg.isEmpty {
                        Text("\(okt.ferdige(s.naa)) av \(okt.oppg.count) gjort").font(.caption2).foregroundStyle(.secondary)
                    }   // dagsverknummeret står alt under oppmøtet
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 6) {
                    rad("list.bullet", s.paVakt ? "Nå" : "Først", oppgTekst(s.aktuell, hjemme: s.okt.sted))
                    if let l = JobbTekst.lok(s.tog) { rad("train.side.front.car", "Lok", l.hasPrefix("Lok ") ? String(l.dropFirst(4)) : l) }
                    if let t = forsteTog, !s.paVakt || t.start > s.naa {
                        rad("clock", "Første tog", "\(JobbTekst.kl(t.start)) · \(t.id)", JobbTekst.vogner(t))
                    } else if let n = s.neste, s.paVakt {
                        rad("clock", "Deretter", "\(JobbTekst.kl(n.start)) · \(n.tittel)")
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Tom()
        }
    }

    private func rad(_ ikon: String, _ etikett: String, _ tekst: String, _ ekstra: String? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: ikon).font(.caption2).foregroundStyle(oransje).frame(width: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(etikett).font(.caption2).foregroundStyle(.secondary)
                Text(tekst).font(.caption.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.7)
                if let ekstra { Text(ekstra).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) } // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            }
        }
    }
}

struct BriefWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "JobbBrief", provider: OktProvider()) { entry in
            BriefView(entry: entry)
                .widgetURL(JobbTekst.lenke(entry.okt))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Brief før jobb")
        .description("Oppmøte, første gjøremål, lok og første tog.")
        .supportedFamilies([.systemMedium])
    }
}
#endif
