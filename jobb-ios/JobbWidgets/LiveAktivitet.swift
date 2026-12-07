import ActivityKit
import WidgetKit
import SwiftUI

// E: Live-aktivitet under vakta (Tor 7.12.2026) – låseskjermen, Dynamic Island og Smart Stack på klokka.
// Viser oppgaven som pågår eller er neste, med lok og vogner, og framdrift gjennom økta.
// Framdriftslinja og nedtellingen går av seg selv; resten oppdateres når Jobb er åpen.

private extension JobbAktivitet.ContentState {
    var aktuell: JobbWidgetOppg? { okt.oppg.indices.contains(indeks) ? okt.oppg[indeks] : nil }
    var etter: JobbWidgetOppg? { okt.oppg.indices.contains(indeks + 1) ? okt.oppg[indeks + 1] : nil }
    var aktuellTog: JobbWidgetTog? {
        guard let id = aktuell?.tog, !id.isEmpty else { return nil }
        return tog.first { $0.id == id }
    }
    var detaljer: String {
        [aktuell?.tittel.hasPrefix("Kjør") == true ? aktuell?.sub : nil, JobbTekst.lok(aktuellTog), JobbTekst.vogner(aktuellTog)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct JobbLiveAktivitet: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: JobbAktivitet.self) { ctx in
            LaasView(state: ctx.state, dv: ctx.attributes.dv)
                .padding(16)
                .activityBackgroundTint(nil)
                .widgetURL(JobbTekst.lenke(ctx.state.okt))
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(s.aktuell?.tittel ?? "Ferdig", systemImage: "tram.fill")
                        .font(.headline).lineLimit(1).foregroundStyle(.orange)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let a = s.aktuell { Text(JobbTekst.kl(a.start)).font(.headline).monospacedDigit() }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if !s.detaljer.isEmpty { Text(s.detaljer).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        ProgressView(timerInterval: s.okt.oppmote...s.okt.slutt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(.orange)
                    }
                }
            } compactLeading: {
                Image(systemName: "tram.fill").foregroundStyle(.orange)
            } compactTrailing: {
                if let a = s.aktuell, a.start > .now {
                    Text(timerInterval: Date.now...a.start, countsDown: true).monospacedDigit().frame(maxWidth: 52)
                } else {
                    Text(JobbTekst.kl(s.aktuell?.slutt ?? s.okt.slutt)).monospacedDigit()
                }
            } minimal: {
                Image(systemName: "tram.fill").foregroundStyle(.orange)
            }
            .widgetURL(JobbTekst.lenke(s.okt))
        }
    }
}

private struct LaasView: View {
    let state: JobbAktivitet.ContentState
    let dv: String

    var body: some View {
        let s = state
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(dv.isEmpty ? "Jobb" : "Dagsverk \(dv)", systemImage: "tram.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                Spacer()
                Text("\(min(s.indeks, s.okt.oppg.count)) av \(s.okt.oppg.count) gjort").font(.caption).foregroundStyle(.secondary)
            }
            if let a = s.aktuell {
                HStack(alignment: .firstTextBaseline) {
                    Text(a.tittel).font(.title3.weight(.semibold)).lineLimit(1)
                    Spacer()
                    Text(JobbTekst.kl(a.start)).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(.orange)
                }
                if !s.detaljer.isEmpty { Text(s.detaljer).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
                if let e = s.etter {
                    Text("Deretter \(JobbTekst.kl(e.start)) \(e.tittel)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Text("Ferdig \(JobbTekst.kl(s.okt.slutt))").font(.title3.weight(.semibold))
            }
            ProgressView(timerInterval: s.okt.oppmote...s.okt.slutt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(.orange)
        }
    }
}
