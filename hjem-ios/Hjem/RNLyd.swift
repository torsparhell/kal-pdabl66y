import Combine
import Accelerate
import AVFoundation
import Felles
import Speech
import UIKit

/// Lyder fra React Native: korte lyder laget her, eller en lydfil over nett. Høres også når iPaden er på lydløs, og demper
/// ikke musikken.
@MainActor
final class RNLyd: NSObject, AVAudioPlayerDelegate {
    static let shared = RNLyd()
    private var spillere: [AVAudioPlayer] = []

    private static let toner: [String: [(hz: Double, s: Double)]] = [
        "ring": [(880, 0.18), (0, 0.06), (880, 0.18), (0, 0.06), (1175, 0.3), (0, 0.4)],
        "pling": [(1319, 0.12), (1760, 0.3)],
        "ferdig": [(784, 0.12), (988, 0.12), (1319, 0.35)],
        "tikk": [(1000, 0.03)],
        "feil": [(330, 0.2), (262, 0.3)],
    ]

    /// En ferdig WAV-fil, så ingen lydfiler må følge med
    private static func wav(_ navn: String) -> Data {
        let rate = 22_050.0
        var prøver: [Int16] = []
        for t in toner[navn] ?? [(1319, 0.12), (1760, 0.3)] {
            let n = Int(t.s * rate)
            for i in 0..<n {
                let tid = Double(i) / rate
                let klang = min(1, Double(i) / 200) * exp(-3 * tid / t.s)
                let v = t.hz == 0 ? 0 : sin(2 * .pi * t.hz * tid) + 0.3 * sin(4 * .pi * t.hz * tid)
                prøver.append(Int16(v * klang * 18_000))
            }
        }
        var d = Data()
        func tall<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); tall(UInt32(36 + prøver.count * 2)); d.append(contentsOf: Array("WAVEfmt ".utf8))
        tall(UInt32(16)); tall(UInt16(1)); tall(UInt16(1)); tall(UInt32(rate)); tall(UInt32(rate * 2)); tall(UInt16(2)); tall(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); tall(UInt32(prøver.count * 2))
        for p in prøver { tall(p) }
        return d
    }

    func spill(_ navn: String, styrke: Double, ganger: Int, adresse: URL?) async throws {
        var data = Self.wav(navn)
        if let adresse, adresse.isFileURL { data = try Data(contentsOf: adresse) } else if let adresse {
            let (d, svar) = try await URLSession.shared.data(from: adresse)
            let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
            guard kode == 200, d.count < 10_000_000 else { throw APIError.http(kode, "Lydfila") }
            data = d
        }
        // Er mikrofonen i bruk, står økta alt riktig
        if !Lytter.shared.paa, !Tale.shared.paa { try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers) }
        let s = try AVAudioPlayer(data: data)
        s.volume = Float(min(1, max(0, styrke)))
        s.numberOfLoops = min(200, max(0, ganger - 1))
        s.delegate = self
        spillere.append(s)
        s.play()
    }

    func stopp() { spillere.forEach { $0.stop() }; spillere = [] }

    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully: Bool) {
        let id = ObjectIdentifier(p)
        Task { @MainActor in self.spillere.removeAll { ObjectIdentifier($0) == id } }
    }
}

/// Lydøkta når mikrofonen er i bruk: musikken fra andre apper spiller som før, og Bluetooth-høyttalere blir i musikkmodus
/// (A2DP, aldri telefonmodus).
@MainActor private func mikrofonøkt() throws {
    let s = AVAudioSession.sharedInstance()
    try s.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
    try s.setActive(true)
}
@MainActor private func ferdigMedMikrofonen() { try? AVAudioSession.sharedInstance().setCategory(.ambient) }

/// Kobler mikrofonen til en funksjon på lydtråden. Utenfor MainActor, ellers stopper Swift lydtråden.
private func kobleTil(_ inn: AVAudioInputNode, størrelse: AVAudioFrameCount, _ gjør: @escaping @Sendable (AVAudioPCMBuffer) -> Void) {
    inn.installTap(onBus: 0, bufferSize: størrelse, format: inn.outputFormat(forBus: 0)) { b, _ in gjør(b) }
}

