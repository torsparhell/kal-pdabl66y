import SwiftUI

/// Søk etter hendelser, som i Apples Kalender: treff gruppert per dag, kommende først og så tidligere.
/// Viser treff blant det som allerede er hentet med en gang, og fyller på fra Google etter en kort pause.
struct EventSearchView: View {
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    /// «Åpne» fra langt trykk
    @State private var apenFraMeny: CalEvent?
    @State private var text = ""
    @State private var searchActive = true
    @State private var results: [CalEvent] = []
    @State private var searching = false
    @State private var error: String?
    @State private var searchedFor = ""
    @State private var omSok = 0

    var body: some View {
        List {
            // Noen kalendere svarte ikke: si det, så Tor ikke tror hendelsen mangler (gjennomgang 21.12.2026)
            if !calendar.sokManglet.isEmpty && !trimmed.isEmpty && !searching {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Søket fant kanskje ikke alt").font(.subheadline.weight(.semibold))
                            Text("Svarte ikke: " + calendar.sokManglet.joined(separator: ", "))
                                .font(.footnote).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        Button { omSok += 1 } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise", hoyde: 30) }
                            .buttonStyle(.bordered).controlSize(.small)
                    }
                }
            }
            if !upcoming.isEmpty {
                daySections(upcoming)
            }
            if !earlier.isEmpty {
                daySections(earlier.reversed(), firstLabel: "Tidligere")
            }
        }
        .listStyle(.plain)
        .overlay { emptyState }
        .navigationDestination(item: $apenFraMeny) { EventDetailView(eventID: $0.id) }
        .navigationTitle("Søk")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $text, isPresented: $searchActive,
                    placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Tittel, sted, notat eller person")
        .autocorrectionDisabled()
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Lukk søk")
            }
        }
        // Avbryter Tor søket (krysset ved søkefeltet) uten å ha skrevet noe, lukkes arket
        .onChange(of: searchActive) { _, active in
            if !active && trimmed.isEmpty { dismiss() }
        }
        .task(id: "\(text)#\(omSok)") { await runSearch() }
    }

    // MARK: Lister

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var startOfToday: Date { CalendarMath.cal.startOfDay(for: Date()) }

    /// Hendelser som ikke er over ennå
    private var upcoming: [(Date, [CalEvent])] {
        grouped(results.filter { $0.end > Date() || $0.start >= startOfToday })
    }

    private var earlier: [(Date, [CalEvent])] {
        grouped(results.filter { !($0.end > Date() || $0.start >= startOfToday) })
    }

    private func grouped(_ list: [CalEvent]) -> [(Date, [CalEvent])] {
        let byDay = Dictionary(grouping: list) { CalendarMath.cal.startOfDay(for: $0.start) }
        return byDay.keys.sorted().map { day in
            (day, byDay[day]!.sorted { ($0.allDay ? 0 : 1, $0.start, $0.title) < ($1.allDay ? 0 : 1, $1.start, $1.title) })
        }
    }

    @ViewBuilder
    private func daySections(_ groups: [(Date, [CalEvent])], firstLabel: String? = nil) -> some View {
        ForEach(groups, id: \.0) { day, events in
            Section {
                ForEach(events) { event in
                    NavigationLink {
                        EventDetailView(eventID: event.id)
                    } label: {
                        row(event)
                    }
                    .hendelsemeny(event) { apenFraMeny = event }   // langt trykk (forslag 20.12.2026)
                }
            } header: {
                VStack(alignment: .leading, spacing: 6) {
                    // «Tidligere» over den første dagen som er passert, som i Apples Kalender
                    if let firstLabel, day == groups.first?.0 {
                        Text(firstLabel).font(.title3.bold()).foregroundStyle(.primary)
                    }
                    Text(dayTitle(day))
                }
            }
        }
    }

    private func row(_ event: CalEvent) -> some View {
        let cal = calendar.calendar(event.calendarKey)
        return HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(cal?.color ?? Theme.accent)
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.body.weight(.medium))
                Text(timeText(event)).font(.subheadline).foregroundStyle(.secondary)
                if let location = event.location, !location.isEmpty {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if let cal {
                    Text(cal.name).font(.caption2).foregroundStyle(cal.text(for: scheme))
                }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var emptyState: some View {
        if trimmed.isEmpty {
            ContentUnavailableView("Søk i kalenderne",
                                   systemImage: "magnifyingglass",
                                   description: Text("Finner hendelser fem år tilbake og to år fram i kalenderne som vises."))
        } else if results.isEmpty {
            if searching {
                ProgressView("Søker")
            } else if let error {
                ContentUnavailableView("Søket feilet", systemImage: "exclamationmark.triangle",
                                       description: Text(error))
            } else if searchedFor == trimmed {
                ContentUnavailableView.search(text: trimmed)
            }
        }
    }

    // MARK: Søk

    private func runSearch() async {
        let query = trimmed
        error = nil
        guard !query.isEmpty else {
            results = []
            searchedFor = ""
            searching = false
            return
        }
        searching = true
        // Det som allerede er hentet, etter en kort pause så raske tastetrykk avbryter hverandre, og med selve
        // søket utenfor hovedtråden (ytelse 22.12.2026: før ble alle hendelsene gjennomsøkt for hvert tegn)
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        let lokale = await calendar.lokaleTreff(query)
        guard !Task.isCancelled else { return }
        results = merged(lokale, [])
        // Vent litt til Tor har skrevet ferdig før vi spør Google
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        do {
            let remote = try await calendar.search(query)
            guard !Task.isCancelled else { return }
            let etter = await calendar.lokaleTreff(query)
            guard !Task.isCancelled else { return }
            results = merged(etter, remote)
        } catch {
            guard !Task.isCancelled else { return }
            self.error = KalenderApp.beskriv(error)
        }
        searching = false
        searchedFor = query
    }

    private func merged(_ a: [CalEvent], _ b: [CalEvent]) -> [CalEvent] {
        var seen = Set<String>()
        return (a + b).filter { seen.insert($0.id).inserted }
    }

    // MARK: Tekst

    private func dayTitle(_ day: Date) -> String {
        let sameYear = CalendarMath.cal.isDate(day, equalTo: Date(), toGranularity: .year)
        let f = KalFmt.nb(sameYear ? "EEEE d. MMMM" : "EEEE d. MMMM yyyy")
        var title = f.string(from: day).capitalizedFirst
        if CalendarMath.cal.isDateInToday(day) { title = "I dag – " + title }
        else if CalendarMath.cal.isDateInTomorrow(day) { title = "I morgen – " + title }
        return title
    }

    private func timeText(_ e: CalEvent) -> String {
        if e.allDay {
            let last = CalendarMath.add(.day, -1, to: e.end)
            guard last > e.start, !CalendarMath.cal.isDate(last, inSameDayAs: e.start) else { return "Hele dagen" }
            return "Hele dagen, til \(KalFmt.nb("d. MMM").string(from: last))"
        }
        let f = KalFmt.nb("HH:mm")
        if CalendarMath.cal.isDate(e.start, inSameDayAs: e.end) {
            return "\(f.string(from: e.start))–\(f.string(from: e.end))"
        }
        let d = KalFmt.nb("d. MMM HH:mm")
        return "\(f.string(from: e.start)) – \(d.string(from: e.end))"
    }
}
