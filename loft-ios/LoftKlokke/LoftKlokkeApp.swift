import CoreMotion
import HealthKit
import SwiftUI
import WatchConnectivity
import WatchKit

/// Løft på Apple Watch (15.12.2026, skisse v2 skjerm 3): sett og vekt, reps telt av klokka, puls,
/// og dobbeltknip = sett ferdig (som Liftin'). Klokka kjører en styrkeøkt i Helse, så pulsen måles hele tiden
/// og økta teller i aktivitetsringene. iPhonen er sjefen: den sender øvelse, vekt og hvile, klokka sender puls og sett.
@main
struct LoftKlokkeApp: App {
    @WKApplicationDelegateAdaptor var delegat: Delegat
    @StateObject private var okt = KlokkeOkt.delt

    var body: some Scene {
        WindowGroup {
            KlokkeSkjerm().environmentObject(okt).tint(Color(red: 1, green: 0.478, blue: 0.102))
        }
    }
}

final class Delegat: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() { Task { @MainActor in KlokkeOkt.delt.koble() } }

    /// iPhonen starter økta på klokka (HKHealthStore.startWatchApp) når en økt starter i appen.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { @MainActor in KlokkeOkt.delt.startTrening() }
    }
}

@MainActor
final class KlokkeOkt: NSObject, ObservableObject, WCSessionDelegate, HKLiveWorkoutBuilderDelegate, HKWorkoutSessionDelegate {
    static let delt = KlokkeOkt()

    @Published var ovelse = ""
    @Published var kg = 0.0
    @Published var planReps = 0
    @Published var sett = 0
    @Published var av = 0
    @Published var hvileSlutt: Date? { didSet { if hvileSlutt != oldValue { hvilTelling() } } }
    @Published var puls: Int?
    @Published var telt = 0
    @Published var trener = false
    @Published var harOkt = false

    private let helse = HKHealthStore()
    private var okt: HKWorkoutSession?
    private var bygger: HKLiveWorkoutBuilder?
    private let bevegelse = CMMotionManager()
    private var sistSendtPuls = Date.distantPast
    private var forrigeVarslet: Date?

    // Repteller: topper i bevegelsen langs tyngdekraften
    private var glatt = 0.0
    private var overTerskel = false
    private var sisteTopp = Date.distantPast

    func koble() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    // MARK: Trening i Helse (puls)

    func startTrening() {
        guard okt == nil else { return }
        let typer: Set<HKObjectType> = [HKQuantityType(.heartRate)]
        helse.requestAuthorization(toShare: [HKObjectType.workoutType()], read: typer) { ok, _ in
            Task { @MainActor in if ok { self.startOkt() } }
        }
    }

