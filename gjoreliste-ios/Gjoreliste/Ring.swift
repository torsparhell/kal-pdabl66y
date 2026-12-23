import AVFoundation
import CallKit
import CoreLocation
import Felles
import UIKit

/// «Ring meg» (Tor 23.12.2026, skisse A): drar Tor hjemmefra uten å ha krysset av en oppgave med `ring`,
/// ringer Gjøreliste ham som et vanlig anrop og leser opp oppgaven. Alt skjer på telefonen: iOS vekker appen når
/// han går ut av ringen rundt hjemmet, CallKit viser anropet, og Apples norske stemme leser (ingen server, ingen kostnad).
/// Hjemmets posisjon ligger i databasen (config «gjoreliste_hjem»), aldri i koden – repoet er offentlig.
@MainActor
final class Ring: NSObject {
    static let shared = Ring()
    private static let omrade = "hjemme"
    private static let sistNokkel = "ringSist"

    private var posisjon: CLLocationManager?
    private var tilbyder: CXProvider?
    private let stemme = AVSpeechSynthesizer()
    private var samtale: UUID?
    private var tekst = ""
    private var svart = false

    /// Må kalles ved oppstart, også når iOS starter appen i bakgrunnen fordi Tor har dratt.
    func koble() {
        guard posisjon == nil else { return }
        let p = CLLocationManager()
        p.delegate = self
        posisjon = p
        let oppsett = CXProviderConfiguration()
        oppsett.supportsVideo = false
        oppsett.maximumCallGroups = 1
        oppsett.maximumCallsPerCallGroup = 1
        oppsett.supportedHandleTypes = [.generic]
        oppsett.includesCallsInRecents = false
        let t = CXProvider(configuration: oppsett)
        t.setDelegate(self, queue: nil)
        tilbyder = t
        stemme.delegate = self
    }

    /// Oppgavene det skal ringes om: merket, åpne og ikke lagt bort fram i tid.
    private var venter: [TaskRow] {
        let s = Store.shared
        return s.tasks.filter { $0.ring == true && s.isOpenIgnoringTime($0) && ($0.snooze ?? "") <= s.today }
    }

    /// Når appen er åpen og lista lastet: be om posisjon hvis noe skal ringes om, og pass på ringen rundt hjemmet.
    func oppdater() async {
        koble()
        guard Store.shared.loggedIn, let p = posisjon, !venter.isEmpty else { return }
        switch p.authorizationStatus {
        case .notDetermined: p.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            p.requestAlwaysAuthorization()
            await passPaa()
        case .authorizedAlways: await passPaa()
        default:
            Store.shared.visFeil("Får ikke ringe deg når du drar hjemmefra: posisjonen er slått av for Gjøreliste.",
                                 kode: "Gjøreliste · posisjon")
        }
    }

    private struct ConfigRad: Decodable { let tekst: String }

    private func passPaa() async {
        guard let p = posisjon, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { return }
        do {
            let rader: [ConfigRad] = try await API.shared.select("config",
                [URLQueryItem(name: "id", value: "eq.gjoreliste_hjem")], felt: "tekst")
            guard let data = rader.first?.tekst.data(using: .utf8) else { return }
            let hjem = try JSONDecoder().decode(Sted.self, from: data)
            let ring = CLCircularRegion(center: CLLocationCoordinate2D(latitude: hjem.lat, longitude: hjem.lon),
                                        radius: max(hjem.radius ?? 150, 100), identifier: Self.omrade)
            ring.notifyOnEntry = false
            ring.notifyOnExit = true
            p.startMonitoring(for: ring)
        } catch where erAvbrutt(error) {
        } catch {
            Store.shared.visFeil("Gjøreliste-databasen: " + norskFeil(error), kode: "Gjøreliste · hjemme")
        }
    }

    /// Tor har gått ut av ringen. Én samtale per avreise (ikke på nytt innen en halvtime).
    private func forlatt() async {
        let sist = UserDefaults.standard.double(forKey: Self.sistNokkel)
        guard Date().timeIntervalSince1970 - sist > 30 * 60 else { return }
        await ringNa(prove: false)
    }

