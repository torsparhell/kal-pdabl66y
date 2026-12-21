import Foundation
import AVFoundation
import Speech
import Observation

/// Live-tekst under opptak (Tor 10.12.2026: «ingenting av dette kom live»).
/// Apples talegjenkjenning på enheten lytter på mikrofonen ved siden av opptaket og skriver ordene fortløpende.
/// Den ferdige teksten kommer fortsatt fra taletjenesten Tor har valgt (Gemini/OpenAI/Apple) per bit på 30 s;
/// når en bit er ferdig, tas live-teksten for den tiden bort, så det ikke står dobbelt.
@MainActor @Observable
final class LiveTale {
    struct Bit: Identifiable, Hashable { let id = UUID(); var t: Double; var tekst: String; var slutt: Double }

    /// Ferdige live-biter (hver gjenkjenningsrunde er høyst ca. ett minutt) og det som høres akkurat nå
    private(set) var biter: [Bit] = []
    private(set) var naa = ""
    private(set) var aktiv = false
    /// Hvorfor live-tekst ikke virker (vises i opptaket), nil når alt er i orden
    private(set) var problem: String?

    @ObservationIgnored private let motor = AVAudioEngine()
    @ObservationIgnored private var forespørsel: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var oppgave: SFSpeechRecognitionTask?
    /// Runden før byttet holdes i live til den har levert teksten sin
    @ObservationIgnored private var forrigeOppgave: SFSpeechRecognitionTask?
    @ObservationIgnored private var gjenkjenner: SFSpeechRecognizer?
    @ObservationIgnored private var naaStart: Double = 0
    @ObservationIgnored private var klokke: () -> Double = { 0 }
    /// Lydmotoren stoppes av systemet når lydoppsettet endres (hodetelefoner, AirPods, samtale) – da startes den på nytt (gk-mote-1-18)
    @ObservationIgnored private var oppsettVakt: NSObjectProtocol?

    var harTekst: Bool { !naa.isEmpty || !biter.isEmpty }

    func start(klokke: @escaping () -> Double) async {
        guard !aktiv else { return }
        self.klokke = klokke
        problem = nil
        let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { k in
            SFSpeechRecognizer.requestAuthorization { k.resume(returning: $0) }
        }
        guard status == .authorized else { problem = "Live-tekst krever talegjenkjenning. Slå den på i Systeminnstillinger → Personvern."; return }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), r.isAvailable else {
            problem = "Apples live-tekst for norsk er ikke tilgjengelig nå"; return
        }
        gjenkjenner = r
        let inn = motor.inputNode
        let format = inn.outputFormat(forBus: 0)
        guard format.sampleRate > 0 else { problem = "Fant ikke mikrofonen for live-tekst"; return }
        inn.removeTap(onBus: 0)
        Self.lytt(inn, format: format, live: self)
        do {
            motor.prepare()
            try motor.start()
        } catch {
            inn.removeTap(onBus: 0)
            problem = "Live-tekst startet ikke: \(Feiltekst.norsk(error))"   // norsk() lagrer også i app_feil
            return
        }
        aktiv = true
        if oppsettVakt == nil {
            oppsettVakt = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: motor, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.aktiv else { return }
                    let klokke = self.klokke
                    self.stopp()
                    await self.start(klokke: klokke)
                }
            }
        }
        nyRunde()
    }

    func stopp() {
        guard aktiv else { return }
        aktiv = false
        motor.inputNode.removeTap(onBus: 0)
        motor.stop()
        forespørsel?.endAudio()
        oppgave?.cancel()
        oppgave = nil; forespørsel = nil; lydForespørsel = nil
        if !naa.isEmpty { biter.append(Bit(t: naaStart, tekst: naa, slutt: klokke())); naa = "" }
    }

    /// Den ferdige teksten for tiden før `t` er kommet: ta bort live-tekst som er helt dekket av den
    /// (litt overlapp er bedre enn at tekst forsvinner før den ferdige kommer)
    func ferdigTil(_ t: Double) {
        biter.removeAll { $0.slutt <= t + 5 }
    }

    func nullstill() { biter = []; naa = "" }

    @ObservationIgnored nonisolated(unsafe) private var lydForespørsel: SFSpeechAudioBufferRecognitionRequest?

    /// Lukkene lages utenfor hovedtråden, så de kan kalles fra lydtråden og talegjenkjenningen uten å krasje
    nonisolated private static func lytt(_ inn: AVAudioInputNode, format: AVAudioFormat, live: LiveTale) {
        inn.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak live] buffer, _ in
            live?.lydForespørsel?.append(buffer)
        }
    }

    nonisolated private static func gjenkjenn(_ r: SFSpeechRecognizer, _ f: SFSpeechAudioBufferRecognitionRequest,
                                              start: Double, live: LiveTale) -> SFSpeechRecognitionTask {
        r.recognitionTask(with: f) { [weak live] res, err in
            let tekst = res?.bestTranscription.formattedString
            let ferdig = (res?.isFinal ?? false) || err != nil
            Task { @MainActor in live?.svar(tekst, ferdig: ferdig, for: f, start: start) }
        }
    }

    private func svar(_ tekst: String?, ferdig: Bool, for f: SFSpeechAudioBufferRecognitionRequest, start: Double) {
        guard forespørsel === f else {
            // En runde som ble avsluttet ved byttet: ta vare på den ferdige teksten
            if ferdig, let tekst, !tekst.isEmpty { biter.append(Bit(t: start, tekst: tekst, slutt: klokke())); biter.sort { $0.t < $1.t } }
            return
        }
        if let tekst, !tekst.isEmpty { naa = tekst }
        if ferdig {
            if !naa.isEmpty { biter.append(Bit(t: start, tekst: naa, slutt: klokke())) }
            naa = ""
            guard aktiv else { return }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, self.aktiv, self.forespørsel === f else { return }
                self.nyRunde()
            }
        }
    }

    /// Apple gjenkjenner høyst ca. ett minutt om gangen: start en ny runde når den forrige er ferdig
    private func nyRunde() {
        guard aktiv, let r = gjenkjenner else { return }
        let f = SFSpeechAudioBufferRecognitionRequest()
        f.shouldReportPartialResults = true
        f.addsPunctuation = true
        if r.supportsOnDeviceRecognition { f.requiresOnDeviceRecognition = true }
        forespørsel = f
        lydForespørsel = f
        naaStart = klokke()
        forrigeOppgave = oppgave
        oppgave = Self.gjenkjenn(r, f, start: naaStart, live: self)
        // Bytt til en ny runde etter 50 s, så Apples grense på ca. ett minutt aldri nås. Den gamle runden
        // får beskjed om at lyden er slutt og leverer sin ferdige tekst etterpå.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(50))
            guard let self, self.aktiv, self.forespørsel === f else { return }
            if !self.naa.isEmpty { self.naa = "" }
            self.nyRunde()
            f.endAudio()
        }
    }
}