    private func startOkt() {
        let k = HKWorkoutConfiguration()
        k.activityType = .traditionalStrengthTraining
        k.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: helse, configuration: k)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: helse, workoutConfiguration: k)
            s.delegate = self
            b.delegate = self
            okt = s; bygger = b
            s.startActivity(with: Date())
            b.beginCollection(withStart: Date()) { _, _ in }
            trener = true
            startTelling()
        } catch {
            trener = false
        }
    }

    func stoppTrening() {
        bevegelse.stopDeviceMotionUpdates()
        tellingVenter?.cancel(); tellingVenter = nil
        okt?.end()
        // Akkurat denne økta avsluttes: «Tilbake til økta» kan ha startet en ny før svaret kommer
        let b = bygger
        b?.endCollection(withEnd: Date()) { _, _ in b?.finishWorkout { _, _ in } }
        okt = nil; bygger = nil; puls = nil
        trener = false
    }

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hr = HKQuantityType(.heartRate)
        guard collectedTypes.contains(hr),
              let v = workoutBuilder.statistics(for: hr)?.mostRecentQuantity()?.doubleValue(for: HKUnit.count().unitDivided(by: .minute())) else { return }
        Task { @MainActor in self.nyPuls(v) }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState, from fromState: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.trener = false; self.okt = nil }
    }

    private func nyPuls(_ v: Double) {
        puls = Int(v.rounded())
        guard Date().timeIntervalSince(sistSendtPuls) > 4 else { return }
        sistSendtPuls = Date()
        send(["type": "puls", "bpm": v])
    }

    // MARK: Telling av reps (et forsøk – du kan alltid rette tallet med stemmen eller på telefonen)

    private func startTelling() {
        guard bevegelse.isDeviceMotionAvailable else { return }
        bevegelse.deviceMotionUpdateInterval = 1.0 / 50
        bevegelse.startDeviceMotionUpdates(to: .main) { [weak self] m, _ in
            guard let m else { return }
            MainActor.assumeIsolated { self?.nyBevegelse(m) }
        }
    }

    /// Bevegelsen leses ikke i hvilen – der telles det uansett ikke (yt-loft-1: 50 målinger i sekundet gjennom hele økta)
    private var tellingVenter: Task<Void, Never>?
    private func hvilTelling() {
        tellingVenter?.cancel(); tellingVenter = nil
        guard trener else { return }
        if let slutt = hvileSlutt, slutt > Date() {
            bevegelse.stopDeviceMotionUpdates()
            tellingVenter = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(0, slutt.timeIntervalSinceNow)))
                guard !Task.isCancelled, let self, self.trener else { return }
                self.sjekkHvile(Date())   // også når skjermen er dempet og ikke tegnes hvert sekund
                self.startTelling()
            }
        } else if !bevegelse.isDeviceMotionActive {
            startTelling()
        }
    }

    private func nyBevegelse(_ m: CMDeviceMotion) {
        guard hvileSlutt == nil || Date() >= hvileSlutt! else { return }
        let a = m.userAcceleration, g = m.gravity
        let langsTyngde = a.x * g.x + a.y * g.y + a.z * g.z
        glatt = glatt * 0.8 + langsTyngde * 0.2
        let terskel = 0.18
        if !overTerskel, abs(glatt) > terskel, Date().timeIntervalSince(sisteTopp) > 0.9 {
            overTerskel = true
            sisteTopp = Date()
            telt += 1
        } else if overTerskel, abs(glatt) < terskel * 0.4 {
            overTerskel = false
        }
    }

    // MARK: Handlinger

    func settFerdig() {
        let reps = telt > 0 ? telt : planReps
        send(["type": "sett", "reps": reps, "telt": telt > 0, "id": UUID().uuidString, "tid": Date().timeIntervalSince1970])
        telt = 0
        WKInterfaceDevice.current().play(.success)
    }

    func neste() { send(["type": "neste", "id": UUID().uuidString, "tid": Date().timeIntervalSince1970]) }

    /// Når hvilen er over, tapper klokka deg (iPhonen bestemmer tiden, også ut fra pulsen).
    func sjekkHvile(_ naa: Date) {
        guard let slutt = hvileSlutt, naa >= slutt, forrigeVarslet != slutt else { return }
        forrigeVarslet = slutt
        telt = 0
        WKInterfaceDevice.current().play(.notification)
    }

    // MARK: WatchConnectivity

    private func send(_ melding: [String: Any]) {
        let s = WCSession.default
        guard s.activationState == .activated else { return }
        if s.isReachable {
            s.sendMessage(melding, replyHandler: nil) { _ in
                // Gammel puls skal ikke komme i kø og avslutte en senere hvile
                if melding["type"] as? String != "puls" { s.transferUserInfo(melding) }
            }
        } else if melding["type"] as? String != "puls" {
            s.transferUserInfo(melding)
        }
    }

    private func motta(_ d: [String: Any]) {
        harOkt = d["aktiv"] as? Bool ?? false
        let nySett = d["sett"] as? Int ?? 0, nyOvelse = d["ovelse"] as? String ?? ""
        // Haket av på telefonen eller med stemmen: tellingen gjaldt settet som er ferdig
        if nySett != sett || nyOvelse != ovelse { telt = 0 }
        ovelse = nyOvelse
        kg = d["kg"] as? Double ?? 0
        planReps = d["reps"] as? Int ?? 0
        sett = nySett
        av = d["av"] as? Int ?? 0
        let nyHvile = (d["hvileSlutt"] as? Double).map { Date(timeIntervalSince1970: $0) }
        // Telefonen rydder bort hvilen i det den er over, ofte før klokka har rukket å si fra (ko-loft-15)
        if nyHvile == nil, harOkt, let gammel = hvileSlutt, Date() >= gammel.addingTimeInterval(-1) { sjekkHvile(max(Date(), gammel)) }
        hvileSlutt = nyHvile
        if !harOkt, trener { stoppTrening() }
    }

    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        let ctx = session.receivedApplicationContext
        Task { @MainActor in if !ctx.isEmpty { self.motta(ctx) } }
    }
    nonisolated func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in self.motta(applicationContext) }
    }
    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in self.motta(message) }
    }
}

struct KlokkeSkjerm: View {
    @EnvironmentObject var okt: KlokkeOkt

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { tl in
                let hviler = okt.hvileSlutt.map { tl.date < $0 } ?? false
                VStack(spacing: 4) {
                    if !okt.harOkt {
                        ContentUnavailableView {
                            Label("Start økta på iPhonen", systemImage: "iphone")
                        } description: {
                            Text("Klokka følger med av seg selv når økta starter.")
                        }
                    } else {
                        Text(okt.ovelse).font(.headline).multilineTextAlignment(.center)
                        Text("sett \(okt.sett) av \(okt.av) · \(kg(okt.kg)) kg").font(.footnote).foregroundStyle(.secondary)
                        if hviler, let slutt = okt.hvileSlutt {
                            Text(slutt, style: .timer)
                                .font(.system(.title, design: .rounded).weight(.bold))
                                .foregroundStyle(Color(red: 0.204, green: 0.878, blue: 0.631))
                            Text("hvile").font(.footnote).foregroundStyle(.secondary)
                        } else {
                            Text("\(okt.telt > 0 ? okt.telt : okt.planReps)")
                                .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                                .foregroundStyle(.tint)
                                .contentTransition(.numericText())
                            Text(okt.telt > 0 ? "reps telt" : "reps").font(.footnote).foregroundStyle(.secondary)
                        }
                        if let p = okt.puls {
                            Label("\(p)", systemImage: "heart.fill").font(.footnote)
                                .foregroundStyle(Color(red: 0.204, green: 0.878, blue: 0.631))
                        }
                        Button { okt.settFerdig() } label: { HStack(spacing: 6) { Image(systemName: "checkmark"); Text("Sett ferdig") }.fixedSize() }
                            .buttonStyle(.borderedProminent)
                            .handGestureShortcut(.primaryAction)
                    }
                }
                .onChange(of: tl.date) { _, naa in okt.sjekkHvile(naa) }
            }
            .toolbar {
                if okt.harOkt {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { okt.neste() } label: { Label("Neste øvelse", systemImage: "forward.end") }
                    }
                    if !okt.trener {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { okt.startTrening() } label: { Label("Mål puls", systemImage: "heart") }
                        }
                    }
                }
            }
        }
    }

    private func kg(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v).replacingOccurrences(of: ".", with: ",")
    }
}