/// Det mikrofonen hører, som tall til et lysshow: styrke, frekvensbånd og slag. Bare tallene forlater denne klassen. Ingen lyd
/// lagres eller sendes. Går bare mens React Native har bedt om det, og stopper når appen går i bakgrunnen.
@MainActor
final class Lytter: ObservableObject {
    static let shared = Lytter()
    @Published private(set) var paa = false
    private var motor: AVAudioEngine?

    func start(bånd: Int) async throws {
        guard !paa else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw APIError.http(0, "Mikrofonen er ikke tillatt for Hjemme") }
        guard !Tale.shared.paa, UIApplication.shared.applicationState == .active, !paa else { throw APIError.http(0, "Mikrofonen er i bruk") }
        try mikrofonøkt()
        let m = AVAudioEngine(), inn = m.inputNode, form = inn.outputFormat(forBus: 0)
        guard form.sampleRate > 0, form.channelCount > 0 else { ferdigMedMikrofonen(); throw APIError.http(0, "Mikrofonen svarer ikke") }
        let analyse = Lydanalyse(rate: form.sampleRate, bånd: min(32, max(8, bånd)))
        kobleTil(inn, størrelse: 1024) { buffer in
            guard let svar = analyse.regn(buffer) else { return }
            Task { @MainActor in RNBro.shared.lyd(svar) }
        }
        do { try m.start() } catch { inn.removeTap(onBus: 0); ferdigMedMikrofonen(); throw error }
        motor = m
        paa = true
        RNBro.shared.meldTilstand()
    }

    func stopp() {
        guard paa else { return }
        motor?.inputNode.removeTap(onBus: 0)
        motor?.stop()
        motor = nil
        paa = false
        ferdigMedMikrofonen()
        RNBro.shared.meldTilstand()
    }
}

/// Kjører på lydtråden, høyst 30 svar i sekundet.
final class Lydanalyse: @unchecked Sendable {
    private let n = 1024
    private let fft: vDSP.FFT<DSPSplitComplex>
    private let vindu: [Float]
    private let grenser: [Int]
    private var topp: Float = 0.001, snitt: Float = 0, sistSlag = -1.0, sist = -1.0, tid = 0.0
    private let rate: Double

    init(rate: Double, bånd: Int) {
        self.rate = rate
        fft = vDSP.FFT(log2n: 10, radix: .radix2, ofType: DSPSplitComplex.self)!
        vindu = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: 1024, isHalfWindow: false)
        // Fra 40 Hz til 12 kHz, like brede for øret
        let lav = 40.0, høy = min(12_000, rate / 2.2)
        grenser = (0...bånd).map { i in
            let hz = lav * pow(høy / lav, Double(i) / Double(bånd))
            return max(1, min(510, Int(hz / rate * 1024)))
        }
    }

    /// [styrke, slag (0 eller 1), bånd …], alle fra 0 til 1
    func regn(_ b: AVAudioPCMBuffer) -> [Double]? {
        tid += Double(b.frameLength) / rate
        guard tid - sist >= 1.0 / 30, let kanal = b.floatChannelData?[0], Int(b.frameLength) >= n else { return nil }
        sist = tid
        return regn(Array(UnsafeBufferPointer(start: kanal, count: n)), tid: tid)
    }

    func regn(_ prøver: [Float], tid: Double) -> [Double] {
        let x = vDSP.multiply(prøver, vindu)
        var re = [Float](repeating: 0, count: n / 2), im = re, styrke = re
        re.withUnsafeMutableBufferPointer { r in
            im.withUnsafeMutableBufferPointer { i in
                var delt = DSPSplitComplex(realp: r.baseAddress!, imagp: i.baseAddress!)
                x.withUnsafeBytes { vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &delt, 1, vDSP_Length(n / 2)) }
                fft.forward(input: delt, output: &delt)
                vDSP_zvabs(&delt, 1, &styrke, 1, vDSP_Length(n / 2))
            }
        }
        var bånd: [Float] = []
        for k in 0..<(grenser.count - 1) {
            let fra = grenser[k], til = min(styrke.count, max(fra + 1, grenser[k + 1]))
            bånd.append(vDSP.mean(styrke[fra..<til]))
        }
        // Følger rommet: det høyeste den siste tida er 1
        topp = max(topp * 0.995, bånd.max() ?? 0, 0.001)
        let nb = max(1, bånd.count / 5)
        let bass = bånd.prefix(nb).reduce(0, +) / Float(nb)
        let slag = bass > snitt * 1.5 && bass > topp * 0.25 && tid - sistSlag > 0.2
        if slag { sistSlag = tid }
        snitt = snitt * 0.92 + bass * 0.08
        func rund(_ v: Float) -> Double { (Double(min(1, max(0, v))) * 1000).rounded() / 1000 }
        return [rund(vDSP.rootMeanSquare(prøver) * 6), slag ? 1 : 0] + bånd.map { rund(($0 / topp).squareRoot()) }
    }
}

