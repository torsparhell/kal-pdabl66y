import AVFoundation
import CallKit
import CoreLocation
import Felles
import Speech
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
    private var oppgaver: [TaskRow] = []
    private var praten: Task<Void, Never>?
    private var lestFerdig: CheckedContinuation<Void, Never>?
    private let lytter = Lytter()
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
        await Lytter.beOmLov()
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
        oppgaver = liste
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

    private static func opplest(_ t: TaskRow) -> String {
        var s = t.t.lowercased().hasPrefix("husk") ? t.t : "Husk: " + t.t
        if !s.hasSuffix(".") { s += "." }
        if let hvem = t.src?.compactMap({ $0.who }).first?.split(separator: " ").first {
            s += " \(hvem) ba deg om det."
        }
        return s
    }

    private func avslutt(_ id: UUID, grunn: CXCallEndedReason) {
        guard samtale == id else { return }
        samtale = nil
        stopp()
        tilbyder?.reportCall(with: id, endedAt: Date(), reason: grunn)
    }

    private func stopp() {
        praten?.cancel()
        praten = nil
        lytter.stopp()
        stemme.stopSpeaking(at: .immediate)
        ferdigLest()
    }

    private func si(_ tekst: String) async {
        guard !Task.isCancelled else { return }
        let y = AVSpeechUtterance(string: tekst)
        y.voice = AVSpeechSynthesisVoice(language: "nb-NO")
        await withCheckedContinuation { c in
            lestFerdig = c
            stemme.speak(y)
        }
    }

    private func ferdigLest() {
        lestFerdig?.resume()
        lestFerdig = nil
    }

    /// Selve samtalen (Tor 23.12.2026, «svar i samtalen»): les en oppgave, hør etter «gjort» eller «ikke nå», neste.
    private func samtalen(_ id: UUID) async {
        try? await Task.sleep(for: .milliseconds(600))
        let kanLytte = Lytter.harLov
        if oppgaver.isEmpty {
            await si("Dette er et prøveanrop fra Gjøreliste." + (kanLytte ? " Si gjort eller ikke nå." : ""))
            if kanLytte {
                switch await lytter.vent() {
                case .gjort: await si("Jeg hørte gjort. Alt virker.")
                case .ikkeNaa: await si("Jeg hørte ikke nå. Alt virker.")
                case nil: await si("Jeg hørte ikke noe svar.")
                }
            }
        } else {
            if oppgaver.count > 1 { await si("Du har \(oppgaver.count) ting før du drar.") }
            for t in oppgaver {
                guard !Task.isCancelled, samtale == id else { return }
                await si(Self.opplest(t) + (kanLytte ? " Si gjort eller ikke nå." : ""))
                guard kanLytte, !Task.isCancelled else { continue }
                let svar = await lytter.vent()
                guard !Task.isCancelled, samtale == id else { return }
                switch svar {
                case .gjort:
                    await Store.shared.complete(t)
                    await Store.shared.ventPaKo()
                    await si("Krysset av.")
                case .ikkeNaa:
                    await Store.shared.ikkeNaa(t)
                    await Store.shared.ventPaKo()
                    await si("Lagt bort.")
                case nil:
                    await si("Den blir stående.")
                }
            }
            await si("God tur.")
        }
        guard !Task.isCancelled else { return }
        try? await Task.sleep(for: .seconds(1))
        avslutt(id, grunn: .remoteEnded)
    }
}

enum RingSvar { case gjort, ikkeNaa }

/// Hører etter svaret i samtalen. Talegjenkjenningen går på telefonen når den kan.
@MainActor
final class Lytter {
    private let motor = AVAudioEngine()
    private var oppgave: SFSpeechRecognitionTask?
    private var forespoersel: SFSpeechAudioBufferRecognitionRequest?
    private var venter: CheckedContinuation<RingSvar?, Never>?
    private var runde = 0

    static var harLov: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized && AVAudioApplication.shared.recordPermission == .granted
    }

    /// Spørres mens appen er åpen – iOS kan ikke spørre midt i en samtale.
    static func beOmLov() async {
        if AVAudioApplication.shared.recordPermission == .undetermined { _ = await AVAudioApplication.requestRecordPermission() }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined { await beOmTale() }
    }

    private nonisolated static func beOmTale() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            SFSpeechRecognizer.requestAuthorization { _ in c.resume() }
        }
    }

    /// «Ikke nå» og «gjort». «Ikke gjort» og «ikke ferdig» krysser aldri av.
    nonisolated static func tolk(_ hort: String) -> RingSvar? {
        let ord = hort.lowercased().split { !$0.isLetter }.map(String.init)
        if ord.joined(separator: " ").contains("ikke nå") { return .ikkeNaa }
        if ord.contains("ikke") { return nil }
        return ord.contains("gjort") || ord.contains("ferdig") ? .gjort : nil
    }

    func vent(sekunder: Int = 8) async -> RingSvar? {
        guard let gjenkjenner = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), gjenkjenner.isAvailable else { return nil }
        let inn = motor.inputNode
        let format = inn.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return nil }
        let f = SFSpeechAudioBufferRecognitionRequest()
        f.shouldReportPartialResults = true
        f.requiresOnDeviceRecognition = gjenkjenner.supportsOnDeviceRecognition
        forespoersel = f
        Self.tapp(inn, format: format, til: f)
        motor.prepare()
        do { try motor.start() } catch { stopp(); return nil }
        runde += 1
        let denne = runde
        return await withCheckedContinuation { c in
            venter = c
            oppgave = Self.start(gjenkjenner, f) { hort in
                Task { @MainActor [weak self] in
                    if let svar = Self.tolk(hort) { self?.svar(svar, runde: denne) }
                }
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(sekunder))
                self?.svar(nil, runde: denne)
            }
        }
    }

    private nonisolated static func tapp(_ node: AVAudioInputNode, format: AVAudioFormat, til f: SFSpeechAudioBufferRecognitionRequest) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in f.append(buffer) }
    }

    private nonisolated static func start(_ g: SFSpeechRecognizer, _ f: SFSpeechAudioBufferRecognitionRequest,
                                          hort: @escaping @Sendable (String) -> Void) -> SFSpeechRecognitionTask {
        g.recognitionTask(with: f) { resultat, _ in
            if let r = resultat { hort(r.bestTranscription.formattedString) }
        }
    }

    private func svar(_ s: RingSvar?, runde r: Int) {
        guard r == runde, let c = venter else { return }
        venter = nil
        rydd()
        c.resume(returning: s)
    }

    private func rydd() {
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        forespoersel?.endAudio()
        forespoersel = nil
        oppgave?.cancel()
        oppgave = nil
    }

    func stopp() {
        if venter != nil { svar(nil, runde: runde) } else if forespoersel != nil { rydd() }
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
        stopp()
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        svart = true
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat)
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        samtale = nil
        stopp()
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        guard let id = samtale, praten == nil else { return }
        praten = Task { await samtalen(id) }
    }
}

extension Ring: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in Ring.shared.ferdigLest() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in Ring.shared.ferdigLest() }
    }
}
