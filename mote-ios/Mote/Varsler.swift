import Foundation
import UserNotifications

// Varsler (Tor sa ja 20.12.2026, fra grenen forslag/moter-varsler): i Møter, felles for iPhone og Mac.
// 1. «Møtet starter om 15 minutter» – planlegges lokalt på enheten for møter de neste 14 dagene (ikke heldagsmøter).
// 2. «Nye sakspapirer» – når en henting finner dokumenter som ikke var der før. De nye lastes ned med en gang,
//    så de kan leses uten nett (lesing uten nett for møter de neste 14 dagene fantes fra før, se Store.forbered).
// Trykk på varselet åpner møtet (moter://mote/<id>, samme vei som «Åpne i Møter» fra Brev).
// Ingen server og ingen KI – alt skjer på enheten. Av/på: brytere i Innstillinger (nøklene under, standard på).
@MainActor
final class Varsler: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Varsler()
    static let startNokkel = "varselMoteStarter"
    static let papirNokkel = "varselNyePapirer"

    weak var store: Store?
    private let senter = UNUserNotificationCenter.current()
    /// Sette dokumenter i den rekkefølgen de ble sett, så de ELDSTE faller ut når lista blir lang
    /// (gk-mote-2-17: før ble et uordnet Set kuttet, og tilfeldige id-er forsvant og ga nye varsler).
    private static let settNokkel = "varselSetteDokumenter"
    private var settListe: [String] {
        get { UserDefaults.standard.stringArray(forKey: Self.settNokkel) ?? [] }
        set { UserDefaults.standard.set(Array(newValue.suffix(5000)), forKey: Self.settNokkel) }
    }

    /// Dokumenter Tor har lagt inn selv: merkes som sett med en gang, så de ikke gir varsel (gk-mote-2-02)
    func merkSett(_ ider: [String]) {
        var l = settListe
        let kjent = Set(l)
        l += ider.filter { !kjent.contains($0) }
        settListe = l
    }

    static func paa(_ nokkel: String) -> Bool { UserDefaults.standard.object(forKey: nokkel) as? Bool ?? true }

    /// Kalles når Tor er innlogget. Spør om lov én gang (iOS husker svaret).
    func start(_ store: Store) {
        self.store = store
        senter.delegate = self
        Task { _ = try? await senter.requestAuthorization(options: [.alert, .sound, .badge]) }
    }

    /// Legger varslene om møtestart på nytt ut fra møtelista. Kalles etter hver henting av møtene.
    func planlegg(_ moter: [Mote]) {
        if SBStart.navn != "" { return }
        Task {
            let gamle = await senter.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("start-") }
            senter.removePendingNotificationRequests(withIdentifiers: gamle)
            guard Self.paa(Self.startNokkel) else { return }
            let grense = Date().addingTimeInterval(14 * 86400)
            for m in moter.prefix(40) where !m.erHeldag {
                guard let start = m.startDato, start < grense else { continue }
                let naar = start.addingTimeInterval(-15 * 60)
                guard naar > Date() else { continue }
                let innhold = UNMutableNotificationContent()
                innhold.title = "Møtet starter om 15 minutter"
                innhold.body = [m.tittel, m.sted].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
                innhold.sound = .default
                innhold.userInfo = ["lenke": "moter://mote/\(m.id)"]
                let k = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: naar)
                try? await senter.add(UNNotificationRequest(identifier: "start-\(m.id)", content: innhold,
                    trigger: UNCalendarNotificationTrigger(dateMatching: k, repeats: false)))
            }
        }
    }

    /// Kalles når dokumentene til et møte er hentet. Første gang et møte hentes, merkes alt som sett uten varsel.
    func dokumenterHentet(_ mote: Mote?, gamle: [Dokument]?, nye: [Dokument]) {
        if SBStart.navn != "" { return }
        let s = Set(settListe)
        // Det som lå i lageret fra før (også på disken fra forrige oppstart) er ikke nytt (gk-mote-2-03: første
        // oppdatering etter at varslene kom, ga en byge varsler fordi lista over sette var tom)
        let fraFor = Set((gamle ?? []).map(\.id))
        let ukjente = nye.filter { !s.contains($0.id) && !fraFor.contains($0.id) }
        merkSett(nye.map(\.id))
        guard let mote, gamle != nil, !ukjente.isEmpty, mote.erKommende, Self.paa(Self.papirNokkel) else { return }
        let innhold = UNMutableNotificationContent()
        innhold.title = ukjente.count == 1 ? "Nytt sakspapir" : "\(ukjente.count) nye sakspapirer"
        innhold.subtitle = mote.tittel
        innhold.body = ukjente.prefix(3).map(\.filnavn).joined(separator: "\n")
        innhold.sound = .default
        innhold.userInfo = ["lenke": "moter://mote/\(mote.id)"]
        senter.add(UNNotificationRequest(identifier: "papir-\(mote.id)-\(Date().timeIntervalSince1970)",
                                         content: innhold, trigger: nil))
    }

    // Varselet vises også når appen er åpen
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async
        -> UNNotificationPresentationOptions { [.banner, .sound] }

    // Trykk på varselet: åpne møtet. Ferdig-svar i stedet for `async`: async-utgaven svarer iOS fra en bakgrunnstråd, og
    // UIKit kan da stoppe appen (krasjet i Gjøreliste 21.12.2026). Svaret gis alltid på hovedtråden.
    nonisolated func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive svar: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let lenke = svar.notification.request.content.userInfo["lenke"] as? String
        Task { @MainActor in
            if let url = lenke.flatMap(URL.init(string:)), let store = Varsler.shared.store { _ = Dokumentlenke.shared.apne(url, store: store) }
            completionHandler()
        }
    }
}
