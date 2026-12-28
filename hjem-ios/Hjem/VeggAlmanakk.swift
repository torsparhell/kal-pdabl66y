import SwiftUI
import Felles

/// Almanakks vær gir beskjed til widgetene sine; Hjemme har ingen av dem, så her gjør det ingenting
@MainActor
final class WidgetBridge {
    static let shared = WidgetBridge()
    var weather: [Date: DayWeather] = [:]
    func scheduleWrite() {}
}

/// Den felles kalenderlista kan åpne Almanakks innstillinger; Hjemme viser aldri den knappen
struct SettingsView: View {
    var body: some View { CalendarSettingsView() }
}

/// Kalenderflisa ER Almanakk (Tor 27.12.2026): den felles månedsskjermen, med dagsliste, hendelseskort og ny hendelse.
struct VeggAlmanakk: View {
    var skjulte: Set<String> = []
    @Environment(\.flisBredde) private var bredde
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager
    @State private var ny: EventDraft?
    @State private var valgtDag = CalendarMath.cal.startOfDay(for: Date())

    var body: some View {
        CalendarMonthView(newEvent: $ny, valgtDag: $valgtDag, flytendeIDag: true)
            .environmentObject(lager)
            .environmentObject(lager.settings)
            .environmentObject(vegg.vær)
            // Full bredde er som den indre skjermen (måned og dag side om side), ellers som den ytre
            .environment(\.horizontalSizeClass, bredde == 3 ? .regular : .compact)
            .dynamicTypeSize(.large)
            .environment(\.visKalendernavn, false)
            .environment(\.dagskort, 22)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .onAppear { vegg.bareEgne(skjulte) }
            .onChange(of: skjulte) { _, s in vegg.bareEgne(s) }
            .onChange(of: lager.calendars.count) { _, _ in vegg.bareEgne(skjulte) }
    }
}

/// Kalender-flisa i Apples tradisjonelle stil: ukedag og dato stort, måneden med prikker, i dag og i morgen (Tor 27.12.2026).
struct VeggPrikkKalender: View {
    var skjulte: Set<String> = []
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager

    var body: some View {
        let cal = CalendarMath.cal
        let idag = cal.startOfDay(for: Date())
        let maned = CalendarMath.startOfMonth(idag)
        let start = CalendarMath.monday(of: maned)
        let slutt = CalendarMath.add(.month, 1, to: maned)
        // Aldri en halv uke: det som ikke får plass, forenkles i denne rekkefølgen
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 6) { stor(idag); måned(start, slutt, maned, idag); liste }
            VStack(alignment: .leading, spacing: 6) { lav(idag); måned(start, slutt, maned, idag); liste }
            VStack(alignment: .leading, spacing: 6) { lav(idag); måned(start, slutt, maned, idag) }
            VStack(alignment: .leading, spacing: 6) { lav(idag); uke(CalendarMath.monday(of: idag), maned, idag); liste }
            VStack(alignment: .leading, spacing: 6) { lav(idag); uke(CalendarMath.monday(of: idag), maned, idag) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func stor(_ idag: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(idag.formatted(.dateTime.weekday(.wide).locale(Dato.norsk)).uppercased())
                .font(.footnote.weight(.bold)).foregroundStyle(.red)
            Text("\(CalendarMath.cal.component(.day, from: idag))").font(.system(.largeTitle, weight: .light))
        }
        Text(idag.formatted(.dateTime.month(.wide).year().locale(Dato.norsk))).font(.headline).foregroundStyle(.red)
    }

    private func lav(_ idag: Date) -> some View {
        Text(idag.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Dato.norsk))).font(.headline).foregroundStyle(.red)
    }

    /// Minst én rad må få plass, ellers brukes en utgave uten lista
    private var liste: some View {
        VStack(alignment: .leading, spacing: 6) { VeggKalenderInnhold(skjulte: skjulte) }
            .frame(minHeight: 0, idealHeight: 80, maxHeight: .infinity, alignment: .topLeading)
    }

    private func rutenett(@ViewBuilder _ dager: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 4) {
            ForEach(Array(["M", "T", "O", "T", "F", "L", "S"].enumerated()), id: \.offset) {
                Text($0.element).font(.caption).foregroundStyle(.secondary)
            }
            dager()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func måned(_ start: Date, _ slutt: Date, _ maned: Date, _ idag: Date) -> some View {
        rutenett {
            ForEach(0..<42, id: \.self) { i in
                let d = CalendarMath.add(.day, i, to: start)
                if d < slutt || i % 7 != 0 && CalendarMath.add(.day, -(i % 7), to: d) < slutt {
                    rute(d, idag: d == idag, utenfor: !CalendarMath.cal.isDate(d, equalTo: maned, toGranularity: .month))
                }
            }
        }
    }

    private func uke(_ mandag: Date, _ maned: Date, _ idag: Date) -> some View {
        rutenett {
            ForEach(0..<7, id: \.self) { i in
                let d = CalendarMath.add(.day, i, to: mandag)
                rute(d, idag: d == idag, utenfor: !CalendarMath.cal.isDate(d, equalTo: maned, toGranularity: .month))
            }
        }
    }

    private func rute(_ d: Date, idag: Bool, utenfor: Bool) -> some View {
        VStack(spacing: 2) {
            Text("\(CalendarMath.cal.component(.day, from: d))")
                .font(.callout.weight(idag ? .bold : .regular))
                .foregroundStyle(idag ? .white : (utenfor ? Color.secondary : Color.primary))
                .frame(width: 26, height: 26)
                .background(idag ? Color.red : .clear, in: Circle())
            HStack(spacing: 2) {
                ForEach(vegg.egne(d, skjulte: skjulte).prefix(3)) { e in
                    Circle().fill(lager.calendar(e.calendarKey)?.color ?? Theme.accent).frame(width: 5, height: 5)
                }
            }
            .frame(height: 5)
        }
    }
}
