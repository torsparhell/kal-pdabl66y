import SwiftUI

/// «Kalendere og sett» som i Fantastical: velg sett øverst, slå kalendere av/på i settet under.
struct CalendarsAndSetsView: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @State private var editingSet: UUID?
    @State private var editMode: EditMode = .inactive
    /// Settet som er bedt slettet – spør først (Tor 12.12.2026)
    @State private var slettSett: CalendarSet?
    /// Kalles når et sett er valgt. Arket fra kalenderen lukker seg da (Tor 12.12.2026).
    var onValgt: (() -> Void)? = nil
    /// Valgfri rad øverst som appen selv sender inn, f.eks. «Logg inn for synk» i Almanakk (12.12.2026). Brev sender ingen.
    var topp: AnyView? = nil

    var body: some View {
        List {
            if let topp { Section { topp } }
            Section("Kalendersett") {
                setRow(name: "Alle kalendere", subtitle: nil, selected: settings.activeCalendarSet == nil, id: nil)
                ForEach(settings.calendarSets) { set in
                    setRow(name: set.name.isEmpty ? "Uten navn" : set.name,
                           subtitle: set.calendarKeys.count == 1 ? "1 kalender" : "\(set.calendarKeys.count) kalendere",
                           selected: settings.activeCalendarSet == set.id, id: set.id)
                }
                .onDelete { offsets in
                    // Spør først – et sett kan ikke hentes tilbake (Tor 12.12.2026)
                    if let i = offsets.first, settings.calendarSets.indices.contains(i) {
                        slettSett = settings.calendarSets[i]
                    }
                }
                .onMove { settings.calendarSets.move(fromOffsets: $0, toOffset: $1) }
            }

            ForEach(calendar.googleAccounts) { account in
                Section(account.email) {
                    if calendar.needsAccess.contains(account.id) {
                        Button("Gi \(KalenderApp.navn) tilgang til kalenderen") {
                            Task { await calendar.grantAccess(account) }
                        }
                    }
                    ForEach(calendar.calendars.filter { $0.accountID == account.id }) { c in
                        calendarRow(c)
                    }
                }
            }

            if calendar.googleAccounts.isEmpty {
                Text("Kalenderen hentes fra Gmail-kontoer med Google-innlogging. Legg til Gmail-kontoen først.")
                    .foregroundStyle(.secondary)
            }

            if !calendar.writableCalendars.isEmpty {
                Section {
                    Picker("Standardkalender", selection: Binding(
                        get: { calendar.defaultCalendar?.id ?? "" },
                        set: { settings.defaultCalendar = $0 })
                    ) {
                        ForEach(calendar.writableCalendars) { c in
                            Text(c.name).tag(c.id)
                        }
                    }
                } footer: {
                    Text("Nye hendelser og forslag fra e-post legges her, men du kan alltid velge en annen.")
                }
            }

            // Skjulte hendelser (3.12.2026): vis dem igjen
            if !settings.hiddenEvents.isEmpty {
                Section {
                    Button("Vis skjulte hendelser igjen") { calendar.visAlleSkjulte() }
                } footer: {
                    Text(settings.hiddenEvents.count == 1
                         ? "1 hendelse er skjult med «Skjul»."
                         : "\(settings.hiddenEvents.count) hendelser er skjult med «Skjul».")
                }
            }

            // Feilen står i banneret øverst (gjennomgang 21.12.2026: vistes to ganger)
        }
        .environment(\.editMode, $editMode)
        .navigationTitle("Kalendere og sett")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(editMode.isEditing ? "Ferdig" : "Rediger") {
                    withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                // Bare når den gjør noe: et sett er valgt og mangler kalendere (Tor 12.12.2026)
                if kanViseAlle {
                    // Med symbol havner den i søylen på Duo; som ren tekst fløt den oppå lista (25.12.2026)
                    Button { showAll() } label: { Label("Vis alle", systemImage: "checklist.checked") }
                }
                Spacer()
                Button {
                    let set = CalendarSet(name: "Nytt sett", calendarKeys: visibleKeys)
                    settings.calendarSets.append(set)
                    settings.activeCalendarSet = set.id
                    editingSet = set.id
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Nytt kalendersett")
            }
        }
        .navigationDestination(item: $editingSet) { id in
            if let index = settings.calendarSets.firstIndex(where: { $0.id == id }) {
                CalendarSetEditor(set: $settings.calendarSets[index])
            }
        }
        .confirmationDialog("", isPresented: Binding(get: { slettSett != nil }, set: { if !$0 { slettSett = nil } }),
                            presenting: slettSett) { sett in
            Button("Slett kalendersettet «\(sett.name.isEmpty ? "Uten navn" : sett.name)»", role: .destructive) {
                if settings.activeCalendarSet == sett.id { settings.activeCalendarSet = nil }
                settings.calendarSets.removeAll { $0.id == sett.id }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .task { await calendar.loadCalendarsIfNeeded() }
        .refreshable { await calendar.loadCalendars() }
    }

    // MARK: Rader

    private func setRow(name: String, subtitle: String?, selected: Bool, id: UUID?) -> some View {
        HStack(spacing: 14) {
            // Trykk velger settet og lukker arket (Tor 12.12.2026)
            Button {
                settings.activeCalendarSet = id
                if !editMode.isEditing { onValgt?() }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selected ? Color.gray : Color.secondary.opacity(0.6))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(name).multilineTextAlignment(.leading)
                        if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if let id {
                Button("Endre") { editingSet = id }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Endre \(name)")
            }
        }
    }

    /// «Vis alle» gjør bare noe når et sett er valgt og ikke alt har alle kalenderne
    private var kanViseAlle: Bool {
        guard let set = calendar.activeSet else { return false }
        return calendar.calendars.contains { !set.calendarKeys.contains($0.id) }
    }

    private var visibleKeys: [String] {
        if let set = calendar.activeSet { return set.calendarKeys }
        return calendar.calendars.map(\.id)
    }

    private func isVisible(_ c: GCalendar) -> Bool { visibleKeys.contains(c.id) }

    private func calendarRow(_ c: GCalendar) -> some View {
        let on = isVisible(c)
        return Button { toggle(c) } label: {
          HStack(spacing: 14) {
            ZStack {
                Circle().stroke(c.color, lineWidth: 2.5).frame(width: 26, height: 26)
                if on {
                    Circle().fill(c.color).frame(width: 26, height: 26)
                    Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(c.name)
                if !c.writable { Text("Bare lesetilgang").font(.subheadline).foregroundStyle(.secondary) }
            }
            Spacer()
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Slår en kalender av/på i settet som vises. Står «Alle kalendere» valgt, lages «Mitt kalendersett».
    private func toggle(_ c: GCalendar) {
        if let index = settings.calendarSets.firstIndex(where: { $0.id == settings.activeCalendarSet }) {
            if settings.calendarSets[index].calendarKeys.contains(c.id) {
                settings.calendarSets[index].calendarKeys.removeAll { $0 == c.id }
            } else {
                settings.calendarSets[index].calendarKeys.append(c.id)
            }
        } else {
            let keys = calendar.calendars.map(\.id).filter { $0 != c.id }
            // Alltid et nytt sett – et «Mitt kalendersett» som finnes fra før, overskrives ikke (gjennomgang 7.12.2026)
            let set = CalendarSet.mitt(alleUnntatt: keys, blant: settings.calendarSets)
            settings.calendarSets.append(set)
            settings.activeCalendarSet = set.id
        }
    }

    private func showAll() {
        if let index = settings.calendarSets.firstIndex(where: { $0.id == settings.activeCalendarSet }) {
            settings.calendarSets[index].calendarKeys = calendar.calendars.map(\.id)
        }
    }
}

/// Arket som åpnes fra sidemenyen i kalenderen
struct CalendarsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showSettings = false
    /// Valgfri rad øverst i arket (se CalendarsAndSetsView.topp)
    var topp: AnyView? = nil
    /// Almanakk har Innstillinger bak tannhjulet øverst i søylen (Tor 20.12.2026); Brev har dem fortsatt her
    var visInnstillinger: Bool = true

    init(topp: AnyView? = nil, visInnstillinger: Bool = true) { self.topp = topp; self.visInnstillinger = visInnstillinger }

    var body: some View {
        NavigationStack {
            CalendarsAndSetsView(onValgt: { dismiss() }, topp: topp)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button { dismiss() } label: { Image(systemName: "xmark") }
                            .accessibilityLabel("Lukk")
                    }
                    // Brev: Innstillinger her (Tor 30.11.2026). Almanakk: tannhjul i søylen (Tor 20.12.2026)
                    if visInnstillinger {
                        ToolbarItem(placement: .topBarLeading) {
                            Button { showSettings = true } label: { Image(systemName: "gearshape") }
                                .accessibilityLabel("Innstillinger")
                        }
                    }
                }
                .sheet(isPresented: $showSettings) { SettingsView() }
        }
    }
}

/// Innstillinger → Kalendere
struct CalendarSettingsView: View {
    var body: some View { CalendarsAndSetsView() }
}

/// Velg navn og kalendere for ett sett.
struct CalendarSetEditor: View {
    @Binding var set: CalendarSet
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        List {
            Section("Navn") {
                TextField("Navn på settet", text: $set.name)
            }
            if KalenderApp.hurtigknapper {
                Section {
                    Picker("Knapp i søylen", selection: $set.ikon) {
                        Text("Ingen").tag(String?.none)
                        ForEach(CalendarSet.ikoner, id: \.symbol) { i in
                            Label(i.navn, systemImage: i.symbol).tag(String?.some(i.symbol))
                        }
                    }
                    .pickerStyle(.navigationLink)
                } footer: {
                    Text("Settet får en egen knapp ved siden av Kalendere. Trykk for å vise settet, og trykk igjen for å gå tilbake til alle kalendere.")
                }
            }
            ForEach(calendar.googleAccounts) { account in
                Section(account.email) {
                    ForEach(calendar.calendars.filter { $0.accountID == account.id }) { c in
                        Toggle(isOn: Binding(
                            get: { set.calendarKeys.contains(c.id) },
                            set: { on in
                                if on {
                                    if !set.calendarKeys.contains(c.id) { set.calendarKeys.append(c.id) }
                                } else {
                                    set.calendarKeys.removeAll { $0 == c.id }
                                }
                            })
                        ) {
                            Label {
                                Text(c.name)
                            } icon: {
                                Image(systemName: "circle.fill").foregroundStyle(c.color)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(set.name.isEmpty ? "Kalendersett" : set.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