/// Diktering på enheten, til et tekstfelt i React Native. Starter bare etter et trykk der, og stopper etter fire stille sekunder.
@MainActor
final class Tale: ObservableObject {
    static let shared = Tale()
    @Published private(set) var paa = false
    private var motor: AVAudioEngine?
    private var oppgave: SFSpeechRecognitionTask?
    private var forespørsel: SFSpeechAudioBufferRecognitionRequest?
    private var stille: Task<Void, Never>?

    func start() async throws {
        guard !paa else { return }
        guard await AVAudioApplication.requestRecordPermission() else { throw APIError.http(0, "Mikrofonen er ikke tillatt for Hjemme") }
        guard await RNTilgang.spørTale() else { throw APIError.http(0, "Diktering er ikke tillatt for Hjemme") }
        guard let leser = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), leser.isAvailable, !paa else {
            throw APIError.http(0, "Diktering på norsk er ikke klar på denne skjermen")
        }
        Lytter.shared.stopp()
        try mikrofonøkt()
        let f = SFSpeechAudioBufferRecognitionRequest()
        f.shouldReportPartialResults = true
        f.requiresOnDeviceRecognition = leser.supportsOnDeviceRecognition
        let m = AVAudioEngine(), inn = m.inputNode
        nonisolated(unsafe) let til = f
        kobleTil(inn, størrelse: 2048) { til.append($0) }
        do { try m.start() } catch { inn.removeTap(onBus: 0); ferdigMedMikrofonen(); throw error }
        motor = m; forespørsel = f; paa = true
        RNBro.shared.meldTilstand()
        vent()
        oppgave = Self.les(leser, f) { [weak self] tekst, ferdig in
            guard let self, self.paa else { return }
            if let tekst { RNBro.shared.tale(tekst, ferdig: ferdig); self.vent() }
            if ferdig { self.stopp() }
        }
    }

    private nonisolated static func les(_ leser: SFSpeechRecognizer, _ f: SFSpeechAudioBufferRecognitionRequest,
                                        _ svar: @escaping @MainActor @Sendable (String?, Bool) -> Void) -> SFSpeechRecognitionTask {
        leser.recognitionTask(with: f) { r, feil in
            let tekst = r?.bestTranscription.formattedString, ferdig = r?.isFinal == true || feil != nil
            Task { @MainActor in svar(tekst, ferdig) }
        }
    }

    private func vent() {
        stille?.cancel()
        stille = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { stopp() } }
    }

    func stopp() {
        guard paa else { return }
        stille?.cancel()
        motor?.inputNode.removeTap(onBus: 0)
        motor?.stop()
        forespørsel?.endAudio()
        oppgave?.finish()
        motor = nil; forespørsel = nil; oppgave = nil
        paa = false
        ferdigMedMikrofonen()
        RNBro.shared.tale(nil, ferdig: true)
        RNBro.shared.meldTilstand()
    }
}
