import AVFoundation
import Foundation
import Speech

/// Et opptak som venter på å bli tekst. Beholdes til det er gjort, også om PC-en sover eller appen lukkes.
struct Ventelyd: Codable, Equatable, Sendable, Identifiable {
    enum Maal: String, Codable, Sendable { case utkast, melding, send }
    var id: String
    var samtale: String
    var navn: String
    var maal: Maal
}

enum Lydfil {
    static let format: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                        AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]

    /// Tjenesten tar ikke m4a. Alt gjøres om til wav, 16 kHz mono.
    static func tilWav(_ inn: URL, ut: URL) throws {
        let a = try AVAudioFile(forReading: inn)
        let til = try AVAudioFile(forWriting: ut, settings: format, commonFormat: .pcmFormatFloat32, interleaved: false)
        guard let om = AVAudioConverter(from: a.processingFormat, to: til.processingFormat) else { throw Vedleggsleser.Feil(tekst: "Lydformatet kan ikke leses her.") }
        var slutt = false
        while true {
            guard let b = AVAudioPCMBuffer(pcmFormat: til.processingFormat, frameCapacity: 16000) else { return }
            var feil: NSError?
            let s = om.convert(to: b, error: &feil) { antall, status in
                guard !slutt, let i = AVAudioPCMBuffer(pcmFormat: a.processingFormat, frameCapacity: antall) else { status.pointee = .endOfStream; return nil }
                do { try a.read(into: i, frameCount: antall) } catch { slutt = true }
                if i.frameLength == 0 { slutt = true; status.pointee = .endOfStream; return nil }
                status.pointee = .haveData
                return i
            }
            if let feil { throw feil }
            if b.frameLength > 0 { try til.write(from: b) }
            if s == .endOfStream || s == .error || (s == .inputRanDry && b.frameLength == 0) { return }
        }
    }
}

/// Opptak til skrivefeltet. Vanligvis skriver enheten det selv med Apples diktering (Tor 27.12.2026).
/// Bare når han velger det, tas lyden opp til talemodellen på PC-en.
@MainActor @Observable
final class Taleopptaker {
    enum Tilstand: Equatable { case av, tarOpp, ingenTilgang }
    private(set) var tilstand = Tilstand.av
    /// 0–1, til bølgen
    private(set) var nivaa = 0.0
    private(set) var startet: Date?
    /// Opptaket går til PC-ens talemodell
    private(set) var tilPC = false
    @ObservationIgnored private var opptaker: AVAudioRecorder?
    @ObservationIgnored private var maaler: Task<Void, Never>?
    @ObservationIgnored private var diktat: Diktat?
    @ObservationIgnored private var starter = false

