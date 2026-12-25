import Foundation
import Felles

/// Skriver kalenderen og været til widgetene på Mac når noe endres. Selve bildet lages av `Widgetskriver`, som på iPhone
/// (der har `WidgetBridge` også klokka og vaktdetaljene fra Jobb).
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    weak var calendar: CalendarStore?
    var weather: [Date: DayWeather] = [:]

    private let widgeter = Widgetskriver()
    private var venter: Task<Void, Never>?

    /// Venter til det har vært stille et sekund, så en henting med mange endringer gir én skriving
    func scheduleWrite() {
        if Skjermtest.på { return }
        venter?.cancel()
        venter = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, let store = self.calendar else { return }
            self.widgeter.skriv(store, vaer: self.weather)
        }
    }
}
