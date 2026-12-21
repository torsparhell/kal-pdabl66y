import SwiftUI
import WatchConnectivity
import WidgetKit

/// Jobb på Apple Watch (Tor 7.12.2026): oppmøtet og første gjøremål, og Smart Stack-widgeten.
/// Klokka henter ingenting selv: den viser det iPhonen sist sendte (WatchConnectivity, gratis og lokalt).
@main
struct JobbKlokkeApp: App {
    @StateObject private var mottak = JobbMottak()

    var body: some Scene {
        WindowGroup {
            JobbKlokkeRot()
                .environmentObject(mottak)
                .tint(.orange)
                .task { mottak.start() }
        }
    }
}

struct JobbKlokkeRot: View {
    @EnvironmentObject var mottak: JobbMottak

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 60)) { tl in
                if let okt = mottak.data.gjeldende(tl.date) {
                    OktListe(okt: okt, data: mottak.data, naa: tl.date)
                } else {
                    ContentUnavailableView {
                        Label("Åpne Jobb på iPhonen", systemImage: "iphone")
                    } description: {
                        Text("Vakta kommer fra iPhonen og vises her når den er sendt.")
                    }
                }
            }
            .navigationTitle("Jobb")
        }
        .refreshable { await mottak.hent() }
    }
}

private struct OktListe: View {
    let okt: JobbWidgetOkt
    let data: JobbWidgetData
    let naa: Date

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(okt.oppmote > naa ? "Oppmøte \(JobbTekst.dag(okt.oppmote, fra: naa))" : "På vakt")
                        .font(.caption).foregroundStyle(.orange)
                    Text(JobbTekst.kl(okt.oppmote)).font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit()
                    Text([okt.sted, okt.dv.isEmpty ? "" : "dv \(okt.dv)"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section {
                ForEach(okt.oppg, id: \.self) { (o: JobbWidgetOppg) in
                    OppgRad(o: o, ferdig: o.slutt <= naa, lok: JobbTekst.lok(data.togTil(o)))
                }
            }
        }
    }
}

private struct OppgRad: View {
    let o: JobbWidgetOppg
    let ferdig: Bool
    let lok: String?

    var body: some View {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack {
                            Text(JobbTekst.kl(o.start)).monospacedDigit().foregroundStyle(ferdig ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                            Text(o.tittel).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .font(.footnote.weight(.semibold))
                        if !o.sub.isEmpty { Text(o.sub).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
                        if let l = lok { Text(l).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    .opacity(ferdig ? 0.5 : 1)
    }
}

/// Tar imot widgetdataene fra iPhonen og lagrer dem i nøkkelringen på klokka, der widgeten leser dem.
@MainActor
final class JobbMottak: NSObject, ObservableObject {
    @Published private(set) var data = JobbWidgetData.les()

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Ber iPhonen om det siste (dra ned for å oppdatere)
    func hent() async {
        let s = WCSession.default
        guard s.activationState == .activated, s.isReachable else { return }
        let svar: [String: Any]? = await withCheckedContinuation { fortsett in
            s.sendMessage(["hent": true], replyHandler: { fortsett.resume(returning: $0) },
                          errorHandler: { _ in fortsett.resume(returning: nil) })
        }
        if let d = svar?["jobb"] as? Data { ta(imot: d) }
    }

    fileprivate func ta(imot d: Data) {
        if d.isEmpty {   // «Slett alt» på iPhonen
            JobbWidgetLager.slett()
            data = JobbWidgetData()
        } else {
            JobbWidgetLager.skriv(d)
            data = JobbWidgetData.fra(d)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

extension JobbMottak: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let d = session.receivedApplicationContext["jobb"] as? Data
        Task { @MainActor in
            if let d { self.ta(imot: d) }
            await self.hent()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        guard let d = context["jobb"] as? Data else { return }
        Task { @MainActor in self.ta(imot: d) }
    }
}
