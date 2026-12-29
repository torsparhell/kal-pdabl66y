// balanse-ok: klammene står i regulære uttrykk for markdown-lenker
import AVFoundation
import Foundation

/// Leser svar høyt med Apples norske stemme på enheten
@MainActor @Observable
final class Opplesing: NSObject, AVSpeechSynthesizerDelegate {
    /// Nøkkelen til det som leses nå (melding og modell), til knappen
    private(set) var leser: String?
    /// Setningen som leses akkurat nå
    private(set) var setning: String?
    @ObservationIgnored private let stemme = AVSpeechSynthesizer()
    @ObservationIgnored private var igjen = 0
    @ObservationIgnored var ferdig: (() -> Void)?

    override init() { super.init(); stemme.delegate = self }

    static let valgt: AVSpeechSynthesisVoice? = {
        let n = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "nb-NO" }
        return n.max { $0.quality.rawValue < $1.quality.rawValue } ?? AVSpeechSynthesisVoice(language: "nb-NO")
    }()

    func les(_ t: String, som nokkel: String) {
        stopp()
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        leser = nokkel
        si(Self.renTekst(t))
    }
    /// Legger til en setning (i «Snakk sammen» kommer de mens modellen skriver)
    func si(_ t: String) {
        guard t.contains(where: \.isLetter) || t.contains(where: \.isNumber) else { return }
        let u = AVSpeechUtterance(string: t)
        u.voice = Self.valgt
        igjen += 1
        stemme.speak(u)
    }
    var snakker: Bool { igjen > 0 }
    func stopp() { igjen = 0; leser = nil; setning = nil; stemme.stopSpeaking(at: .immediate) }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in
            guard self.igjen > 0 else { return }
            self.igjen -= 1
            if self.igjen == 0 { self.leser = nil; self.setning = nil; self.ferdig?() }
        }
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) {
        let t = u.speechString.trimmingCharacters(in: .whitespacesAndNewlines)
        Task { @MainActor in if self.igjen > 0 { self.setning = t } }
    }

    /// Uten markdown-tegn, kode og adresser
    nonisolated static func renTekst(_ t: String) -> String {
        var s = t.replacing(#/```[\s\S]*?(```|$)/#, with: " ").replacing(#/\[([^\]]*)\]\([^)]*\)/#) { String($0.output.1) }
        s = s.replacing(#/https?:\/\/\S+/#, with: "")
        return String(s.filter { !"*_`#>|~".contains($0) })
    }
    /// Deler av hele setninger fra starten av teksten. Resten venter på mer.
    nonisolated static func setninger(_ t: inout String) -> [String] {
        var ut: [String] = [], fra = t.startIndex, i = t.startIndex
        while i < t.endIndex {
            let n = t.index(after: i)
            if t[i] == "\n" || (".!?:".contains(t[i]) && n < t.endIndex && t[n].isWhitespace) {
                let s = t[fra..<n].trimmingCharacters(in: .whitespacesAndNewlines)
                if !s.isEmpty { ut.append(s) }
                fra = n
            }
            i = n
        }
        t = String(t[fra...])
        return ut
    }
}
