import AVFoundation
import Foundation
import Speech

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

/// Ordene mens han sier dem, med Apples diktering på enheten. Én for hver gang han snakker.
@MainActor
private final class Direkteskrift {
    private let boks = Diktatboks()
    private let f = SFSpeechAudioBufferRecognitionRequest()
    private var oppgave: SFSpeechRecognitionTask?
    init(_ g: SFSpeechRecognizer) {
        f.requiresOnDeviceRecognition = true; f.shouldReportPartialResults = true; f.addsPunctuation = true
        oppgave = Diktat.lytt(g, f, boks)
    }
    var tekst: String { boks.tekst }
    func ta(_ b: AVAudioPCMBuffer) { f.append(b) }
    /// Venter kort på de siste ordene
    func ferdig() async -> String {
        f.endAudio()
        for _ in 0..<16 where !boks.ferdig { try? await Task.sleep(for: .milliseconds(50)) }
        avbryt()
        return boks.tekst.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    func avbryt() { oppgave?.cancel(); oppgave = nil }
}

/// «Snakk sammen»: ordene kommer mens han snakker, NB-Whisper skriver dem ut nøyaktig når han tar en pause, og svaret leses høyt.
/// Alt havner i samtalen som er framme. Snakker han, tier appen.
@MainActor @Observable
final class Snakk {
    enum Tilstand: Equatable { case av, lytter, horer, skriverUt, venter, tenker, svarer, stoppet, ingenTilgang, feil(String) }
    private(set) var tilstand = Tilstand.av
    private(set) var nivaa = 0.0
    /// Ordene han sier nå
    private(set) var direkte = ""
    /// Det han har sagt mens ingen modell kunne svare
    private(set) var ventende = ""
    /// Det som ikke er blitt en melding i samtalen ennå
    var vises: String { [ventende, direkte].filter { !$0.isEmpty }.joined(separator: " ") }
    var setning: String? { stemme.setning }
    var manglerModell: Bool { motor.koblet && motor.mottaker?.erKlar != true }
    var bilde: Vedlegg?

    @ObservationIgnored private let motor: Motor
    @ObservationIgnored private let stemme = Opplesing()
    @ObservationIgnored private let lyd = AVAudioEngine()
    @ObservationIgnored private var vakt = Stemmevakt()
    @ObservationIgnored private var opptak: [AVAudioPCMBuffer] = []
    /// Det første opptaket, mens transkriberingen av det går. Skal ikke gå tapt når han fortsetter å snakke.
    @ObservationIgnored private var ventendeOpptak: (generasjon: Int, biter: [AVAudioPCMBuffer])?
    @ObservationIgnored private var opptakGenerasjon = 0
    @ObservationIgnored private var jobb: Task<Void, Never>?
    @ObservationIgnored private var strom: Task<Void, Never>?
    @ObservationIgnored private var skrift: Direkteskrift?
    @ObservationIgnored private var gjenkjenner: SFSpeechRecognizer?
    @ObservationIgnored private var starter = false
    @ObservationIgnored private var avbrudd: (any NSObjectProtocol)?
    @ObservationIgnored private var stoppet = false
    /// Så lenge venter vi på NB-Whisper når enheten alt har teksten
    @ObservationIgnored private let taletid = 4.0

    init(motor: Motor) { self.motor = motor }

    var svar: Variant? { motor.apen?.meldinger.last.flatMap { $0.rolle == .svar ? $0.varianter.last : nil } }

    func start() async {
        guard strom == nil, !starter else { return }
        starter = true; stoppet = false; defer { starter = false }
        guard await AVAudioApplication.requestRecordPermission() else { tilstand = .ingenTilgang; return }
        // Uten Apples diktering virker samtalen likevel, men ordene kommer først når han tar en pause
        if await Diktat.faarLov(), let g = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), g.isAvailable, g.supportsOnDeviceRecognition { gjenkjenner = g }
        guard !stoppet else { return }   // han gikk ut mens systemet spurte
        motor.muntlig = true
        do {
            #if os(iOS)
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try s.setActive(true)
            // Telefon eller annet som tar lyden: samtalen stoppes og sier fra, i stedet for å påstå at den hører
            if let a = avbrudd { NotificationCenter.default.removeObserver(a) }
            avbrudd = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
                guard (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else { return }
                Task { @MainActor in self?.stopp() }
            }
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
        skrift?.avbryt(); skrift = nil
        stoppet = true; motor.muntlig = false
        // Det han har sagt som ikke er sendt, skal ikke gå tapt
        if !vises.isEmpty { motor.utkast.tekst += (motor.utkast.tekst.isEmpty ? "" : " ") + vises }
        ventende = ""; direkte = ""
        opptak = []; ventendeOpptak = nil; nivaa = 0; tilstand = .stoppet; vakt = Stemmevakt()
        #if os(iOS)
        if let a = avbrudd { NotificationCenter.default.removeObserver(a); avbrudd = nil }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
    }

