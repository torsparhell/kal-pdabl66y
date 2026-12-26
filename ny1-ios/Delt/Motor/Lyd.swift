import AVFoundation
import Foundation

/// Et opptak som venter på å bli tekst. Beholdes til det er gjort, også om PC-en sover eller appen lukkes.
struct Ventelyd: Codable, Equatable, Sendable, Identifiable {
    enum Maal: String, Codable, Sendable { case utkast, melding }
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

/// Opptak til skrivefeltet
@MainActor @Observable
final class Taleopptaker {
    enum Tilstand: Equatable { case av, tarOpp, ingenTilgang }
    private(set) var tilstand = Tilstand.av
    /// 0–1, til bølgen
    private(set) var nivaa = 0.0
    private(set) var startet: Date?
    @ObservationIgnored private var opptaker: AVAudioRecorder?
    @ObservationIgnored private var maaler: Task<Void, Never>?

    func start() async {
        guard tilstand != .tarOpp else { return }
        guard await AVAudioApplication.requestRecordPermission() else { tilstand = .ingenTilgang; return }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.record, mode: .default)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".wav")
        guard let o = try? AVAudioRecorder(url: u, settings: Lydfil.format) else { return }
        o.isMeteringEnabled = true
        guard o.record() else { return }
        opptaker = o; startet = Date(); tilstand = .tarOpp
        maaler = Task { [weak self] in
            while !Task.isCancelled, let self, let o = self.opptaker {
                o.updateMeters()
                self.nivaa = max(0, min(1, (Double(o.averagePower(forChannel: 0)) + 50) / 50))
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }
    /// Fila med opptaket. nil når det er kortere enn et halvt sekund.
    func stopp() -> URL? {
        guard let o = opptaker else { return nil }
        let lengde = o.currentTime
        o.stop(); maaler?.cancel(); opptaker = nil; nivaa = 0; startet = nil; tilstand = .av
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        guard lengde > 0.5 else { try? FileManager.default.removeItem(at: o.url); return nil }
        return o.url
    }
    func avbryt() { if let u = stopp() { try? FileManager.default.removeItem(at: u) } }
}
