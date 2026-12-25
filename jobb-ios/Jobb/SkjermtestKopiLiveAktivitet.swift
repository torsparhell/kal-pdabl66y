#if DEBUG
import ActivityKit
import WidgetKit
import SwiftUI

// E: Live-aktivitet under vakta (Tor 7.12.2026) – låseskjermen, Dynamic Island og Smart Stack på klokka.
// Viser oppgaven som pågår eller er neste, med lok og vogner, og framdrift gjennom økta.
// Framdriftslinja og nedtellingen går av seg selv; resten oppdateres når Jobb er åpen.

private extension JobbAktivitet.ContentState {
    /// Oppgaven som pågår eller er neste nå. Regnes ut fra klokka, ikke bare fra da Jobb sist var åpen,
    /// så klokka og låseskjermen ikke henger igjen på en oppgave som er ferdig (Tor 7.12.2026).
    var naaIndeks: Int {
        let naa = Date.now
        return okt.oppg.indices.first { $0 >= indeks && okt.oppg[$0].slutt > naa } ?? okt.oppg.count
    }
    var aktuell: JobbWidgetOppg? { okt.oppg.indices.contains(naaIndeks) ? okt.oppg[naaIndeks] : nil }
    var etter: JobbWidgetOppg? { okt.oppg.indices.contains(naaIndeks + 1) ? okt.oppg[naaIndeks + 1] : nil }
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
            AktivitetFlate(state: ctx.state, dv: ctx.attributes.dv)
                .activityBackgroundTint(nil)
                .widgetURL(JobbTekst.lenke(ctx.state.okt))
        } dynamicIsland: { ctx in
            let s = ctx.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(s.folg.map { "\($0.tog) · \($0.status)" } ?? s.aktuell?.tittel ?? "Ferdig", systemImage: "tram.fill")
                        .font(.headline).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.orange) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                }
                DynamicIslandExpandedRegion(.trailing) {
                    if let f = s.folg { if let kl = f.kl { Text(JobbTekst.kl(kl)).font(.headline).monospacedDigit() } } else if let a = s.aktuell { Text(JobbTekst.kl(a.start)).font(.headline).monospacedDigit() }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if let f = s.folg { Text(f.info).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) } else if !s.detaljer.isEmpty { Text(s.detaljer).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) } // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                        ProgressView(timerInterval: s.okt.oppmote...s.okt.slutt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                            .tint(.orange)
                    }
                }
            } compactLeading: {
                Image(systemName: "tram.fill").foregroundStyle(.orange)
            } compactTrailing: {
                if let f = s.folg, let kl = f.kl {
                    Text(JobbTekst.kl(kl)).monospacedDigit()
                } else if let a = s.aktuell, a.start > .now {
                    Text(timerInterval: Date.now...a.start, countsDown: true).monospacedDigit().frame(maxWidth: 52)
                } else {
                    Text(JobbTekst.kl(s.aktuell?.slutt ?? s.okt.slutt)).monospacedDigit()
                }
            } minimal: {
                Image(systemName: "tram.fill").foregroundStyle(.orange)
            }
            .widgetURL(JobbTekst.lenke(s.okt))
        }
        // Apple Watch får sin egen visning i stedet for den minste Dynamic Island-formen (bare ikon + nedtelling)
        .supplementalActivityFamilies([.small])
    }
}

/// Låseskjermen (medium) eller Apple Watch / CarPlay (small)
private struct AktivitetFlate: View {
    @Environment(\.activityFamily) private var familie
    let state: JobbAktivitet.ContentState
    let dv: String
    var body: some View {
        if familie == .small {
            KlokkeView(state: state).padding(10)
        } else {
            LaasView(state: state, dv: dv).padding(16)
        }
    }
}

/// Klokka (skisse A, Tor 7.12.2026): samme oppsett gjennom hele dagen, innholdet følger oppgaven –
/// hva (oppgaven), når (klokkeslett) og detaljer (lok, vogner, sted), og nedtelling til start.
struct KlokkeView: View {
    let state: JobbAktivitet.ContentState
    var body: some View {
        if let k = state.kjorer {
            KjoringView(k: k)
        } else {
            oktView
        }
    }

