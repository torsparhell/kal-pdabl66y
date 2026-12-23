import SwiftUI

/// Nattevakter i Jobb-kalenderen i månedsvisningen (Tor 8.12.2026, skisse «bare jobbnettene»):
/// båndet er én dag bredt og midtstilt på midten av vakta, så det ligger over datoskiftet –
/// halvveis i kvelden den starter og halvveis i morgenen den slutter. To netter på rad får
/// da plass på samme linje. Alle andre bånd tegnes som før, over hele dager.
enum Nattbaand {
    /// Kalenderen med turnusen. Kjennes igjen på navnet, så den virker også når den flyttes
    /// til en annen konto.
    static let jobbKalender = "Tor jobbkalender"

    /// Hendelse med klokkeslett i Jobb-kalenderen som går over midnatt og varer under 20 timer
    static func gjelder(_ e: CalEvent, kalenderNavn: String?) -> Bool {
        guard kalenderNavn == jobbKalender, !e.allDay else { return false }
        let varighet = e.end.timeIntervalSince(e.start)
        guard varighet > 0, varighet < 20 * 3600 else { return false }
        if starterOmNatta(e) { return true }
        let siste = e.end.addingTimeInterval(-1)
        return !CalendarMath.cal.isDate(e.start, inSameDayAs: siste)
    }

    /// Vakt som begynner etter midnatt og før 04:00 (Tor 23.12.2026: «de alltid vises som nattevakter fra dagen før»).
    /// 01:07 på en fredag er natta fra torsdag til fredag.
    static func starterOmNatta(_ e: CalEvent) -> Bool {
        !e.allDay && CalendarMath.cal.component(.hour, from: e.start) < 4
    }

    /// Så langt etter midnatt midten av en vanlig nattevakt (22–07) ligger, i dagbredder
    private static let vanligMidte = 0.1

    /// Plassen i dagkolonner (0 = starten av første dag i raden): midten av vakta ± en halv dag,
    /// klippet til raden.
    static func plass(_ e: CalEvent, forsteDag: Date, dager: Int = 7) -> (fra: Double, til: Double) {
        let m = midte(e, forsteDag: forsteDag)
        return (max(0, m - 0.5), min(Double(dager), m + 0.5))
    }

    /// Slutten av en vakt fra uka før: båndet begynner på søndag, og bare resten ligger på mandag
    static func erSlutten(_ e: CalEvent, forsteDag: Date) -> Bool { midte(e, forsteDag: forsteDag) < 0.5 }

    // MARK: Dobbeltturer (Tor 23.12.2026)

    /// Så langt inn i den siste dagen en dobbelttur tegnes. Med dagen den starter blir det 1,48 dagbredder: akkurat
    /// nok til «Kristiansand» på iPhone, og omtrent der nattevaktene slutter. Samme lengde for alle steder.
    static let dobbeltturSlutt = 0.48
    static let kortDobbelttur = "kalenderKortDobbelttur"

    /// Tur i Jobb-kalenderen med overnatting (20 timer eller mer) som slutter før kl. 12 den siste dagen
    static func erDobbelttur(_ e: CalEvent, kalenderNavn: String?) -> Bool {
        guard kalenderNavn == jobbKalender, !e.allDay else { return false }
        let varighet = e.end.timeIntervalSince(e.start)
        guard varighet >= 20 * 3600, varighet < 72 * 3600 else { return false }
        let siste = e.end.addingTimeInterval(-1)
        return !CalendarMath.cal.isDate(e.start, inSameDayAs: siste) && CalendarMath.cal.component(.hour, from: siste) < 12
    }

    /// Dagkolonnen hendelsen slutter i (0 = første dag i raden)
    static func sluttKolonne(_ e: CalEvent, forsteDag: Date) -> Int {
        let cal = CalendarMath.cal
        return cal.dateComponents([.day], from: cal.startOfDay(for: forsteDag),
                                  to: cal.startOfDay(for: e.end.addingTimeInterval(-1))).day ?? 0
    }

    /// Bredden (i dagkolonner) som trengs for å vise hele navnet i et bånd med 11 punkts halvfet skrift
    static func breddeForTekst(_ tittel: String, dagbredde: Double) -> Double {
        min(3, (Double(tittel.count) * 6.2 + 11) / dagbredde)
    }

    private static func midte(_ e: CalEvent, forsteDag: Date) -> Double {
        let cal = CalendarMath.cal
        // Begynner vakta etter midnatt, står båndet likt med de andre nattevaktene
        if starterOmNatta(e) {
            let dagNr = cal.dateComponents([.day], from: cal.startOfDay(for: forsteDag), to: cal.startOfDay(for: e.start)).day ?? 0
            return Double(dagNr) + vanligMidte
        }
        let midt = e.start.addingTimeInterval(e.end.timeIntervalSince(e.start) / 2)
        let dagStart = cal.startOfDay(for: midt)
        let dagNr = cal.dateComponents([.day], from: cal.startOfDay(for: forsteDag), to: dagStart).day ?? 0
        let andel = min(1, max(0, midt.timeIntervalSince(dagStart) / 86400))
        return Double(dagNr) + andel
    }
}

/// Slutten av en vakt fra søndag, på mandagen i neste uke (Tor 23.12.2026). Skjult som standard.
enum Vaktslutt: String, CaseIterable {
    case skjult, avkortet, heleTeksten
    static let nokkel = "kalenderVaktslutt"

    var navn: String {
        switch self {
        case .skjult: "Ikke vis"
        case .avkortet: "Avkortet"
        case .heleTeksten: "Hele teksten"
        }
    }
}

/// Hvordan slutten tegnes når den vises, så det er lett å se at den kommer fra uka før (Tor 23.12.2026)
enum VaktsluttStil: String, CaseIterable {
    case skravert, lysere, vanlig
    static let nokkel = "kalenderVaktsluttStil"

    var navn: String {
        switch self {
        case .skravert: "Skravert"
        case .lysere: "Lysere farge"
        case .vanlig: "Som andre vakter"
        }
    }

    /// Hvor sterk bakgrunnen er, sammenlignet med et vanlig bånd
    var styrke: Double { self == .vanlig ? 1 : self == .skravert ? 0.6 : 0.4 }
}

/// Skrå streker i vaktas farge
struct Skravering: View {
    let farge: Color

    var body: some View {
        Canvas { ctx, st in
            var strek = Path()
            var x = -st.height
            while x < st.width {
                strek.move(to: CGPoint(x: x, y: st.height))
                strek.addLine(to: CGPoint(x: x + st.height, y: 0))
                x += 5
            }
            ctx.stroke(strek, with: .color(farge.opacity(0.35)), lineWidth: 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Valgene i Innstillinger – samme rader i Almanakk og Brev, iPhone og Mac
struct VaktsluttValg: View {
    @AppStorage(Vaktslutt.nokkel) private var valg = Vaktslutt.skjult
    @AppStorage(VaktsluttStil.nokkel) private var stil = VaktsluttStil.skravert
    @AppStorage(Nattbaand.kortDobbelttur) private var kortDobbelttur = true

    var body: some View {
        Toggle("Kort slutt på dobbeltturer", isOn: $kortDobbelttur)
        Picker("Vaktslutt på mandag", selection: $valg) {
            ForEach(Vaktslutt.allCases, id: \.self) { Text($0.navn).tag($0) }
        }
        if valg != .skjult {
            Picker("Utseende på vaktslutt", selection: $stil) {
                ForEach(VaktsluttStil.allCases, id: \.self) { Text($0.navn).tag($0) }
            }
        }
    }
}
