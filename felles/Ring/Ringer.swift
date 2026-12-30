#if os(iOS)
import AVFoundation
import CallKit
import CoreLocation
import Felles
import MapKit
import Speech
import UIKit

// «Ring meg» som felles kode (Tor 23.12.2026: «samme kode som gjøremål … så blir det felleskode»).
// Synkronisert mappe (som felles/Handle), kompilert inn i Gjøreliste og Handle. Appen bestemmer NÅR og HVA;
// her ligger samtalen (CallKit), stemmen, svaret og stedsvakta. Alt skjer på telefonen.

enum RingSvar { case gjort, tarDet, ikkeNaa }

/// Ekstra tid fra iOS mens appen er vekket i bakgrunnen. Er tiden ute, meldes den ferdig – ellers avslutter iOS appen
/// (feiljakt 25.12.2026).
@MainActor
final class Bakgrunnstid {
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
        id = UIApplication.shared.beginBackgroundTask { [weak self] in
            MainActor.assumeIsolated { self?.slutt() }
        }
    }

    func slutt() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Én samtale om gangen: viser anropet, og kjører appens manus når Tor svarer.
@MainActor
final class Ringer: NSObject {
    static let felles = Ringer()
    typealias Manus = @MainActor (Ringer) async -> Void

    private var tilbyder: CXProvider?
    private let stemme = AVSpeechSynthesizer()
    private let lytter = Lytter()
    private var samtale: UUID?
    private var manus: Manus?
    private var praten: Task<Void, Never>?
    private var lestFerdig: CheckedContinuation<Void, Never>?
    private var svart = false
    private var forsteReplikk = true

    var opptatt: Bool { samtale != nil }
    var kanLytte: Bool { Lytter.harLov }

    func koble() {
        guard tilbyder == nil else { return }
        let oppsett = CXProviderConfiguration()
        oppsett.supportsVideo = false
        oppsett.maximumCallGroups = 1
        oppsett.maximumCallsPerCallGroup = 1
        oppsett.supportedHandleTypes = [.generic, .phoneNumber]
        oppsett.includesCallsInRecents = false
        let t = CXProvider(configuration: oppsett)
        t.setDelegate(self, queue: nil)
        tilbyder = t
        stemme.delegate = self
    }

    private func anropet(_ app: String, _ navn: String, nummer: String? = nil) -> CXCallUpdate {
        let anrop = CXCallUpdate()
        anrop.remoteHandle = nummer.map { CXHandle(type: .phoneNumber, value: $0) } ?? CXHandle(type: .generic, value: app)
        anrop.localizedCallerName = navn
        anrop.hasVideo = false
        anrop.supportsDTMF = false
        anrop.supportsHolding = false
        anrop.supportsGrouping = false
        anrop.supportsUngrouping = false
        return anrop
    }

    private func nyttAnrop(_ manus: @escaping Manus) -> UUID {
        let id = UUID()
        samtale = id
        svart = false
        forsteReplikk = true
        self.manus = manus
        return id
    }