    /// `prove`: prøveanrop bestilt fra chatten (stille push) – ringer også uten noe å si fra om.
    func ringNa(prove: Bool) async {
        koble()
        guard Store.shared.loggedIn, samtale == nil else { return }
        let bakgrunn = UIApplication.shared.beginBackgroundTask()
        defer { UIApplication.shared.endBackgroundTask(bakgrunn) }
        // Fersk liste når nettet rekker det, ellers den som ligger på telefonen. iOS gir knapt ti sekunder.
        let hent = Task { @MainActor in await GjorelisteAppDelegate.hentIBakgrunnen() }
        let frist = Task { @MainActor in try? await Task.sleep(for: .seconds(6)) }
        await withTaskGroup(of: Void.self) { g in
            g.addTask { await hent.value }
            g.addTask { await frist.value }
            await g.next()
            frist.cancel()
            g.cancelAll()
        }
        let liste = venter
        guard prove || !liste.isEmpty, let tilbyder, samtale == nil else { return }
        let id = UUID()
        samtale = id
        svart = false
        tekst = Self.opplest(liste)
        let anrop = CXCallUpdate()
        anrop.remoteHandle = CXHandle(type: .generic, value: "Gjøreliste")
        anrop.localizedCallerName = liste.first?.t ?? "Prøveanrop"
        anrop.hasVideo = false
        anrop.supportsDTMF = false
        anrop.supportsHolding = false
        anrop.supportsGrouping = false
        anrop.supportsUngrouping = false
        do {
            try await tilbyder.reportNewIncomingCall(with: id, update: anrop)
        } catch {
            samtale = nil
            // Fokus eller «Ikke forstyrr» er Tors eget valg, ikke en feil
            if (error as? CXErrorCodeIncomingCallError)?.code != .filteredByDoNotDisturb {
                Store.shared.visFeil("Telefonsamtalen kunne ikke startes: " + norskFeil(error), kode: "Gjøreliste · ring")
            }
            return
        }
        if !prove { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Self.sistNokkel) }
        // Ikke svart etter 45 sekunder: legg på
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(45))
            if samtale == id, !svart { avslutt(id, grunn: .unanswered) }
        }
    }

    private static func opplest(_ liste: [TaskRow]) -> String {
        func setning(_ t: TaskRow) -> String {
            var s = t.t.lowercased().hasPrefix("husk") ? t.t : "Husk: " + t.t
            if !s.hasSuffix(".") { s += "." }
            if let hvem = t.src?.compactMap({ $0.who }).first?.split(separator: " ").first {
                s += " \(hvem) ba deg om det."
            }
            return s
        }
        if liste.isEmpty { return "Dette er et prøveanrop fra Gjøreliste. Alt virker." }
        if liste.count == 1 { return setning(liste[0]) }
        return "Du har \(liste.count) ting før du drar. " + liste.map(setning).joined(separator: " ")
    }

    private func avslutt(_ id: UUID, grunn: CXCallEndedReason) {
        guard samtale == id else { return }
        samtale = nil
        tilbyder?.reportCall(with: id, endedAt: Date(), reason: grunn)
    }

    private func les() {
        let y = AVSpeechUtterance(string: tekst)
        y.voice = AVSpeechSynthesisVoice(language: "nb-NO")
        y.preUtteranceDelay = 0.6
        stemme.speak(y)
    }

    private func ferdigLest() async {
        try? await Task.sleep(for: .seconds(3))
        if let samtale, !stemme.isSpeaking { avslutt(samtale, grunn: .remoteEnded) }
    }
}

extension Ring: @preconcurrency CLLocationManagerDelegate {
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        if s == .authorizedWhenInUse || s == .authorizedAlways { Task { await oppdater() } }
    }

    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard region.identifier == Self.omrade else { return }
        Task { await forlatt() }
    }

    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        Store.shared.visFeil("Får ikke passet på når du drar hjemmefra: " + norskFeil(error), kode: "Gjøreliste · hjemme")
    }
}

extension Ring: @preconcurrency CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        samtale = nil
        stemme.stopSpeaking(at: .immediate)
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        svart = true
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        samtale = nil
        stemme.stopSpeaking(at: .immediate)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        les()
    }
}

extension Ring: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in await Ring.shared.ferdigLest() }
    }
}