    private struct Bit: @unchecked Sendable { var lyd: AVAudioPCMBuffer; var db: Double }
    /// Kjøres på lydtråden, derfor utenfor hovedtråden
    private nonisolated static func tapp(_ n: AVAudioInputNode, _ f: AVAudioFormat, _ k: AsyncStream<Bit>.Continuation) {
        n.installTap(onBus: 0, bufferSize: 2048, format: f) { b, _ in
            // Én kanal: med ekkodemping gir Mac-en flere kanaler, og da ble talen ikke til tekst
            guard let d = b.floatChannelData?[0], b.frameLength > 0, let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: f.sampleRate, channels: 1, interleaved: false),
                  let kopi = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: b.frameLength), let ut = kopi.floatChannelData?[0] else { return }
            kopi.frameLength = b.frameLength
            let steg = b.stride
            var sum: Float = 0
            for i in 0..<Int(b.frameLength) { let v = d[i * steg]; ut[i] = v; sum += v * v }
            k.yield(Bit(lyd: kopi, db: Double(10 * log10(max(1e-10, sum / Float(max(1, b.frameLength)))))))
        }
    }

    private func ta(_ b: Bit) {
        nivaa = max(0, min(1, (b.db + 55) / 45))
        vakt.streng = stemme.snakker
        opptak.append(b.lyd)
        if let skrift { skrift.ta(b.lyd); let t = skrift.tekst; if t != direkte { direkte = t } }
        if !vakt.snakker, opptak.count > 12 { opptak.removeFirst() }   // litt fra før han begynte
        switch vakt.ta(b.db, Double(b.lyd.frameLength) / b.lyd.format.sampleRate) {
        case .begynte:
            if let v = ventendeOpptak { opptak = Self.slåSammen(v.biter, opptak); ventendeOpptak = nil }   // første delen skal med i det nye opptaket
            jobb?.cancel(); jobb = nil
            stemme.stopp()
            motor.stopp()
            skrift?.avbryt()
            direkte = ""
            skrift = gjenkjenner.map(Direkteskrift.init)
            for l in opptak { skrift?.ta(l) }
            tilstand = .horer
        case .ferdig:
            let o = opptak
            opptak = []
            let s = skrift
            skrift = nil
            opptakGenerasjon += 1
            ventendeOpptak = (opptakGenerasjon, o)
            let g = opptakGenerasjon
            jobb = Task { [weak self] in await self?.svarPaa(o, s, generasjon: g) }
        case .ingen: break
        }
    }

    private func svarPaa(_ o: [AVAudioPCMBuffer], _ s: Direkteskrift?, generasjon: Int) async {
        tilstand = .skriverUt
        let her = await s?.ferdig() ?? ""
        guard !Task.isCancelled else { return }
        if !her.isEmpty { direkte = her }
        do {
            let tekst = try await skrevet(o, her)
            guard !Task.isCancelled else { return }
            if ventendeOpptak?.generasjon == generasjon { ventendeOpptak = nil }   // opptaket er blitt tekst nå
            direkte = ""
            guard tekst.contains(where: \.isLetter) else { tilstand = ventende.isEmpty ? .lytter : .venter; if !ventende.isEmpty { try await sendVentende() }; return }
            ventende = [ventende, tekst].filter { !$0.isEmpty }.joined(separator: " ")
            try await sendVentende()
        } catch {
            guard !Task.isCancelled else { return }
            let f = Motorfeil.av(error)
            f.logg(.tale)
            tilstand = .feil(f.kode == "KREVER_BYTTE" ? "Talen får ikke plass" : f.tekst)
        }
    }
    /// NB-Whisper er best på norsk. Svarer den ikke i tide, eller får den ikke plass, brukes teksten enheten alt har.
    private func skrevet(_ o: [AVAudioPCMBuffer], _ her: String) async throws -> String {
        guard let f = o.first?.format, let t = motor.tjeneste else { return her }
        let vanlig = motor.ink == nil   // «Snakk sammen» finnes ikke i inkognito, men lyden skal aldri kunne gå videre derfra
        let m = FileManager.default.temporaryDirectory, raa = m.appendingPathComponent(UUID().uuidString + ".caf"), wav = m.appendingPathComponent(UUID().uuidString + ".wav")
        defer { for u in [raa, wav] { try? FileManager.default.removeItem(at: u) } }
        try Self.skriv(o, f, raa)
        try Lydfil.tilWav(raa, ut: wav)
        if her.isEmpty { return try await t.tale(wav, bytt: [], vanlig: vanlig).tekst.trimmingCharacters(in: .whitespacesAndNewlines) }
        let frist = taletid
        let best = await withTaskGroup(of: String?.self) { g in
            g.addTask { try? await t.tale(wav, bytt: [], vanlig: vanlig).tekst.trimmingCharacters(in: .whitespacesAndNewlines) }
            g.addTask { try? await Task.sleep(for: .seconds(frist)); return nil }
            let forst = await g.next() ?? nil
            g.cancelAll()
            return forst
        }
        return best.flatMap { $0.contains(where: \.isLetter) ? $0 : nil } ?? her
    }
    /// Sender når modellen er klar. Til da står teksten i samtalen.
    private func sendVentende() async throws {
        while !Task.isCancelled {
            // Svaret han avbrøt, må få avsluttet seg først
            if !motor.svarer(motor.apen?.id), motor.mottaker?.erKlar == true, motor.siHoyt(ventende, bilde: bilde) {
                ventende = ""; bilde = nil
                tilstand = .tenker
                return try await lesSvaret()
            }
            if !motor.svarer(motor.apen?.id), tilstand != .venter { tilstand = .venter }
            try await Task.sleep(for: .milliseconds(100))
        }
    }
    /// Første delen først, så resten: det han sa før pausen skal ikke gå tapt
    nonisolated static func slåSammen(_ forrige: [AVAudioPCMBuffer], _ nå: [AVAudioPCMBuffer]) -> [AVAudioPCMBuffer] { forrige + nå }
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
