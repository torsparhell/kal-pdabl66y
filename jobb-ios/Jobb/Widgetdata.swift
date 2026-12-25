import Foundation
import WidgetKit
import ActivityKit
import WatchConnectivity

// Widgetene «Oppmøte» og «Brief», live-aktiviteten under vakta og klokka (Tor 7.12.2026).
// Alt bygger på det samme: togene fra TOPAS, økta (oppgavene fra oppmøte til slutt) og lok/vogner fra brief.
// Ingenting sendes ut av telefonen, bortsett fra til din egen Apple Watch.

@MainActor
extension WebStore {
    /// Økta fra TOPAS-skallet er endret
    /// `lest`: TOPAS har svart (også når økta er borte). Da skrives økta til widget og klokke selv om
    /// appen ikke hadde noen økt i minnet – den lagrede kan være en gammel vakt som er slettet eller flyttet.
    func oktChanged(_ ny: JobbWidgetOkt?, lest: Bool = false) {
        guard ny != okt || lest else { return }
        okt = ny
        JobbWidgetData.publiser(nextTrains, info: trainInfo, okt: okt, oktLest: lest)
    }

    /// Skriv widgetdataene på nytt (bare når noe er endret) og oppdater live-aktiviteten
    func oppdaterWidgeter() {
        JobbWidgetData.publiser(nextTrains, info: trainInfo, okt: okt)
    }
}

extension JobbWidgetData {
    @MainActor
    /// `togLest`/`oktLest`: lista/økta kommer rett fra TOPAS og gjelder også når den er tom.
    /// Ellers betyr tom «ikke lest ennå», og det lagrede beholdes.
    static func publiser(_ list: [NextTrain], info: [String: TrainInfo], okt: JobbWidgetOkt?, togLest: Bool = false, oktLest: Bool = false) {
        let tog = list.compactMap { t -> JobbWidgetTog? in
            guard let a = WebStore.iso(t.start), let b = WebStore.iso(t.end) else { return nil }
            let i = info[t.id]
            return JobbWidgetTog(id: t.id, start: a, slutt: b, oppmote: t.oppmoteDate, fra: t.fra, til: t.til, dv: t.dv,
                                 lok: i?.lok?.tekst, lokSted: i?.lok?.sted, lengde: i?.vogn?.lengde, vekt: i?.vogn?.vekt)
        }
        // Tom liste uten `togLest`: behold togene vi har (TOPAS kan være midt i lasting)
        var d = les()
        if !tog.isEmpty || togLest { d.tog = tog }
        if okt != nil || oktLest { d.okt = okt }
        LiveAktivitet.oppdater(d)
        guard d != les(), let data = try? JSONEncoder().encode(d) else { return }
        JobbWidgetLager.skriv(data)
        WidgetCenter.shared.reloadAllTimelines()
        JobbKlokkeSynk.shared.send(data)
    }
}

// MARK: - Live-aktiviteten

/// Vises på låseskjermen og i Dynamic Island fra 1 time før oppmøte til økta er slutt.
/// Uten server kan bare appen selv starte og oppdatere den: det skjer når Jobb er åpen eller henter i bakgrunnen.
/// Framdriftslinja og nedtellingen går av seg selv.
@MainActor
enum LiveAktivitet {
    private static var siste: JobbWidgetData?
    /// Toget Jobb følger («Varsle når toget går herfra») – vises i stedet for oppgaven
    static var folg: JobbFolgTog? {
        didSet { if folg != oldValue { oppdater(siste ?? JobbWidgetData.les()) } }
    }
    /// Toget Tor kjører nå: siste stasjon og avvik (Kjoring, Tor 7.12.2026)
    static var kjorer: JobbKjoring? {
        didSet { if kjorer != oldValue { oppdater(siste ?? JobbWidgetData.les()) } }
    }

    static func oppdater(_ d: JobbWidgetData) {
        #if DEBUG
        if Skjermtest.aktiv { return }
        #endif
        siste = d
        let naa = Date()
        // Er toget forsinket, varer oppgaven (og økta) til du er framme – også når Jobb ligger i bakgrunnen (Tor 23.12.2026)
        guard let okt = d.okt.map({ Kjoring.shared.medForsinkelse($0, naa) }), okt.slutt > naa, okt.slutt > okt.oppmote,
              okt.oppmote.addingTimeInterval(-3600) <= naa else {
            // Utenfor vinduet: ingen live-aktivitet
            Kjoring.shared.sett(nil, tog: [])
            if !Activity<JobbAktivitet>.activities.isEmpty { Task { await avsluttAlle() } }
            return
        }
        // Kjøringen (lokparkering-varsel og klokka) følger vakta selv om live-aktiviteten er slått av (gjennomgang 12.12.2026)
        Kjoring.shared.sett(okt, tog: d.tog)
        guard Innstillinger.shared.liveAktivitet else {
            if !Activity<JobbAktivitet>.activities.isEmpty { Task { await avsluttAlle() } }
            return
        }
        let indeks = okt.oppg.firstIndex { $0.slutt > naa } ?? okt.oppg.count
        let state = JobbAktivitet.ContentState(okt: okt, tog: d.tog, indeks: indeks, folg: folg, kjorer: kjorer)
        // Utløper når oppgaven er ferdig, så systemet tegner på nytt og går videre til neste uten at Jobb er åpen
        let byttes = indeks < okt.oppg.count ? okt.oppg[indeks].slutt : okt.slutt
        let innhold = ActivityContent(state: state, staleDate: byttes)
        let aktive = Activity<JobbAktivitet>.activities
        if let a = aktive.first(where: { $0.attributes.dv == okt.dv }) {
            guard a.content.state != state else { return }
            Task { await a.update(innhold) }
            return
        }
        // Ny økt: avslutt den gamle først
        for a in aktive { Task { await a.end(nil, dismissalPolicy: .immediate) } }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        _ = try? Activity.request(attributes: JobbAktivitet(dv: okt.dv), content: innhold, pushType: nil)
    }

    static func avsluttAlle() async {
        for a in Activity<JobbAktivitet>.activities { await a.end(nil, dismissalPolicy: .immediate) }
    }
}

// MARK: - Apple Watch

/// Sender widgetdataene til Jobb på klokka. Gratis og lokalt (WatchConnectivity), ingen server og ingen KI.
final class JobbKlokkeSynk: NSObject, WCSessionDelegate {
    static let shared = JobbKlokkeSynk()
    private var venter: Data?

    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func send(_ data: Data) {
        guard WCSession.isSupported() else { return }
        venter = data
        sendHvisKlar()
    }

    /// «Slett alt»: tøm klokka også
    func slett() { send(Data()) }

    private func sendHvisKlar() {
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, let data = venter else { return }
        if (try? s.updateApplicationContext(["jobb": data, "tid": Date().timeIntervalSince1970])) != nil { venter = nil }
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        DispatchQueue.main.async {
            if self.venter == nil, let d = JobbWidgetLager.les() { self.venter = d }
            self.sendHvisKlar()
        }
    }
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    func sessionWatchStateDidChange(_ session: WCSession) {
        DispatchQueue.main.async {
            if self.venter == nil, let d = JobbWidgetLager.les() { self.venter = d }
            self.sendHvisKlar()
        }
    }
    /// Klokka ber om det siste
    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        DispatchQueue.main.async { replyHandler(JobbWidgetLager.les().map { ["jobb": $0] } ?? [:]) }
    }
}
