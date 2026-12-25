import SwiftUI

// FORSLAG (grenen forslag/almanakk-ukeliste, 20.12.2026 – ikke slått sammen før Tor sier ja):
// Uke- og listevisning på iPhone i Fantastical-stil. Øverst en ukestripe (DayTicker) med én rute per dag,
// ukedag som én bokstav og prikker i kalenderfargen. Under: alle dagene som én sammenhengende liste
// (agenda), med samme rader som dagslista (DayEventRow). Trykk på en dag i stripa ruller lista dit.
// Byttes med knappen øverst i søylen (under Søk). Valget huskes (AppStorage «almanakkVisning»).

/// Måned eller liste. Huskes mellom gangene.
enum AlmanakkVisning: String { case maned, liste }

/// Knappen øverst i søylen som bytter mellom måned og liste
struct VisningKnapp: ToolbarContent {
    @AppStorage("almanakkVisning") private var visning = AlmanakkVisning.maned.rawValue
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            let liste = visning == AlmanakkVisning.liste.rawValue
            Button {
                withAnimation(.snappy) {
                    visning = (liste ? AlmanakkVisning.maned : .liste).rawValue
                }
            } label: {
                Label(liste ? "Måned" : "Liste", systemImage: liste ? "calendar" : "list.bullet.below.rectangle")
            }
            .accessibilityLabel(liste ? "Vis måneden" : "Vis som liste")
            .sensoryFeedback(.selection, trigger: visning)
        }
    }
}

