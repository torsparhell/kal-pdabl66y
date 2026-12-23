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

enum RingSvar { case gjort, ikkeNaa }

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

    var opptatt: Bool { samtale != nil }
    var kanLytte: Bool { Lytter.harLov }

    func koble() {
        guard tilbyder == nil else { return }
        let oppsett = CXProviderConfiguration()
        oppsett.supportsVideo = false
        oppsett.maximumCallGroups = 1
        oppsett.maximumCallsPerCallGroup = 1
        oppsett.supportedHandleTypes = [.generic]
        oppsett.includesCallsInRecents = false
        let t = CXProvider(configuration: oppsett)
        t.setDelegate(self, queue: nil)
        tilbyder = t
        stemme.delegate = self
    }

    /// Ringer. `navn` står på anropsskjermen. false = anropet kom ikke (feil, Fokus eller en samtale fra før).
    @discardableResult
    func ring(fra app: String, navn: String, manus: @escaping Manus) async -> Bool {
        koble()
        guard let tilbyder, samtale == nil else { return false }
        let id = UUID()
        samtale = id
        svart = false
        self.manus = manus
        let anrop = CXCallUpdate()
        anrop.remoteHandle = CXHandle(type: .generic, value: app)
        anrop.localizedCallerName = navn
        anrop.hasVideo = false
        anrop.supportsDTMF = false
        anrop.supportsHolding = false
        anrop.supportsGrouping = false
        anrop.supportsUngrouping = false
        do {
            try await tilbyder.reportNewIncomingCall(with: id, update: anrop)
        } catch {
            samtale = nil
            // Fokus eller «Ikke forstyrr» er Tors eget valg, ikke en feil
            if (error as? CXErrorCodeIncomingCallError)?.code != .filteredByDoNotDisturb {
                Feillogg.logg("ring", "Telefonsamtalen kunne ikke startes: \(error.localizedDescription)", feil: error)
            }
            return false
        }
        // Ikke svart etter 45 sekunder: legg på
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(45))
            if samtale == id, !svart { avslutt(id, grunn: .unanswered) }
        }
        return true
    }

    func si(_ tekst: String) async {
        guard !Task.isCancelled, samtale != nil else { return }
        let y = AVSpeechUtterance(string: tekst)
        y.voice = AVSpeechSynthesisVoice(language: "nb-NO")
        await withCheckedContinuation { c in
            lestFerdig = c
            stemme.speak(y)
        }
    }

    /// Venter på «gjort» eller «ikke nå». nil = hørte ikke noe av det.
    func vent() async -> RingSvar? {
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
            try? await Task.sleep(for: .milliseconds(600))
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
        try? AVAudioSession.sharedInstance().setCategory(.playAndRecord, mode: .voiceChat)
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
