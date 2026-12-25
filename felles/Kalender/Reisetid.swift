// Reisetid i hendelseskortet (vedtatt 20.12.2026; på Mac fra 21.12.2026, derfor i felles/Kalender):
// «Tid å dra» som i Apple Kalender: under stedet i hendelseskortet står reisetiden med bil fra der du er nå
// og når du må dra. Knappen «Varsle» legger et lokalt varsel 5 minutter før du må dra – bare når Tor trykker,
// aldri av seg selv (regel 7.12.2026), og ingenting endres i Google-kalenderen.
// Vises bare for kommende hendelser de neste to døgnene med et ekte sted (ikke videomøter).
import SwiftUI
import MapKit
import UserNotifications

struct ReisetidRad: View {
    let event: CalEvent
    @State private var minutter: Int?
    @State private var varslet = false
    /// Kart fant ikke stedet eller posisjonen mangler: raden skjules i stedet for å stå på «Regner ut» for alltid
    /// (gjennomgang 21.12.2026)
    @State private var fantIkke = false

    private var aktuell: Bool {
        guard let sted = event.location?.trimmingCharacters(in: .whitespaces), !sted.isEmpty, !event.allDay else { return false }
        if sted.lowercased().hasPrefix("http") || event.videoURL != nil { return false }
        let om = event.start.timeIntervalSinceNow
        return om > 0 && om < 48 * 3600
    }
    private var draTid: Date? { minutter.map { event.start.addingTimeInterval(-Double($0) * 60) } }
    private var noekkel: String { Reisevarsel.nokkel(event.id) }

    var body: some View {
        if aktuell && !fantIkke {
            HStack(spacing: 8) {
                Image(systemName: "car.fill").foregroundStyle(.secondary).frame(width: 20)
                if let minutter, let draTid {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Reisetid ca. \(Self.varighet(minutter))").font(.subheadline)
                        Text("Dra kl. \(draTid.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Locale(identifier: "nb_NO"))))")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button { Task { await veksleVarsel() } } label: {
                        Label(varslet ? "Varsles" : "Varsle", systemImage: varslet ? "bell.fill" : "bell")
                            .font(.footnote.weight(.semibold))
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(varslet ? "Fjern varselet om når du må dra" : "Varsle meg når jeg må dra")
                    .sensoryFeedback(.selection, trigger: varslet)
                } else {
                    Text("Regner ut reisetid").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                }
            }
            .padding(.vertical, 2)
            .task(id: event.id) {
                // Varsel lagt før hendelsen ble flyttet, gjelder ikke lenger
                Reisevarsel.flyttet(event.id, nyStart: event.start)
                varslet = Reisevarsel.lagtFor(event.id) != nil
                let m = await Self.reisetid(til: event.location ?? "", ankomst: event.start)
                withAnimation(.snappy) { minutter = m; fantIkke = m == nil }
            }
        }
    }

    static func varighet(_ m: Int) -> String {
        m < 60 ? "\(m) min" : (m % 60 == 0 ? "\(m / 60) t" : "\(m / 60) t \(m % 60) min")
    }

    /// Bil fra der telefonen er nå. Finner ikke Kart stedet, returneres nil og raden blir stående med «Regner ut».
    static func reisetid(til sted: String, ankomst: Date) async -> Int? {
        if Skjermtest.på { return 85 }
        let sok = MKLocalSearch.Request()
        sok.naturalLanguageQuery = sted
        guard let mal = try? await MKLocalSearch(request: sok).start().mapItems.first else { return nil }
        let r = MKDirections.Request()
        r.source = .forCurrentLocation()
        r.destination = mal
        r.transportType = .automobile
        r.arrivalDate = ankomst
        guard let eta = try? await MKDirections(request: r).calculateETA() else { return nil }
        return max(1, Int((eta.expectedTravelTime / 60).rounded()))
    }

    private func veksleVarsel() async {
        let sentral = UNUserNotificationCenter.current()
        if varslet {
            Reisevarsel.fjern(event.id)
            varslet = false
            return
        }
        guard let draTid, let minutter else { return }
        _ = try? await sentral.requestAuthorization(options: [.alert, .sound])
        let innhold = UNMutableNotificationContent()
        innhold.title = "Tid å dra: \(event.title)"
        innhold.body = "Reisetid ca. \(Self.varighet(minutter)). Dra kl. \(draTid.formatted(date: .omitted, time: .shortened))."
        innhold.sound = .default
        let naar = max(draTid.addingTimeInterval(-5 * 60), Date().addingTimeInterval(60))
        let utloser = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: naar), repeats: false)
        try? await sentral.add(UNNotificationRequest(identifier: noekkel, content: innhold, trigger: utloser))
        varslet = true
        Reisevarsel.merk(event.id, start: event.start)
    }
}
