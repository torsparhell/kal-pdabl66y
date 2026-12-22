import SwiftUI

/// Kalendervinduet i Brev for Mac (Vindu → Kalender, ⌘⌥K). Fra 3.12.2026 bruker det de samme skjermene som
/// Almanakk for Mac (felles/KalenderSkjermerMac): måned, uke og dag, panel med dagen eller hendelsen, søk,
/// dra og slipp, hurtigvindu og skjema. Tor: «Som Almanakk + e-post».
struct MacKalenderVindu: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var weather: WeatherStore
    @ObservedObject var ui = MacUI.shared
    @Environment(\.scenePhase) private var scenePhase
    /// Slettevalgene vises (bare for serier og møter med andre)
    @State private var spørSlett = false

    var body: some View {
        innhold
            .inspector(isPresented: $ui.visPanel) {
                panel
                    .inspectorColumnWidth(min: 260, ideal: 310, max: 420)
            }
            .navigationTitle(ui.søk.isEmpty ? ui.tittel : "Søk")
            .toolbar { verktøy }
            .searchable(text: $ui.søk, isPresented: $ui.søkAktiv, placement: .toolbar, prompt: "Søk i hendelser")
            .sheet(item: $ui.dupliser) { e in DupliserArk(event: e) }
            .sheet(item: $ui.skjema, onDismiss: { ui.skjemaKalender = nil }) { draft in
                MacEventEditor(draft: draft, calendarKey: ui.skjemaKalender) { id in
                    if let id { ui.valgtHendelse = id }
                }
            }
            .sheet(isPresented: $ui.hurtig) { MacHurtigView() }
            // Samme boks og samme kode som hendelseskortet og Almanakk (felles/Kalender/SlettValg.swift, fe-almanakk-1):
            // enkle hendelser slettes med en gang med angre-boble, valgene kommer bare for serier og møter med andre.
            .onChange(of: ui.slettValgt) { _, på in
                guard på else { return }
                ui.slettValgt = false
                guard let e = valgt else { return }
                if SlettValg.trengerValg(e) { spørSlett = true } else { slett(e, .this) }
            }
            .slettValg(valgt, vises: $spørSlett,
                       slett: { e, omfang in slett(e, omfang) },
                       skjul: { e, serie in skjul(e, serie: serie) })
            .confirmationDialog("Flytt",
                                isPresented: Binding(get: { ui.flytting != nil }, set: { if !$0 { ui.flytting = nil } }),
                                titleVisibility: .hidden, presenting: ui.flytting) { f in
                Button("Flytt og send oppdatering til deltakerne") { MacFlytt.utfør(f.event, start: f.start, end: f.end, send: true, calendar: calendar) }
                Button("Flytt uten å sende") { MacFlytt.utfør(f.event, start: f.start, end: f.end, send: false, calendar: calendar) }
                Button("Avbryt", role: .cancel) {}
            } message: { f in
                Text("«\(f.event.title)» flyttes til \(f.start.formatted(.dateTime.weekday(.wide).day().month().hour().minute().locale(Locale(identifier: "nb_NO")))).")
            }
            .skjulAngreBoble(calendar)
            // Feilbanner øverst i stedet for popupen «Kalender», som i Almanakk (designgjennomgang 20.12.2026)
            .kalenderFeilbanner(calendar)
            .task(id: CalendarMath.monthKey(ui.dato)) {
                await calendar.loadCalendarsIfNeeded()
                await calendar.ensureLoaded(around: ui.dato, vist: true)
            }
            .task { await weather.refreshIfNeeded() }
            .onChange(of: scenePhase) { _, fase in
                // Hoppes over når forrige henting er under to minutter gammel og Tor ikke har endret noe, som i Almanakk
                if fase == .active { Task { await calendar.hentVedForgrunn(around: ui.dato) } }
            }
    }

    @ViewBuilder
    private var innhold: some View {
        if !ui.søk.trimmingCharacters(in: .whitespaces).isEmpty {
            MacSearchResults()
        } else {
            switch ui.visning {
            case .maaned, .liste: MacMonthView()   // Liste finnes bare i Almanakk
            case .uke: MacTimeGrid(days: (0..<7).map { CalendarMath.add(.day, $0, to: CalendarMath.monday(of: ui.dato)) })
            case .dag: MacTimeGrid(days: [ui.dato])
            }
        }
    }

    @ViewBuilder
    private var panel: some View {
        if let id = ui.valgtHendelse, calendar.event(id) != nil {
            MacEventDetail(eventID: id)
        } else {
            MacDayAgenda(day: ui.dato)
        }
    }

    @ToolbarContentBuilder
    private var verktøy: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button { ui.bla(-1) } label: { Image(systemName: "chevron.left") }
                .keyboardShortcut(.leftArrow, modifiers: .command)
                .help("Forrige (⌘←)")
            Button("I dag") { ui.iDag() }
                .keyboardShortcut("t", modifiers: .command)
                .help("Gå til i dag (⌘T)")
            Button { ui.bla(1) } label: { Image(systemName: "chevron.right") }
                .keyboardShortcut(.rightArrow, modifiers: .command)
                .help("Neste (⌘→)")
        }
        ToolbarItem(placement: .principal) {
            Picker("Visning", selection: $ui.visning) {
                ForEach(Visning.iBrev) { Text($0.tittel).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 200)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Menu {
                Button { settings.activeCalendarSet = nil } label: {
                    if settings.activeCalendarSet == nil { Label("Alle kalendere", systemImage: "checkmark") } else { Text("Alle kalendere") }
                }
                ForEach(settings.calendarSets) { set in
                    Button { settings.activeCalendarSet = set.id } label: {
                        if settings.activeCalendarSet == set.id { Label(set.name, systemImage: "checkmark") } else { Text(set.name) }
                    }
                }
            } label: {
                Label(calendar.activeSetName, systemImage: "square.stack.3d.up")
            }
            .help("Kalendersett")
            Button { ui.hurtig = true } label: { Image(systemName: "plus") }
                .help("Ny hendelse")
        }
    }

    private var valgt: CalEvent? { ui.valgtHendelse.flatMap { calendar.event($0) } }

    private func skjul(_ e: CalEvent, serie: Bool) {
        calendar.skjul(e, serie: serie)
        ui.valgtHendelse = nil
    }

    private func slett(_ e: CalEvent, _ scope: EditScope) {
        // Panelet lukkes med en gang, Google får slettingen i bakgrunnen (Tor 4.12.2026)
        // Bare når du er arrangør: som gjest skal det ikke gå e-post til de andre (gj-31, som Almanakk)
        calendar.slettIBakgrunnen(e, scope: scope, send: SlettValg.senderAvlysning(e))
        ui.valgtHendelse = nil
    }
}
