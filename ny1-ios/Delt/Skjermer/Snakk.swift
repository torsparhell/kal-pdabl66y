import AVFoundation
import Foundation

/// Hører når noen begynner og slutter å snakke, ut fra lydstyrken. Lærer seg støyen i rommet.
struct Stemmevakt {
    enum Hendelse: Equatable { case ingen, begynte, ferdig }
    private(set) var snakker = false
    private var stoy = -55.0
    private var over = 0.0
    private var under = 0.0
    /// Sekunder stillhet før det han sier er ferdig
    var pause = 1.1
    /// Strengere mens appen selv snakker, så den ikke hører seg selv
    var streng = false

    mutating func ta(_ db: Double, _ sek: Double) -> Hendelse {
        let grense = max(-48, stoy + (streng ? 20 : 12))
        if db > grense { over += sek; under = 0 } else {
            under += sek
            if !snakker { over = 0; stoy += (max(db, -80) - stoy) * min(1, sek * 0.8) }
        }
        if !snakker, over >= (streng ? 0.35 : 0.15) { snakker = true; return .begynte }
        if snakker, under >= pause { snakker = false; over = 0; return .ferdig }
        return .ingen
    }
}

/// «Snakk sammen»: hører, gjør talen om til tekst på PC-en, svarer og leser svaret høyt. Snakker han, tier appen.
@MainActor @Observable
final class Snakk {
    enum Tilstand: Equatable { case av, lytter, horer, skriverUt, tenker, svarer, ingenTilgang, feil(String) }
    private(set) var tilstand = Tilstand.av
    private(set) var nivaa = 0.0
    private(set) var sagt = ""
    var bilde: Vedlegg?

    @ObservationIgnored private let motor: Motor
    @ObservationIgnored private let stemme = Opplesing()
    @ObservationIgnored private let lyd = AVAudioEngine()
    @ObservationIgnored private var vakt = Stemmevakt()
    @ObservationIgnored private var opptak: [AVAudioPCMBuffer] = []
    @ObservationIgnored private var jobb: Task<Void, Never>?
    @ObservationIgnored private var strom: Task<Void, Never>?

    init(motor: Motor) { self.motor = motor }

    var svar: Variant? { motor.apen?.meldinger.last.flatMap { $0.rolle == .svar ? $0.varianter.last : nil } }

