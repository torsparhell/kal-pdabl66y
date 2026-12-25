import Foundation

/// Skriver kalenderdata og vær til widgetene når noe endres i appen.
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()

    weak var calendar: CalendarStore?
    var weather: [Date: DayWeather] = [:]

    /// Samler opp endringer og skriver én gang. Venter til det har vært stille et øyeblikk (en henting gir mange
    /// endringer på rad), i stedet for en fast pause etter den første (gjennomgang 21.12.2026).
    private var venter: Task<Void, Never>?
    func scheduleWrite() {
        venter?.cancel()
        venter = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.write()
        }
    }

    private func write() {
        if Skjermtest.på { return }
        guard let store = calendar else { return }
        let start = CalendarMath.cal.startOfDay(for: Date())
        // Detaljene fra Jobb leses fra nøkkelringen ÉN gang per skriving og sendes videre (ytelse 22.12.2026:
        // før tre lesinger på hovedtråden etter hver kalenderendring)
        let harJobb = store.calendars.contains { JobbSynk.erJobb($0.name) }
        let jobb = harJobb ? JobbDetaljer.load() : nil
        // Widgetene på iPhone
        widgeter.skriv(store, vaer: weather)
        // Apple Watch: en uke tilbake og to måneder fram, så du kan bla med kronen (6.12.2026)
        let klokke = Widgetskriver.bilde(store, vaer: weather, from: CalendarMath.add(.day, -7, to: start), days: 70, jobb: jobb)
        let klokkeBilde = Widgetskriver.avtrykk(klokke, dag: start)
        // Uendret, men hentet på nytt fra Google minst en halvtime etter forrige pakke: send likevel. Ellers sto klokka med
        // et gammelt tidspunkt og sa «Fra 09:12», selv om kalenderen nettopp var sjekket (kontroll 22.12.2026)
        let ferskere = (store.sistHentet ?? .distantPast).timeIntervalSince(sistKlokkeTid) > 1800
        if klokkeBilde != sistKlokke || ferskere {
            sistKlokke = klokkeBilde
            sistKlokkeTid = klokke.updated
            KlokkeSynk.shared.send(klokke)
        }
        // Detaljene fra Jobb lagres også i selve kalenderhendelsen i Google (Tor 7.12.2026)
        JobbSynk.shared.kjør(store, jobb: jobb)
    }

    private let widgeter = Widgetskriver()
    private var sistKlokke: Int?
    private var sistKlokkeTid = Date.distantPast
}
