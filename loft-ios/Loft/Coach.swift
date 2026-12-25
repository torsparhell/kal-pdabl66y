import Felles
import AVFoundation
import Foundation
import Speech
import UIKit

/// Den lyttende coachen. Lytter hele økta (AirPods eller telefonen), gjør tale om til tekst PÅ TELEFONEN (gratis),
/// logger enkle sett selv («80 kilo 8», «8 til»), og sender bare det som trenger tolking til Claude (loft-coach, prat):
/// humør, energi, usikkerhet, smerte, «det går tungt». Svaret leses opp med norsk stemme; Spotify dempes mens den snakker.
@MainActor
final class Coach: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let delt = Coach()

    enum Tilstand: Equatable { case av, lytter, tenker, snakker }
    @Published var tilstand: Tilstand = .av { didSet { if let lager { LiveAktivitet.oppdater(lager) } } }
    @Published var hort = ""
    @Published var sisteSvar: String?
    @Published var hindring: String?
    var hvileVarslet = false

    /// Settes ved oppstart (LoftApp), ikke bare når en økt starter: ble appen lukket midt i økta, var coachen ellers døv
    /// når Tor slo den på igjen (ko-loft-02).
    weak var lager: Lager?
    private let motor = AVAudioEngine()
    private let gjenkjenner = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO"))
    private var oppgave: SFSpeechRecognitionTask?
    private let mottaker = Mottaker()
    private let stemme = AVSpeechSynthesizer()
    private var sistEndret = Date()
    private var oppgaveStart = Date()
    private var vakt: Timer?
    private var venterPaaSvar = false
    private var ko: [String] = []
    private var motorForsok = 0
    /// Telefonsamtale eller lignende: mikrofonen prøves igjen når den er over, ikke underveis
    private var avbrutt = false
    private var sistMotorForsok = Date.distantPast

    /// Lydbufferne kommer på lydtråden; dette er det eneste de rører.
    final class Mottaker: @unchecked Sendable {
        private let las = NSLock()
        private var req: SFSpeechAudioBufferRecognitionRequest?
        func sett(_ r: SFSpeechAudioBufferRecognitionRequest?) { las.lock(); req = r; las.unlock() }
        func legg(_ b: AVAudioPCMBuffer) { las.lock(); req?.append(b); las.unlock() }
    }

    override init() {
        super.init()
        stemme.delegate = self
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: motor, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.startMotorPaaNytt() }
        }
        NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            let type = (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).flatMap { AVAudioSession.InterruptionType(rawValue: $0) }
            Task { @MainActor in
                if type == .began { self?.avbrutt = true }
                if type == .ended { self?.avbrutt = false; self?.startMotorPaaNytt() }
            }
        }
    }

    // MARK: Start og stopp

    func start(lager: Lager, apning: String?) {
        self.lager = lager
        Task {
            await startLytting()
            if let apning, !apning.isEmpty { si(apning) }
        }
    }

    func veksle() {
        if tilstand == .av { Task { await startLytting() } } else { stopp() }
    }

    func startLytting() async {
        if Skjermtest.paa { return }
        guard tilstand == .av else { return }
        guard oktPagar else { return }
        let tale = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
        guard tale == .authorized else {
            hindring = "Coachen får ikke lov til å gjøre tale om til tekst. Slå på Talegjenkjenning for Løft i iPhone-innstillingene under Personvern."
            return
        }
        guard await AVAudioApplication.requestRecordPermission() else {
            hindring = "Coachen får ikke bruke mikrofonen. Slå på Mikrofon for Løft i iPhone-innstillingene under Personvern."
            return
        }
        guard gjenkjenner?.isAvailable == true else {
            hindring = "Talegjenkjenning på norsk er ikke tilgjengelig akkurat nå."
            return
        }
        hindring = nil
        // Økta kan være avsluttet mens vi ventet på tillatelsen: coachen lytter aldri utenfor økta (DESIGN.md)
        guard tilstand == .av, oktPagar else { return }
        do {
            try lydOppsett(dempAndre: false)
            try startMotor()
            nyGjenkjenning()
            tilstand = .lytter
            vakt?.invalidate()
            vakt = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.sjekk() }
            }
        } catch {
            hindring = "Klarte ikke å starte mikrofonen (\((error as NSError).code))."
            Feillogg.logg("coach-start", error.localizedDescription)
        }
    }

    private var oktPagar: Bool { lager?.aktiv.map { $0.slutt == nil } ?? false }

    func stopp() {
        vakt?.invalidate(); vakt = nil
        ko = []; motorForsok = 0; avbrutt = false
        // Stemmen melder «avbrutt» etterpå (ferdigMedTale). Før satte den tilstanden tilbake til «Lytter» med mikrofonen
        // av, og da startet ikke coachen i neste økt (ko-loft-01).
        tilstandEtterTale = .av
        generasjon += 1
        oppgave?.cancel(); oppgave = nil
        mottaker.sett(nil)
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        stemme.stopSpeaking(at: .immediate)
        tilstand = .av
        hort = ""
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func lydOppsett(dempAndre: Bool) throws {
        var valg: AVAudioSession.CategoryOptions = [.mixWithOthers, .allowBluetoothA2DP, .allowBluetoothHFP, .defaultToSpeaker]
        if #available(iOS 26.0, *) { valg.insert(.bluetoothHighQualityRecording) }
        if dempAndre { valg.insert(.duckOthers) }
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playAndRecord, mode: .default, options: valg)
        try s.setActive(true)
    }

    private func startMotor() throws {
        let inn = motor.inputNode
        inn.removeTap(onBus: 0)
        let format = inn.outputFormat(forBus: 0)
        // Uten inngang (f.eks. midt i en telefonsamtale) er formatet tomt, og installTap ville krasjet appen
        guard format.sampleRate > 0, format.channelCount > 0 else { throw NSError(domain: "Løft.mikrofon", code: 1) }
        let m = mottaker
        inn.installTap(onBus: 0, bufferSize: 1024, format: format) { buf, _ in m.legg(buf) }
        motor.prepare()
        try motor.start()
    }

    private func startMotorPaaNytt() {
        guard tilstand != .av, !avbrutt else { return }
        sistMotorForsok = Date()
        do {
            try lydOppsett(dempAndre: tilstand == .snakker)
            try startMotor()
            motorForsok = 0
        } catch {
            // Prøves igjen av vakta (sjekk). Går det fortsatt ikke, sier coachen fra i stedet for å stå på «Lytter» uten å høre.
            motorForsok += 1
            guard motorForsok >= 20 else { return }
            Feillogg.logg("coach-mikrofon", error.localizedDescription)
            stopp()
            hindring = "Klarte ikke å starte mikrofonen (\((error as NSError).code))."
            return
        }
        if tilstand == .lytter { nyGjenkjenning() }
    }

    private var generasjon = 0

    private func nyGjenkjenning() {
        generasjon += 1
        let gen = generasjon
        oppgave?.cancel()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.taskHint = .dictation
        if gjenkjenner?.supportsOnDeviceRecognition == true { req.requiresOnDeviceRecognition = true }
        req.contextualStrings = ["kilo", "reps", "sett", "neste", "ferdig", "pause", "coach"] + (lager?.aktiv?.ovelser.map(\.navn) ?? [])
        mottaker.sett(req)
        oppgaveStart = Date()
        hort = ""
        oppgave = gjenkjenner?.recognitionTask(with: req) { [weak self] res, err in
            let tekst = res?.bestTranscription.formattedString
            let ferdig = res?.isFinal ?? false
            Task { @MainActor in
                guard let self, gen == self.generasjon, self.tilstand == .lytter || self.tilstand == .tenker else { return }
                if let tekst, tekst != self.hort { self.hort = tekst; self.sistEndret = Date() }
                if ferdig || err != nil {
                    let t = self.hort
                    // Feiler gjenkjenningen med en gang, ventes det litt – ellers startes den på nytt i en tett løkke
                    if err != nil, t.isEmpty, Date().timeIntervalSince(self.oppgaveStart) < 1 {
                        try? await Task.sleep(for: .seconds(1))
                        guard gen == self.generasjon, self.tilstand == .lytter || self.tilstand == .tenker else { return }
                    }
                    self.nyGjenkjenning()
                    if !t.isEmpty { self.handter(t) }
                }
            }
        }
    }

    /// Hvert 0,3 s: en pause på 1,3 s etter at han snakket = en ferdig ytring. Gjenkjenningen startes på nytt
    /// før Apples grense på ca. ett minutt. Sier også fra når hvilen er over.
    private func sjekk() {
        // Stoppet mikrofonen (samtale, bytte av ørepropper), prøves den igjen hvert tredje sekund
        if tilstand == .lytter, !avbrutt, !motor.isRunning, Date().timeIntervalSince(sistMotorForsok) > 3 { startMotorPaaNytt() }
        if tilstand == .lytter || tilstand == .tenker {
            if !hort.isEmpty && Date().timeIntervalSince(sistEndret) > 1.3 {
                let t = hort
                nyGjenkjenning()
                handter(t)
            } else if hort.isEmpty && Date().timeIntervalSince(oppgaveStart) > 50 {
                nyGjenkjenning()
            }
        }
        if let slutt = lager?.hvileSlutt, Date() >= slutt, !hvileVarslet {
            hvileVarslet = true
            lager?.hvileSlutt = nil
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if tilstand != .av, let o = lager?.aktiv?.aktivOvelse, let s = o.nesteSett {
                si("Klar. \(o.navn), \(Format.kg(s.kg)) kilo, \(s.reps) reps.")
            }
        }
    }

    // MARK: Tolking

    private func handter(_ tekst: String) {
        guard let lager, lager.aktiv != nil else { return }
        switch Tolk.lokal(tekst) {
        case .sett(let kg, let reps):
            lager.fullforSett(kg: kg, reps: reps)
            let s = lager.aktiv?.alleFerdigeSett.last
            si("Notert. \(Format.kg(s?.kg ?? 0)) ganger \(s?.reps ?? reps).\(lager.nyRekord != nil ? " Ny rekord!" : "")")
        case .neste:
            if let o = lager.aktiv, let i = o.ovelser.indices.first(where: { $0 > o.aktiv && !o.ovelser[$0].erFerdig }) {
                lager.velgOvelse(i)
                si("Neste: \(o.ovelser[i].navn).")
            }
        case .ferdig:
            lager.visOkt = true      // «Økt ferdig» ligger over økta: var den lukket, skjedde ingenting før han åpnet den
            lager.visFerdig = true
            si("Bra jobba. Fortell meg gjerne hvordan det føltes.")
        case .stille:
            stopp()
        case .musikk(let h):
            Task {
                switch h {
                case "neste": await Spotify.delt.neste()
                case "spill": await Spotify.delt.spill()
                default: await Spotify.delt.pause()
                }
            }
        case .ingenting:
            break
        case .prat:
            send(tekst)
        }
    }

    private func send(_ tekst: String) {
        if venterPaaSvar { ko.append(tekst); return }
        guard let lager, let o = lager.aktiv else { return }
        venterPaaSvar = true
        // Er coachen av (Usikker/Opptatt uten mikrofon), skal den ikke se ut som den lytter etterpå
        let varAv = tilstand == .av || (tilstand == .snakker && tilstandEtterTale == .av)
        if !varAv { tilstand = .tenker }
        let start = o.start
        let igjen = (o.dagsform?.minutter).map { max(0, $0 - Int(Date().timeIntervalSince(start) / 60)) }
        let okt: [String: Any] = [
            "navn": o.navn,
            "na": o.aktivOvelse?.navn ?? "",
            "ovelser": o.ovelser.map { ov in
                ["navn": ov.navn, "ferdig": ov.ferdigeSett.map { "\(Format.kg($0.kg))x\($0.reps)" },
                 "igjen": ov.sett.filter { !$0.ferdig }.map { "\(Format.kg($0.kg))x\($0.reps)" }, "hvile": ov.mal.hvileSek]
            },
        ]
        let body: [String: Any] = [
            "handling": "prat", "sagt": tekst, "okt": okt,
            "minutter": Int(Date().timeIntervalSince(start) / 60), "igjen": igjen.map { $0 as Any } ?? NSNull(),
            "humorlogg": o.humor.compactMap(\.ord), "profil": lager.profil.notater,
            "puls": lager.puls.map { Int($0) as Any } ?? NSNull(),
        ]
        Task {
            defer {
                venterPaaSvar = false
                if tilstand == .tenker { tilstand = .lytter }
                if !ko.isEmpty { send(ko.removeFirst()) }
            }
            do {
                let svar = try await API.coach(body, som: CoachSvar.self, tidsfrist: 25)
                // Er økta ferdig, forkastet eller en ny startet mens coachen tenkte, gjelder ikke svaret lenger
                guard svar.tilMeg, lager.aktiv?.id == o.id, lager.aktiv?.slutt == nil else { return }
                if let h = svar.humor {
                    lager.endreAktiv { $0.humor.append(Humor(energi: h.energi, stemning: h.stemning, trygghet: h.trygghet, ord: h.ord)) }
                }
                for l in svar.logg ?? [] { lager.fullforSett(kg: l.kg, reps: l.reps, ovelse: l.ovelse) }
                if let e = svar.endringer, !e.isEmpty { lager.bruk(e) }
                if !svar.si.isEmpty {
                    sisteSvar = svar.si
                    if varAv || tilstand != .av { si(svar.si) }   // slått av imens («coach stille»): vis svaret, ikke snakk
                }
            } catch {
                // Det han sa logges aldri ordrett (kan være om smerte) – bare lengden (gk 21.12.2026).
                Feillogg.logg("coach-prat", error.localizedDescription, detaljer: ["tegn": "\(tekst.count)"])
                if oktPagar, varAv || tilstand != .av { si("Jeg fikk ikke kontakt akkurat nå. Fortsett som planlagt.") }
            }
        }
    }

    /// Spør coachen med tekst fra en knapp (Usikker, Opptatt).
    func spor(_ tekst: String) {
        if tilstand == .av { Task { await startLytting(); send(tekst) } } else { send(tekst) }
    }

    // MARK: Snakke

    func si(_ tekst: String) {
        guard !tekst.isEmpty else { return }
        sisteSvar = tekst
        let ytring = AVSpeechUtterance(string: tekst)
        ytring.voice = AVSpeechSynthesisVoice(language: "nb-NO")
        ytring.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        generasjon += 1
        oppgave?.cancel(); oppgave = nil
        mottaker.sett(nil)
        if tilstand != .snakker { tilstandEtterTale = tilstand == .av ? .av : .lytter }
        try? lydOppsett(dempAndre: true)
        tilstand = .snakker
        stemme.speak(ytring)
    }

    private var tilstandEtterTale: Tilstand = .lytter

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.ferdigMedTale() }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.ferdigMedTale() }
    }

    private func ferdigMedTale() {
        guard !stemme.isSpeaking, tilstand != .av else { return }   // stoppet imens: stopp() har ryddet
        if tilstandEtterTale == .av {
            guard tilstand == .snakker || tilstand == .tenker else { return }   // startet på nytt imens
            tilstand = .av
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            return
        }
        try? lydOppsett(dempAndre: false)
        tilstand = .lytter
        nyGjenkjenning()
    }
}
