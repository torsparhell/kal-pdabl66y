import Foundation
import UIKit
import UserNotifications

// MARK: - Opptak på appnivå (Tor 1.12.2026)
// Opptakeren eies av SessionStore, ikke av opptaksskjermen. Da kan Tor gå tilbake til lista
// og lese tidligere referater mens opptaket går, og ingen lyd går tapt når han bytter skjerm.

extension SessionStore {
    var opptakPagar: Bool { opptaker?.isRecording ?? false }

    /// Opptaket som pågår, eller et nytt og tomt.
    func hentOpptaker() -> Recorder {
        if let r = opptaker, r.isRecording || !r.session.hasContent { return r }
        if let gammel = opptaker, ferdigstilles[gammel.session.id] == nil { gammel.frakoble() }
        let r = Recorder()
        r.onSessionChange = { [weak self, weak r] s in
            guard let self, s.hasContent, !self.erSlettet(s.id) else { return }
            var ny = s
            // Etter Stopp skriver Tor notater og tittel i lista, ikke i opptakeren: opptakerens kopi (som får de siste
            // tekstbitene og referatet) skal ikke skrive over dem (feiljakt 13.12.2026)
            if let r, !r.isRecording, let lagret = self.session(s.id) {
                ny.notes = lagret.notes
                if !lagret.title.isEmpty { ny.title = lagret.title }
            }
            self.upsert(ny)
        }
        r.koble()
        opptaker = r
        return r
    }

    func startOpptak(_ r: Recorder, chunk: Double) async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        r.chunkSeconds = chunk
        activeRecordingId = r.session.id
        await r.start()
    }

    /// Stopper og lager referatet når siste bit er transkribert, uansett hvilken skjerm som vises.
    func stoppOpptak(_ r: Recorder) {
        guard r.isRecording else { return }
        r.stop()
        let id = r.session.id
        ferdigstilles[id] = r
        if activeRecordingId == id { activeRecordingId = nil }
        Task {
            // Uten nett ligger bitene trygt i køen; referatet lages når de er ferdige
            while r.pending > 0 { try? await Task.sleep(for: .seconds(2)) }
            await oppsummer(r)
            ferdigstilles[id] = nil
            if opptaker !== r { r.frakoble() }
        }
    }

    func oppsummer(_ r: Recorder) async {
        // Slettet mens bitene ble ferdige: ikke lag referat (det skrev opptaket tilbake på telefonen og serveren)
        guard r.session.hasContent, session(r.session.id) != nil else { return }
        let id = r.session.id
        // Referatet lages av det som står i lista nå (notater og tittel skrevet etter Stopp er med)
        if let lagret = session(id) {
            if r.session.notes != lagret.notes { r.session.notes = lagret.notes }
            if !lagret.title.isEmpty, r.session.title != lagret.title { r.session.title = lagret.title }
        }
        oppsummerer.insert(id); oppsummeringsfeil[id] = nil
        do {
            let m = try await Gemini.summarize(r.session)
            r.session.summary = m
            if r.session.title.isEmpty, let t = m.title { r.session.title = t }
            // Varsel når referatet blir klart mens appen ligger i bakgrunnen (design-review 1.12.2026)
            if UIApplication.shared.applicationState != .active {
                let c = UNMutableNotificationContent()
                c.title = "Referatet er klart"
                c.body = r.session.title.isEmpty ? "Sammendraget er laget." : r.session.title
                c.sound = .default
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "referat-" + id, content: c, trigger: nil))
            }
        } catch { oppsummeringsfeil[id] = norskFeil(error) }
        oppsummerer.remove(id)
    }
}