    /// nil = i gang (eller ingen tilgang, se tilstand). Ellers det som står i veien for diktering her.
    func start(tilPC: Bool) async -> String? {
        guard tilstand != .tarOpp, !starter else { return nil }
        starter = true; defer { starter = false }
        guard await AVAudioApplication.requestRecordPermission() else { tilstand = .ingenTilgang; return nil }
        var gjenkjenner: SFSpeechRecognizer?
        if !tilPC {
            guard await Diktat.faarLov() else { return "Lokal KI får ikke bruke talegjenkjenning." }
            guard let g = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), g.isAvailable, g.supportsOnDeviceRecognition else {
                return "Enheten kan ikke skrive norsk tale lokalt. Trykk + og velg PC-ens talemodell."
            }
            gjenkjenner = g
        }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.record, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        if let gjenkjenner {
            guard let d = Diktat(gjenkjenner) else { return "Mikrofonen lot seg ikke starte." }
            diktat = d
        } else {
            let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
            guard let o = try? AVAudioRecorder(url: u, settings: Lydfil.format) else { return "Mikrofonen lot seg ikke starte." }
            o.isMeteringEnabled = true
            guard o.record() else { return "Mikrofonen lot seg ikke starte." }
            opptaker = o
        }
        self.tilPC = tilPC; startet = Date(); tilstand = .tarOpp
        maaler = Task { [weak self] in
            while !Task.isCancelled, let self {
                if let o = self.opptaker {
                    o.updateMeters()
                    self.nivaa = max(0, min(1, (Double(o.averagePower(forChannel: 0)) + 50) / 50))
                } else if let d = self.diktat { self.nivaa = d.boks.nivaa }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
        return nil
    }
    private func ferdig() {
        maaler?.cancel(); nivaa = 0; startet = nil; tilstand = .av
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }
    /// Fila til PC-en. nil når det er kortere enn et halvt sekund.
    func stopp() -> URL? {
        guard let o = opptaker else { return nil }
        let lengde = o.currentTime
        o.stop(); opptaker = nil; ferdig()
        guard lengde > 0.5 else { try? FileManager.default.removeItem(at: o.url); return nil }
        return o.url
    }
    /// Teksten fra dikteringen på enheten
    func stoppDiktat() async -> String {
        guard let d = diktat else { return "" }
        diktat = nil; d.stoppLyd(); ferdig()
        return await d.tekst()
    }
    func avbryt() {
        if let u = stopp() { try? FileManager.default.removeItem(at: u) }
        if let d = diktat { diktat = nil; d.stoppLyd(); d.avbryt(); ferdig() }
    }
}

/// Det dikteringen har hørt. Fylles fra lydtråden.
private final class Diktatboks: @unchecked Sendable {
    private let las = NSLock()
    private var for_ = "", naa = "", ferdig_ = false, nivaa_ = 0.0
    var nivaa: Double { get { las.withLock { nivaa_ } } set { las.withLock { nivaa_ = newValue } } }
    var tekst: String { las.withLock { [for_, naa].filter { !$0.isEmpty }.joined(separator: " ") } }
    var ferdig: Bool { las.withLock { ferdig_ } }
    /// Etter en pause begynner gjenkjenneren på nytt: en ferdig ytring legges til det som alt står
    func hort(_ t: String, ytringSlutt: Bool, sist: Bool) {
        las.withLock {
            naa = t
            if ytringSlutt, !t.isEmpty { for_ = [for_, t].filter { !$0.isEmpty }.joined(separator: " "); naa = "" }
            if sist { ferdig_ = true }
        }
    }
    func slutt() { las.withLock { ferdig_ = true } }
}

/// Apples diktering, bare på enheten: lyden går ingen steder
@MainActor
private final class Diktat {
    let boks = Diktatboks()
    private let motor = AVAudioEngine()
    private let forespoersel = SFSpeechAudioBufferRecognitionRequest()
    private var oppgave: SFSpeechRecognitionTask?

    nonisolated static func faarLov() async -> Bool {
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in SFSpeechRecognizer.requestAuthorization { _ in c.resume() } }
        }
        return SFSpeechRecognizer.authorizationStatus() == .authorized
    }
    init?(_ g: SFSpeechRecognizer) {
        let inn = motor.inputNode, format = inn.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return nil }
        forespoersel.requiresOnDeviceRecognition = true
        forespoersel.shouldReportPartialResults = true
        forespoersel.addsPunctuation = true
        Self.tapp(inn, format: format, til: forespoersel, boks: boks)
        motor.prepare()
        do { try motor.start() } catch { inn.removeTap(onBus: 0); return nil }
        oppgave = Self.lytt(g, forespoersel, boks)
    }
    private nonisolated static func tapp(_ node: AVAudioInputNode, format: AVAudioFormat, til f: SFSpeechAudioBufferRecognitionRequest, boks: Diktatboks) {
        node.installTap(onBus: 0, bufferSize: 1024, format: format) { b, _ in
            f.append(b)
            guard let d = b.floatChannelData?[0], b.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(b.frameLength) { sum += d[i] * d[i] }
            let db = 10 * log10(Double(max(sum / Float(b.frameLength), 1e-9)))
            boks.nivaa = max(0, min(1, (db + 50) / 50))
        }
    }
    private nonisolated static func lytt(_ g: SFSpeechRecognizer, _ f: SFSpeechAudioBufferRecognitionRequest, _ boks: Diktatboks) -> SFSpeechRecognitionTask {
        g.recognitionTask(with: f) { r, feil in
            if let r { boks.hort(r.bestTranscription.formattedString, ytringSlutt: r.speechRecognitionMetadata != nil, sist: r.isFinal) }
            if feil != nil { boks.slutt() }
        }
    }
    func stoppLyd() {
        if motor.isRunning { motor.stop() }
        motor.inputNode.removeTap(onBus: 0)
        forespoersel.endAudio()
    }
    /// Venter kort på de siste ordene
    func tekst() async -> String {
        for _ in 0..<40 where !boks.ferdig { try? await Task.sleep(for: .milliseconds(50)) }
        avbryt()
        return boks.tekst
    }
    func avbryt() { oppgave?.cancel(); oppgave = nil }
}