    private var oktView: some View {
        let s = state
        return VStack(alignment: .leading, spacing: 1) {
            if let f = s.folg {
                HStack(alignment: .firstTextBaseline) {
                    Text("\(f.tog) · \(f.status)").font(.headline).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                    Spacer(minLength: 4)
                    if let kl = f.kl { Text(JobbTekst.kl(kl)).font(.headline).monospacedDigit().foregroundStyle(.orange) }
                }
                Text(f.info).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                ProgressView(value: min(max(f.andel, 0), 1)).tint(.orange)
            } else if let a = s.aktuell {
                let pagar = a.start <= .now
                HStack(alignment: .firstTextBaseline) {
                    Text(a.tittel).font(.headline).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                    Spacer(minLength: 4)
                    Text(JobbTekst.kl(pagar ? a.slutt : a.start)).font(.headline).monospacedDigit().foregroundStyle(.orange)
                }
                let detaljer = s.detaljer.isEmpty ? a.sub : s.detaljer
                if !detaljer.isEmpty {
                    Text(detaljer).font(.caption).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.7)
                }
                if pagar {
                    Text("Pågår · ferdig \(JobbTekst.kl(a.slutt))").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                } else {
                    HStack(spacing: 3) {
                        Text("om").font(.caption).foregroundStyle(.secondary)
                        Text(timerInterval: Date.now...a.start, countsDown: true)
                            .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    }
                }
            } else {
                Label("Ferdig \(JobbTekst.kl(s.okt.slutt))", systemImage: "tram.fill")
                    .font(.headline).foregroundStyle(.orange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Mens Tor kjører et tog (Tor 7.12.2026, valgt fra skisse): «5732 – Jessheim +5» på én linje.
/// Står toget på en stasjon: avgangstiden grå rett etter stasjonen. Avviket rødt når forsinket,
/// grønt i rute (0) eller før ruta (−8). Lange stasjonsnavn krymper teksten litt i stedet for å kuttes.
private struct KjoringView: View {
    let k: JobbKjoring
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            let tid = k.avgang.map { Text(" \(JobbTekst.kl($0))").foregroundStyle(.secondary).fontWeight(.regular) } ?? Text("")
            Text("\(k.tog) – \(k.stasjon)\(tid)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 2)
            if let a = k.avvik {
                Text(a > 0 ? "+\(a)" : a < 0 ? "−\(-a)" : "0")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(a > 0 ? Color.red : Color.green)
                    .fixedSize()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct LaasView: View {
    let state: JobbAktivitet.ContentState
    let dv: String

    var body: some View {
        if let f = state.folg { FolgView(f: f) } else { okt }
    }

    private var okt: some View {
        let s = state
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label(dv.isEmpty ? "Jobb" : "Dagsverk \(dv)", systemImage: "tram.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                Spacer()
                Text("\(s.naaIndeks) av \(s.okt.oppg.count) gjort").font(.caption).foregroundStyle(.secondary)
            }
            if let a = s.aktuell {
                HStack(alignment: .firstTextBaseline) {
                    Text(a.tittel).font(.title3.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                    Spacer()
                    Text(JobbTekst.kl(a.start)).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(.orange)
                }
                if !s.detaljer.isEmpty { Text(s.detaljer).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.7) }
                if let e = s.etter {
                    Text("Deretter \(JobbTekst.kl(e.start)) \(e.tittel)").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                }
            } else {
                Text("Ferdig \(JobbTekst.kl(s.okt.slutt))").font(.title3.weight(.semibold))
            }
            ProgressView(timerInterval: s.okt.oppmote...s.okt.slutt, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(.orange)
        }
    }
}

/// Mens Jobb følger toget (Tor 7.12.2026, valgt fra skisse): samme ramme, toget i stedet for oppgaven
private struct FolgView: View {
    let f: JobbFolgTog

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Følger \(f.tog)", systemImage: "tram.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(.orange)
                Spacer()
                Text("til \(f.til)").font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            }
            HStack(alignment: .firstTextBaseline) {
                Text(f.status).font(.title3.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.7)
                Spacer()
                if let kl = f.kl { Text(JobbTekst.kl(kl)).font(.title3.weight(.semibold)).monospacedDigit().foregroundStyle(.orange) }
            }
            if !f.info.isEmpty { Text(f.info).font(.subheadline).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.7) }
            HStack(spacing: 6) {
                Text(f.fra).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
                ProgressView(value: min(max(f.andel, 0), 1)).tint(.orange)
                Text(f.til).lineLimit(1).minimumScaleFactor(0.7) // kutt-ok: fast høyde, krymper til 70 % før noe kuttes; hele står i appen
            }
            .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
#endif
