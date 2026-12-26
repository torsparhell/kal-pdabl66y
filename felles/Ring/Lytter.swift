#if os(iOS)
import AVFoundation
import Speech

/// Hører etter svaret i samtalen. Talegjenkjenningen går på telefonen når den kan.
@MainActor
final class Lytter {
    private let motor = AVAudioEngine()
    private var oppgave: SFSpeechRecognitionTask?
    private var forespoersel: SFSpeechAudioBufferRecognitionRequest?
    private var venter: CheckedContinuation<String?, Never>?
    private var hortTil = ""
    private var stille: Task<Void, Never>?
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

    /// «Ikke nå», «jeg tar det» og «gjort». «Ikke gjort» og «ikke ferdig» krysser aldri av.
    nonisolated static func tolk(_ hort: String) -> RingSvar? {
        let ord = hort.lowercased().split { !$0.isLetter }.map(String.init)
        if ord.joined(separator: " ").contains("ikke nå") { return .ikkeNaa }
        if ord.contains("ikke") { return nil }
        let setning = " " + ord.joined(separator: " ") + " "
        if [" tar det ", " tar den ", " skal gjøre ", " gjør det "].contains(where: setning.contains) { return .tarDet }
        return ord.contains("gjort") || ord.contains("ferdig") ? .gjort : nil
    }

    /// Det han sa, når han har vært stille i knapt to sekunder. nil = sa ingenting.
    func vent(sekunder: Int = 10) async -> String? {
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
        hortTil = ""
        return await withCheckedContinuation { c in
            venter = c
            oppgave = Self.start(gjenkjenner, f) { hort in
                Task { @MainActor [weak self] in
                    self?.hort(hort, runde: denne)
                }
            }
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(sekunder))
                if self?.hortTil.isEmpty == true { self?.svar(nil, runde: denne) }
                // Snakker han fortsatt, får han gjøre seg ferdig – men aldri lenger enn dette
                try? await Task.sleep(for: .seconds(15))
                self?.svar(self?.hortTil, runde: denne)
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

    private func hort(_ tekst: String, runde r: Int) {
        guard r == runde, venter != nil, !tekst.isEmpty, tekst != hortTil else { return }
        hortTil = tekst
        stille?.cancel()
        stille = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            self?.svar(self?.hortTil, runde: r)
        }
    }

    private func svar(_ s: String?, runde r: Int) {
        guard r == runde, let c = venter else { return }
        venter = nil
        stille?.cancel()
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

    /// Samtalen er slutt. Legger han på rett etter at han har svart, gjelder det som alt er hørt – før ble svaret
    /// kastet når han la på før de knapt to sekundene med stillhet var gått (kontroll 26.12.2026).
    func stopp() {
        if venter != nil { svar(hortTil.isEmpty ? nil : hortTil, runde: runde) } else if forespoersel != nil { rydd() }
    }
}
#endif