/// Listevisningen: ukestripe øverst og dagene under
struct ListeVisning: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore
    @Binding var valgtDag: Date
    @Binding var newEvent: EventDraft?
    @AppStorage(FlytendeIDag.nokkel) private var flytendeIDag = true
    @State private var apen: EventRef?
    @State private var toppDag: Date?
    /// Dagen lista skal stå på når den åpnes: settes en gang til når oppsettet er ferdig (25.12.2026)
    @State private var startDag: Date?
    /// Uka som vises i stripa (mandag)
    @State private var uke = CalendarMath.monday(of: Date())

    /// Dagene i lista: et år bakover og to år fremover. Bare det som synes, bygges (LazyVStack).
    /// Regnes ut på nytt når datoen skifter: før ble lista laget én gang fra dagen appen startet og ble gammel når
    /// appen levde over midnatt (gjennomgang 22.12.2026). Dagene er sine egne id-er, så rulleposisjonen står.
    /// Regelen er delt med Mac (`Listelogikk`, 22.12.2026).
    @State private var dager: [Date] = Listelogikk.dager()

    var body: some View {
        VStack(spacing: 0) {
            ukestripe
            Divider()
            ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    ForEach(dager, id: \.self) { dag in
                        Section {
                            dagRader(dag)
                        } header: {
                            dagOverskrift(dag)
                        }
                        .id(dag)
                    }
                }
                .scrollTargetLayout()
                // Ingen rull-til-toppen ved trykk på toppen av skjermen (Tor 21.12.2026)
                .ingenRullTilTopp()
            }
            .scrollPosition(id: $toppDag, anchor: .top)
            .refreshable { await calendar.reload(around: valgtDag) }
            // Høydene i LazyVStack er ikke kjent i onAppear, så lista åpnet på slutten av dagen før
            .task(id: startDag) {
                guard let dag = startDag else { return }
                for pause in [50, 250] {
                    try? await Task.sleep(for: .milliseconds(pause))
                    guard !Task.isCancelled, startDag == dag else { return }
                    proxy.scrollTo(dag, anchor: .top)
                }
                startDag = nil
            }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if flytendeIDag { FlytendeIDag(retning: idagRetning) }
        }
        .onAppear {
            // Husk hvor Tor var (regel: aldri bytt hvor på siden du ser når appen åpnes)
            if toppDag == nil {
                let dag = calendar.forslag?.dag ?? CalendarMath.cal.startOfDay(for: valgtDag)
                toppDag = dag
                startDag = dag
            }
        }
        // Forslaget fra Gjøreliste: rull til dagen (som måneden)
        .onChange(of: calendar.forslag) { _, ny in
            guard let ny else { return }
            apen = nil
            toppDag = ny.dag
        }
        .onChange(of: toppDag) { _, dag in
            guard let dag else { return }
            valgtDag = dag
            if let f = calendar.forslag, Listelogikk.forbiForslaget(f.dag, topp: dag) { calendar.forslag = nil }
            // Huskes til neste gang appen åpnes (gjennomgang 21.12.2026)
            UserDefaults.standard.set(dag.timeIntervalSince1970, forKey: "almanakkListeDag")
            let mandag = CalendarMath.monday(of: dag)
            if mandag != uke { withAnimation(.snappy) { uke = mandag } }
            Task { await calendar.ensureLoaded(around: CalendarMath.startOfMonth(dag), vist: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            dager = Listelogikk.dager()
        }
        .onReceive(NotificationCenter.default.publisher(for: .almanakkIDag)) { _ in
            withAnimation(.snappy) { toppDag = CalendarMath.cal.startOfDay(for: Date()) }
        }
        .task { await calendar.ensureLoaded(around: CalendarMath.startOfMonth(valgtDag), vist: true) }
        .sheet(item: $apen) { ref in
            NavigationStack { EventDetailView(eventID: ref.id, fitsSheet: true) }
        }
        .skjulAngreBoble(calendar)
    }

    /// I dag er over (-1) eller under (1) uka i stripa, eller synes der (0)
    private var idagRetning: Int {
        let idag = CalendarMath.monday(of: Date())
        return idag < uke ? -1 : idag > uke ? 1 : 0
    }

    // MARK: Ukestripa

    /// Sju dager i en rad. Sveip sidelengs bytter uke; trykk på en dag ruller lista dit.
    private var ukestripe: some View {
        VStack(spacing: 4) {
            HStack {
                Text(KalFmt.nb("MMMM yyyy").string(from: CalendarMath.add(.day, 3, to: uke)).capitalizedFirst)
                    .font(.title3.bold())
                Spacer()
                Text("Uke \(CalendarMath.cal.component(.weekOfYear, from: uke))")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let dag = CalendarMath.add(.day, i, to: uke)
                    dagRute(dag)
                }
            }
            .padding(.horizontal, 8)
            // Sju dager i bredden: med svært stor skrift ble datoene til prikker (25.12.2026)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 30).onEnded { g in
            guard abs(g.translation.width) > abs(g.translation.height) else { return }
            let ny = CalendarMath.add(.weekOfYear, g.translation.width < 0 ? 1 : -1, to: uke)
            withAnimation(.snappy) {
                uke = ny
                toppDag = ny
            }
        })
    }

    private func dagRute(_ dag: Date) -> some View {
        let cal = CalendarMath.cal
        let valgt = cal.isDate(dag, inSameDayAs: toppDag ?? valgtDag)
        let idag = cal.isDateInToday(dag)
        let hendelser = calendar.visteHendelser(dag)
        return Button {
            withAnimation(.snappy) { toppDag = cal.startOfDay(for: dag) }
        } label: {
            VStack(spacing: 3) {
                Text(KalFmt.nb("EEEEE").string(from: dag).uppercased())
                    .font(.caption2).foregroundStyle(.secondary)
                Text("\(cal.component(.day, from: dag))")
                    .font(.body.weight(valgt || idag ? .bold : .regular))
                    .foregroundStyle(valgt ? Color.white : (idag ? Theme.accent : .primary))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(valgt ? Theme.accent : .clear))
                HStack(spacing: 2) {
                    ForEach(Array(hendelser.prefix(3).enumerated()), id: \.offset) { _, e in
                        Circle().fill(e.erForslag ? Color.orange : (calendar.calendar(e.calendarKey)?.color ?? Theme.accent))
                            .frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(KalFmt.nb("EEEE d. MMMM").string(from: dag) + ", \(hendelser.count) hendelser")
    }

    // MARK: Lista

    private func dagOverskrift(_ dag: Date) -> some View {
        let idag = CalendarMath.cal.isDateInToday(dag)
        return HStack(spacing: 8) {
            Text(KalFmt.nb("EEEE d. MMMM").string(from: dag).capitalizedFirst)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(idag ? Theme.accent : .primary)
            if idag { Text("I dag").font(.caption.weight(.semibold)).foregroundStyle(Theme.accent) }
            Spacer()
            if let w = weather.weather(on: dag) {
                VaerIkon(navn: w.icon)
                Text(w.temperatureText).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    @ViewBuilder
    private func dagRader(_ dag: Date) -> some View {
        let hendelser = calendar.visteHendelser(dag)
        if hendelser.isEmpty {
            // Tom dag: en lav rad, trykk lager ny hendelse den dagen
            Button { newEvent = EventDraft.at(dag) } label: {
                Text("Ingen hendelser")
                    .font(.footnote).foregroundStyle(.tertiary)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Lager ny hendelse denne dagen")
        } else {
            ForEach(hendelser) { e in
                Button { if e.erForslag { calendar.aapneForslag() } else { apen = EventRef(id: e.id) } } label: {
                    DayEventRow(event: e, dag: dag)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 30)
            }
        }
    }
}