    /// Ikke svart etter 45 sekunder: legg på
    private func leggPaaSenere(_ id: UUID) {
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(45))
            if samtale == id, !svart { avslutt(id, grunn: .unanswered) }
        }
    }

    private func kunneIkkeRinge(_ error: Error) {
        // Fokus eller «Ikke forstyrr» er Tors eget valg, ikke en feil
        if (error as? CXErrorCodeIncomingCallError)?.code != .filteredByDoNotDisturb {
            Feillogg.logg("ring", "Telefonsamtalen kunne ikke startes: \(error.localizedDescription)", feil: error)
        }
    }

    /// Ringer. `navn` står på anropsskjermen. `nummer`: en kontakts nummer, så bilen viser navnet på kontakten. false = anropet kom ikke (feil, Fokus eller en samtale fra før).
    @discardableResult
    func ring(fra app: String, navn: String, nummer: String? = nil, manus: @escaping Manus) async -> Bool {
        koble()
        guard let tilbyder, samtale == nil else { return false }
        let id = nyttAnrop(manus)
        do {
            try await tilbyder.reportNewIncomingCall(with: id, update: anropet(app, navn, nummer: nummer))
        } catch {
            samtale = nil
            kunneIkkeRinge(error)
            return false
        }
        leggPaaSenere(id)
        return true
    }

    /// Anropspush (PushKit): iOS krever at anropet meldes med en gang, også når appen var lukket. Kommer det en push
    /// midt i en samtale, meldes et anrop som avsluttes straks – ellers stenger iOS for flere.
    func ringStraks(fra app: String, navn: String, manus: @escaping Manus, ferdig: @escaping @Sendable () -> Void) {
        koble()
        guard let tilbyder else { ferdig(); return }
        if samtale != nil {
            let ekstra = UUID()
            tilbyder.reportNewIncomingCall(with: ekstra, update: anropet(app, navn)) { _ in ferdig() }
            tilbyder.reportCall(with: ekstra, endedAt: Date(), reason: .remoteEnded)
            return
        }
        let id = nyttAnrop(manus)
        tilbyder.reportNewIncomingCall(with: id, update: anropet(app, navn)) { error in
            ferdig()
            Task { @MainActor in
                if let error {
                    Ringer.felles.samtale = nil
                    Ringer.felles.kunneIkkeRinge(error)
                } else {
                    Ringer.felles.leggPaaSenere(id)
                }
            }
        }
    }

    func si(_ tekst: String) async {
        guard !Task.isCancelled, samtale != nil else { return }
        // Starten av det første som sies forsvinner mens headsettet bytter til samtalelyd, så et ofreord går først
        // (Tor 24.12.2026: ikke i navnet på anropsskjermen, og ingen ventetid)
        let y = AVSpeechUtterance(string: forsteReplikk ? Ringtekster.tekst("ofreord") + tekst : tekst)
        forsteReplikk = false
        y.voice = AVSpeechSynthesisVoice(language: "nb-NO")
        await withCheckedContinuation { c in
            lestFerdig = c
            stemme.speak(y)
        }
    }

    /// Det han svarer, i egne ord. nil = hørte ingenting.
    func vent() async -> String? {
        guard !Task.isCancelled, samtale != nil, kanLytte else { return nil }
        return await lytter.vent()
    }

    private func ferdigLest() {
        lestFerdig?.resume()
        lestFerdig = nil
    }

    private func stopp() {
        praten?.cancel()
        praten = nil
        manus = nil
        lytter.stopp()
        stemme.stopSpeaking(at: .immediate)
        ferdigLest()
    }

    private func avslutt(_ id: UUID, grunn: CXCallEndedReason) {
        guard samtale == id else { return }
        samtale = nil
        stopp()
        tilbyder?.reportCall(with: id, endedAt: Date(), reason: grunn)
    }

    private func snakk() {
        guard let id = samtale, praten == nil, let manus else { return }
        praten = Task {
            try? await Task.sleep(for: .milliseconds(Int(Ringtekster.tekst("ventetid_ms")) ?? 600))
            await manus(self)
            guard !Task.isCancelled else { return }
            try? await Task.sleep(for: .seconds(1))
            avslutt(id, grunn: .remoteEnded)
        }
    }

    /// Spørres mens appen er åpen – iOS kan ikke spørre midt i en samtale.
    func beOmLov() async { await Lytter.beOmLov() }
}

extension Ringer: @preconcurrency CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        samtale = nil
        stopp()
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        svart = true
        // Uten .allowBluetooth går lyden til ørehøyttaleren selv om headsett er koblet til (Tor 24.12.2026)
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat, options: [.allowBluetooth])
        action.fulfill()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        samtale = nil
        stopp()
        action.fulfill()
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        snakk()
    }
}

extension Ringer: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in Ringer.felles.ferdigLest() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in Ringer.felles.ferdigLest() }
    }
}
#endif