    func start() async {
        guard strom == nil else { return }
        guard await AVAudioApplication.requestRecordPermission() else { tilstand = .ingenTilgang; return }
        do {
            #if os(iOS)
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try s.setActive(true)
            #endif
            // Tar bort appens egen stemme fra mikrofonen, så han kan avbryte
            try? lyd.inputNode.setVoiceProcessingEnabled(true)
            let format = lyd.inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else { tilstand = .feil("Mikrofonen svarer ikke."); return }
            let (biter, k) = AsyncStream.makeStream(of: Bit.self, bufferingPolicy: .bufferingNewest(200))
            Self.tapp(lyd.inputNode, format, k)
            lyd.prepare()
            try lyd.start()
            tilstand = .lytter
            strom = Task { [weak self] in for await b in biter { self?.ta(b) } }
        } catch { stopp(); tilstand = .feil("Mikrofonen svarer ikke.") }
    }
    func stopp() {
        jobb?.cancel(); jobb = nil
        strom?.cancel(); strom = nil
        lyd.inputNode.removeTap(onBus: 0)
        lyd.stop()
        stemme.stopp()
        opptak = []; nivaa = 0; tilstand = .av; vakt = Stemmevakt()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private struct Bit: @unchecked Sendable { var lyd: AVAudioPCMBuffer; var db: Double }
    /// Kjøres på lydtråden, derfor utenfor hovedtråden
    private nonisolated static func tapp(_ n: AVAudioInputNode, _ f: AVAudioFormat, _ k: AsyncStream<Bit>.Continuation) {
        n.installTap(onBus: 0, bufferSize: 2048, format: f) { b, _ in
            guard let kopi = b.copy() as? AVAudioPCMBuffer, let d = b.floatChannelData?[0] else { return }
            var sum: Float = 0
            for i in 0..<Int(b.frameLength) { sum += d[i] * d[i] }
            k.yield(Bit(lyd: kopi, db: Double(10 * log10(max(1e-10, sum / Float(max(1, b.frameLength)))))))
        }
    }

    private func ta(_ b: Bit) {
        nivaa = max(0, min(1, (b.db + 55) / 45))
        vakt.streng = stemme.snakker
        opptak.append(b.lyd)
        if !vakt.snakker, opptak.count > 12 { opptak.removeFirst() }   // litt fra før han begynte
        switch vakt.ta(b.db, Double(b.lyd.frameLength) / b.lyd.format.sampleRate) {
        case .begynte:
            jobb?.cancel(); jobb = nil
            stemme.stopp()
            if let s = motor.svarer, s == motor.apen?.id { motor.stopp() }
            tilstand = .horer
        case .ferdig:
            let o = opptak
            opptak = []
            jobb = Task { [weak self] in await self?.svarPaa(o) }
        case .ingen: break
        }
    }

    private func svarPaa(_ o: [AVAudioPCMBuffer]) async {
        tilstand = .skriverUt
        let m = FileManager.default.temporaryDirectory, raa = m.appendingPathComponent(UUID().uuidString + ".caf"), wav = m.appendingPathComponent(UUID().uuidString + ".wav")
        defer { for u in [raa, wav] { try? FileManager.default.removeItem(at: u) } }
        do {
            guard let f = o.first?.format, let t = motor.tjeneste else { tilstand = .lytter; return }
            try Self.skriv(o, f, raa)
            try Lydfil.tilWav(raa, ut: wav)
            let tekst = try await t.tale(wav, bytt: []).tekst.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !Task.isCancelled else { return }
            guard tekst.contains(where: \.isLetter) else { tilstand = .lytter; return }
            sagt = tekst
            // Svaret han avbrøt, må få avsluttet seg først
            while motor.svarer != nil { try await Task.sleep(for: .milliseconds(50)) }
            guard motor.siHoyt(tekst, bilde: bilde) else { tilstand = .feil("Last inn en modell først."); return }
            bilde = nil
            tilstand = .tenker
            try await lesSvaret()
        } catch {
            guard !Task.isCancelled else { return }
            let f = Motorfeil.av(error)
            f.logg(.tale)
            tilstand = .feil(f.kode == "KREVER_BYTTE" ? "Talen får ikke plass. Last ut en modell." : f.tekst)
        }
    }
    private static func skriv(_ o: [AVAudioPCMBuffer], _ f: AVAudioFormat, _ u: URL) throws {
        let fil = try AVAudioFile(forWriting: u, settings: f.settings, commonFormat: f.commonFormat, interleaved: f.isInterleaved)
        for b in o { try fil.write(from: b) }
    }
    /// Leser setning for setning mens modellen skriver
    private func lesSvaret() async throws {
        var lest = 0
        while !Task.isCancelled {
            guard let v = svar else { return }
            var rest = String(v.tekst.dropFirst(lest))
            let foer = rest.count
            for s in Opplesing.setninger(&rest) { stemme.si(Opplesing.renTekst(s)); tilstand = .svarer }
            lest += foer - rest.count
            if !v.pagaar {
                stemme.si(Opplesing.renTekst(rest))
                if v.status == .feil { tilstand = .feil(v.feiltekst ?? "Svaret stoppet."); return }
                while stemme.snakker, !Task.isCancelled { try await Task.sleep(for: .milliseconds(100)) }
                if !Task.isCancelled { tilstand = .lytter }
                return
            }
            try await Task.sleep(for: .milliseconds(80))
        }
    }
}
