// FELLES KALENDERSKJERMER (felles/KalenderSkjermer, fra 3.12.2026): brukes av Almanakk og Brev på iPhone.
// Brev legger invitasjoner og forslag fra e-post oppå (proposal/focus). Se felles/README.md.
import SwiftUI

/// Månedsvisning i Fantastical-stil: uker som ruller loddrett, ukenummer, prikker og heldagsfelt.
struct CalendarMonthView: View {
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var weather: WeatherStore

    @State private var visibleMonth = CalendarMath.startOfMonth(Date())
    @State private var topWeek: Date?
    @State private var selectedDay: DayItem?
    /// Styres fra sidemenyen («+»)
    @Binding var newEvent: EventDraft?
    @State private var openEvent: EventRef?
    /// Arket som skal åpnes når det som er oppe, er helt lukket (i stedet for fast pause, IOS-DESIGNREGLER punkt 5)
    @State private var nesteArk: NesteArk?
    /// Et ark er bedt lukket og er ikke ferdig lukket ennå
    @State private var arkLukkes = false
    private enum NesteArk { case ny(Date), hendelse(String), dag(Date) }
    /// Dato å åpne på (Brev: møtet i en invitasjon)
    var focus: Date? = nil
    /// Invitasjon som ikke står i kalenderen (Brev), vist i tydelig farge
    var proposal: ProposedEvent? = nil
    @Environment(\.horizontalSizeClass) private var bredde
    /// Måneden går under søylen, helt ut til skjermkanten (Tor 22.12.2026). Av = ruta stopper før søylen, som før.
    @AppStorage(MaanedTilKanten.nokkel) private var tilKanten = true
    @Environment(\.displayScale) private var skala
    @Environment(\.dagskort) private var dagskort
    /// Dagen som vises til høyre på den indre skjermen (eies av RootView, så «+» i søylen bruker den)
    @Binding var valgtDag: Date
    /// Hendelse som skal åpnes med en gang (fra widgeten i Almanakk, Tor 7.12.2026). Brev bruker den ikke.
    var aapne: Binding<AapneHendelse?> = .constant(nil)
    /// Flytende «I dag» når dagen i dag ikke synes (Almanakk, Tor 23.12.2026). Brev bruker den ikke.
    var flytendeIDag = false

    /// Alle mandager fra 1970 til 2100 – i praksis uendelig begge veier (Tor 7.12.2026).
    /// Lages én gang (static), ikke hver gang skjermen tegnes. Bare ukene på skjermen bygges (LazyVStack).
    private static let weeks: [Date] = {
        let cal = CalendarMath.cal
        let first = CalendarMath.monday(of: cal.date(from: DateComponents(year: 1970, month: 1, day: 5)) ?? Date.distantPast)
        let last = cal.date(from: DateComponents(year: 2100, month: 12, day: 31)) ?? Date()
        let count = max(80, (cal.dateComponents([.weekOfYear], from: first, to: last).weekOfYear ?? 6800) + 1)
        return (0..<count).map { CalendarMath.add(.weekOfYear, $0, to: first) }
    }()

    var body: some View {
        // Indre skjerm (bred): måneden til venstre og dagen til høyre, delt ved bretten (Tor 30.11.2026)
        if bredde == .regular, let luft = dagskort {
            // Veggen i Hjemme: luft mellom måneden og dagen, og dagen som eget kort (Tor 28.12.2026)
            HStack(spacing: luft) {
                maned.frame(maxWidth: .infinity)
                DayEventsView(day: valgtDag, iPanel: true, onOpen: { openEvent = EventRef(id: $0.id) }) {
                    newEvent = EventDraft.at(valgtDag)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 28))
                .clipShape(.rect(cornerRadius: 28))
            }
        } else if bredde == .regular {
            HStack(spacing: 0) {
                maned.frame(maxWidth: .infinity)
                Divider()
                DayEventsView(day: valgtDag, iPanel: true, onOpen: { openEvent = EventRef(id: $0.id) }) {
                    newEvent = EventDraft.at(valgtDag)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            maned
        }
    }

    /// Trykk på en dag: bare én hendelse → rett til kortet, ellers dagsvisningen (Tor 15.12.2026).
    /// Indre skjerm: dagen vises til høyre.
    private func trykkPaaDag(_ dag: Date) {
        let hendelser = calendar.visteHendelser(dag)
        // Dagen huskes også på ytterskjermen, så «+» i søylen foreslår den dagen (Tor 17.12.2026)
        valgtDag = CalendarMath.cal.startOfDay(for: dag)
        if bredde == .regular { return }
        if hendelser.count == 1, let e = hendelser.first, !e.erForslag { openEvent = EventRef(id: e.id) }
        else { selectedDay = DayItem(date: dag) }
    }

    private var maned: some View {
        VStack(spacing: 0) {
            header
            weekdayRow
            Divider()
            GeometryReader { geo in
            // Høyden deles likt på antall uker, så skjermen alltid viser hele uker (også nederst)
            let rowHeight = geo.size.height / CGFloat(max(2, settings.visibleWeeks))
            // Plassen søylen tar. Bare bakgrunnen og strekene tegnes der – dagene beholder bredden og plassen sin.
            let kant = tilKanten && bredde != .regular ? geo.safeAreaInsets.trailing : 0
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Self.weeks, id: \.self) { monday in
                        WeekRow(monday: monday, displayedMonth: visibleMonth, height: rowHeight,
                                onTap: { trykkPaaDag($0) },
                                onEventTap: { e in
                                    // Ytre skjerm: hendelseslinjene dekker hele dagsruta, så trykk på en linje
                                    // åpner dagen (eller kortet når dagen bare har én hendelse). Bånd for heldags,
                                    // flerdags og nattevakter åpner fortsatt hendelsen. (Tor 15.12.2026)
                                    let dag = CalendarMath.cal.startOfDay(for: e.start)
                                    let enDag = !e.allDay && CalendarMath.cal.isDate(e.start, inSameDayAs: e.end.addingTimeInterval(-1))
                                    if bredde != .regular && enDag { trykkPaaDag(dag) }
                                    else { openEvent = EventRef(id: e.id) }
                                },
                                proposal: proposal,
                                onOpen: { openEvent = EventRef(id: $0.id) },
                                kant: kant)
                        .id(monday)
                    }
                }
                .scrollTargetLayout()
                .frame(width: geo.size.width)
                .frame(maxWidth: .infinity, alignment: .leading)
                // Trykk på toppen av skjermen skal ikke rulle til 1970 (Tor 21.12.2026)
                .ingenRullTilTopp()
            }
            // Snapper til hele uker når du slipper, som i Fantastical
            .scrollTargetBehavior(.viewAligned(limitBehavior: .never))
            .scrollPosition(id: $topWeek, anchor: .top)
            .frame(width: geo.size.width + kant, height: geo.size.height)
            .clipped()
            // Streken under ukedagene fortsetter ut til kanten
            .overlay(alignment: .topTrailing) {
                if kant > 0 {
                    Rectangle().fill(Color(.separator))
                        .frame(width: kant, height: 1 / skala)
                        .offset(y: -1 / skala)
                        .allowsHitTesting(false)
                }
            }
            .refreshable { await calendar.reload(around: visibleMonth) }
            }
            // Ukene går helt ned til skjermkanten (under hjem-streken), som i Fantastical
            .ignoresSafeArea(.container, edges: .bottom)
        }
        .overlay(alignment: .bottomTrailing) {
            if flytendeIDag { FlytendeIDag(retning: idagRetning) }
        }
        .overlay(alignment: .top) { accessBanner }
        // Forslaget fra Gjøreliste (almanakk://forslag): gå til dagen. Det tas bort når han går til en annen dag, «I dag»
        // eller ruller to måneder unna.
        .onChange(of: calendar.forslag) { _, ny in if let ny { visForslag(ny) } }
        .onAppear { if let f = calendar.forslag { visForslag(f) } }
        .onChange(of: valgtDag) { _, dag in calendar.glemForslag(utenom: dag) }
        .onReceive(NotificationCenter.default.publisher(for: .almanakkIDag)) { _ in
            goToToday()
            valgtDag = CalendarMath.cal.startOfDay(for: Date())
        }
        // Valg-haptikk når du trykker på en dag (Tor 30.11.2026)
        .sensoryFeedback(.selection, trigger: selectedDay?.date)
        .sensoryFeedback(.selection, trigger: valgtDag)
        // Brettes telefonen ut mens dagsarket er oppe, flyttes dagen over i panelet og arket lukkes
        .onChange(of: bredde) { _, ny in
            if ny == .regular, let dag = selectedDay {
                valgtDag = dag.date
                selectedDay = nil
            }
        }
        .onChange(of: aapne.wrappedValue) { _, ny in
            if let ny { aapneHendelse(ny) }
        }
        .onAppear {
            if let ny = aapne.wrappedValue {
                aapneHendelse(ny)
                return
            }
            if topWeek == nil {
                let day = focus ?? Date()
                if focus != nil {
                    visibleMonth = CalendarMath.startOfMonth(day)
                    valgtDag = CalendarMath.cal.startOfDay(for: day)
                }
                topWeek = CalendarMath.add(.weekOfYear, -1, to: CalendarMath.monday(of: day))
            }
        }
        .task { await calendar.ensureLoaded(around: visibleMonth, vist: true) }
        .task { await weather.refreshIfNeeded() }
        .onChange(of: topWeek) { _, monday in
            guard let monday else { return }
            // Måneden som fyller mest av skjermen: torsdagen i uke nr. 2 fra toppen
            let month = CalendarMath.startOfMonth(CalendarMath.add(.day, 10, to: monday))
            if month != visibleMonth { visibleMonth = month }
        }
        .onChange(of: visibleMonth) { _, month in
            Task { await calendar.ensureLoaded(around: month, vist: true) }
            if let f = calendar.forslag,
               abs(CalendarMath.cal.dateComponents([.month], from: CalendarMath.startOfMonth(f.dag), to: month).month ?? 0) > 1 { calendar.forslag = nil }
        }
        .sheet(item: $selectedDay, onDismiss: arkLukket) { day in
            DayEventsView(day: day.date) {
                // Skjemaet åpnes når dagslista er ferdig lukket (onDismiss), ikke etter en fast pause
                nesteArk = .ny(day.date)
            }
                .presentationDetents([.medium, .large])
                .skjulAngreBoble(calendar)
        }
        .sheet(item: $newEvent, onDismiss: arkLukket) { draft in
            EventEditorView(draft: draft)
        }
        .sheet(item: $openEvent, onDismiss: arkLukket) { ref in
            NavigationStack { EventDetailView(eventID: ref.id, fitsSheet: true) }
        }
        // Angre-boble etter «Skjul» i slettedialogen (3.12.2026)
        .skjulAngreBoble(calendar)
    }

    /// Går til uka og åpner hendelseskortet direkte (trykk på et møte i widgeten)
    private func aapneHendelse(_ h: AapneHendelse) {
        aapne.wrappedValue = nil
        let annetArkOppe = selectedDay != nil || newEvent != nil || openEvent != nil
        if annetArkOppe { arkLukkes = true }
        selectedDay = nil
        newEvent = nil
        openEvent = nil
        visibleMonth = CalendarMath.startOfMonth(h.dato)
        valgtDag = CalendarMath.cal.startOfDay(for: h.dato)
        topWeek = CalendarMath.add(.weekOfYear, -1, to: CalendarMath.monday(of: h.dato))
        Task {
            await calendar.ensureLoaded(around: h.dato)
            // Et ark som lukkes må være borte før kortet kan vises: da åpnes det fra onDismiss
            nesteArk = .hendelse(h.id)
            if !arkLukkes { visNesteArk() }
        }
    }

    /// Går til dagen forslaget gjelder. Ytre skjerm: dagsarket åpnes, så det står blant de andre avtalene den dagen.
    private func visForslag(_ f: Gjoremalsforslag) {
        let arkOppe = selectedDay != nil || newEvent != nil || openEvent != nil
        if arkOppe { arkLukkes = true }
        selectedDay = nil
        newEvent = nil
        openEvent = nil
        visibleMonth = CalendarMath.startOfMonth(f.dag)
        valgtDag = f.dag
        topWeek = CalendarMath.add(.weekOfYear, -1, to: CalendarMath.monday(of: f.dag))
        Task {
            await calendar.ensureLoaded(around: f.dag)
            guard bredde != .regular, calendar.forslag?.nr == f.nr else { return }
            nesteArk = .dag(f.dag)
            if !arkLukkes { visNesteArk() }
        }
    }

    /// Et ark er ferdig lukket: åpne det som venter
    private func arkLukket() {
        arkLukkes = false
        visNesteArk()
    }

    private func visNesteArk() {
        guard let neste = nesteArk else { return }
        nesteArk = nil
        switch neste {
        case .ny(let dag): newEvent = EventDraft.at(dag)
        case .hendelse(let id): openEvent = EventRef(id: id)
        case .dag(let dag): selectedDay = DayItem(date: dag)
        }
    }

    /// Hvor i dag er når den ikke synes: over (-1) eller under (1) skjermen. 0 = synes.
    private var idagRetning: Int {
        guard let topWeek else { return 0 }
        let idag = CalendarMath.monday(of: Date())
        if idag < topWeek { return -1 }
        return idag >= CalendarMath.add(.weekOfYear, max(2, settings.visibleWeeks), to: topWeek) ? 1 : 0
    }

    // MARK: Topp

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            // Lavere månedsnavn (ca. 22 pt), så kalenderen får plassen på den lave skjermen (Tor 30.11.2026)
            Button { goToToday() } label: {
                (Text(monthName) + Text(" ") + Text(yearText).foregroundColor(.red))
                    .font(.title2.weight(.bold))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Gå til i dag")
            Spacer()
            // Ingen snurrende sirkel her: den gjorde linja høyere og dyttet hele kalenderen
            // ned et halvt sekund hver gang appen ble åpnet (Tor 2.12.2026). Oppdateringen skjer stille.
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 8)
    }

    private var monthName: String {
        KalFmt.nb("LLLL").string(from: visibleMonth)   // delt formatter: oppdateres mens du ruller
    }

    private var yearText: String { String(CalendarMath.cal.component(.year, from: visibleMonth)) }

    private var weekdayRow: some View {
        HStack(spacing: 0) {
            // Norske ukedager som én bokstav, som i Apples Kalender (Tor 30.11.2026)
            ForEach(Array(["M", "T", "O", "T", "F", "L", "S"].enumerated()), id: \.offset) { _, name in
                Text(name)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.bottom, 6)
    }

    // MARK: Knapper og banner

    /// «I dag» skal virke også når du har rullet langt bort (Tor 7.12.2026). Animert rulling over hundrevis av
    /// uker i en lat liste kommer ikke alltid fram, så langt unna hopper vi først nær i dag uten animasjon,
    /// og glir det siste stykket – som Apples Kalender.
    private func goToToday() {
        let mål = CalendarMath.add(.weekOfYear, -1, to: CalendarMath.monday(of: Date()))
        visibleMonth = CalendarMath.startOfMonth(Date())
        guard let nå = topWeek else { topWeek = mål; return }
        let uker = (CalendarMath.cal.dateComponents([.weekOfYear], from: nå, to: mål).weekOfYear ?? 0)
        if abs(uker) > 8 {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { topWeek = CalendarMath.add(.weekOfYear, uker > 0 ? -4 : 4, to: mål) }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.snappy) { topWeek = mål }
            }
        } else {
            withAnimation(.snappy) { topWeek = mål }
        }
    }

    @ViewBuilder
    private var accessBanner: some View {
        if let account = calendar.googleAccounts.first(where: { calendar.needsAccess.contains($0.id) }) {
            Button {
                Task {
                    await calendar.grantAccess(account)
                    await calendar.reload(around: visibleMonth)
                }
            } label: {
                Label("Gi \(KalenderApp.navn) tilgang til kalenderen for \(account.email)", systemImage: "calendar.badge.exclamationmark")
                    .font(.subheadline.weight(.semibold))
                    .padding(12)
                    .frame(maxWidth: .infinity)
                    .background(Theme.accent, in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal)
            .padding(.top, 110)
        } else if calendar.googleAccounts.isEmpty {
            Text("Legg til Gmail-kontoen med «Logg inn med Google» for å se kalenderen.")
                .font(.footnote)
                .padding(12)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 110)
        }
    }
}

struct DayItem: Identifiable {
    let date: Date
    var id: Date { date }
}

struct EventRef: Identifiable {
    let id: String
}

/// Forespørsel om å åpne én hendelse (fra widgeten)
struct AapneHendelse: Equatable {
    let id: String
    let dato: Date
}

// MARK: Uke og dag

/// Innstillingen «Måneden helt ut til kanten» (Tor 22.12.2026). Samme bryter i Almanakk og Brev; på som standard.
struct MaanedTilKanten: View {
    static let nokkel = "kalenderMaanedTilKanten"
    @AppStorage(MaanedTilKanten.nokkel) private var paa = true

    var body: some View { Toggle("Måneden helt ut til kanten", isOn: $paa) }
}

/// «I dag» som flytende knapp nede til høyre i kalenderen (Tor 23.12.2026). Vises bare når dagen i dag ikke synes;
/// pila viser hvilken vei den er.
struct FlytendeIDag: View {
    static let nokkel = "almanakkFlytendeIDag"
    /// -1 = i dag er over, 1 = under, 0 = synes (ingen knapp)
    let retning: Int

    var body: some View {
        ZStack {
            if retning != 0 {
                Button { NotificationCenter.default.post(name: .almanakkIDag, object: nil) } label: {
                    HStack(spacing: 6) {
                        Text("I dag")
                        Image(systemName: retning < 0 ? "arrow.up" : "arrow.down")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Gå til i dag")
                .padding(.trailing, 12)
                .padding(.bottom, 8)
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .animation(.snappy, value: retning)
    }
}

/// Mål for linjene i en dagsrute
enum CellMetrics {
    static let header: CGFloat = 30
    static let line: CGFloat = 16
    static let bar: CGFloat = 15

    static func lines(for height: CGFloat) -> Int { max(1, Int((height - header - 1) / line)) }

    /// Heldags- og flerdagshendelser tegnes som bånd over dagene. Det samme gjør hendelser med
    /// klokkeslett som går over midnatt, som nattevakter (Tor 1.12.2026, som i Fantastical).
    /// En hendelse som slutter nøyaktig ved midnatt, regnes ikke som at den går over.
    static func isSpanning(_ e: CalEvent) -> Bool { e.erBaand }
}

/// Et bånd for én hendelse innen én uke
struct WeekSpan: Identifiable {
    let event: CalEvent
    let startCol: Int
    let endCol: Int
    /// Hvor båndet tegnes, i dagkolonner. Vanlige bånd dekker hele dager; nattevakter i
    /// Jobb-kalenderen er midtstilt over midnatt (`Nattbaand`, Tor 8.12.2026).
    var fra: Double
    var til: Double
    var lane = 0
    /// Resten av en vakt som begynte i uka før
    var slutten = false
    var id: String { event.id }

    init(event: CalEvent, startCol: Int, endCol: Int, fra: Double? = nil, til: Double? = nil) {
        self.event = event
        self.startCol = startCol
        self.endCol = endCol
        self.fra = fra ?? Double(startCol)
        self.til = til ?? Double(endCol + 1)
    }
}

struct WeekRow: View {
    let monday: Date
    let displayedMonth: Date
    let height: CGFloat
    let onTap: (Date) -> Void
    let onEventTap: (CalEvent) -> Void
    /// Invitasjon som ikke står i kalenderen ennå (Brev): vises i oransje
    var proposal: ProposedEvent? = nil
    var showsMonthBorder = true
    var showsWeekNumber = true
    /// Under en invitasjon: alt annet dempes, så møtet skiller seg ut (Tor 2.12.2026)
    var dimOthers = false
    /// «Åpne» i menyen ved langt trykk: alltid selve hendelsen (Tor 15.12.2026). nil = som vanlig trykk.
    var onOpen: ((CalEvent) -> Void)? = nil
    /// Bredden på søylen når måneden skal gå under den (0 = uka stopper ved søndag)
    var kant: CGFloat = 0
    @AppStorage(Vaktslutt.nokkel) private var vaktslutt = Vaktslutt.skjult
    @AppStorage(VaktsluttStil.nokkel) private var vaktsluttStil = VaktsluttStil.skravert
    @AppStorage(Nattbaand.kortDobbelttur) private var kortDobbelttur = true
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.colorScheme) private var scheme

    /// Trykk på invitasjonen åpner dagen (den finnes ikke i kalenderen ennå)
    private func tapped(_ event: CalEvent) {
        if event.erForslag { calendar.aapneForslag() } else if event.isProposal { onTap(CalendarMath.cal.startOfDay(for: event.start)) } else { onEventTap(event) }
    }

    var body: some View {
        let days = (0..<7).map { CalendarMath.add(.day, $0, to: monday) }
        let dayEvents = days.map { day -> [CalEvent] in
            var list = calendar.visteHendelser(day)
            if let proposal {
                if let id = proposal.existingID, let i = list.firstIndex(where: { $0.id == id }) {
                    // Står alt i kalenderen: den hendelsen vises i oransje med hake, først på dagen
                    let e = list.remove(at: i)
                    list.insert(e.markedAsInvitation(), at: 0)
                } else if proposal.existingID == nil, proposal.covers(day) {
                    list.insert(proposal.asEvent(), at: 0)
                }
            }
            return list
        }
        let navn: (CalEvent) -> String? = { calendar.calendar($0.calendarKey)?.name }
        // Vakter som begynner natt til mandag, hører til søndagen i denne uka (Tor 23.12.2026)
        let nesteMandag = calendar.visteHendelser(CalendarMath.add(.day, 7, to: monday))
            .filter { Nattbaand.starterOmNatta($0) && Nattbaand.gjelder($0, kalenderNavn: navn($0)) }
        let spans = Self.layout(dayEvents, monday: monday, nesteMandag: nesteMandag, vaktslutt: vaktslutt,
                                kortDobbelttur: kortDobbelttur, kalenderNavn: navn)
        let totalLines = CellMetrics.lines(for: height)

        GeometryReader { geo in
        let cellWidth = geo.size.width / 7
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    let day = days[i]
                    let covering = spans.filter { $0.startCol <= i && $0.endCol >= i }
                    let lanes = covering.map { $0.lane + 1 }.max() ?? 0
                    DayCell(day: day,
                            weekNumber: i == 0 && showsWeekNumber ? CalendarMath.weekNumber(day) : nil,
                            inMonth: CalendarMath.sameMonth(day, displayedMonth),
                            timedEvents: dayEvents[i].filter { !CellMetrics.isSpanning($0) && ($0.isProposal || !Nattbaand.gjelder($0, kalenderNavn: navn($0))) },
                            reservedLanes: min(lanes, totalLines),
                            hiddenSpans: covering.filter { $0.lane >= totalLines }.count,
                            totalLines: totalLines,
                            border: showsMonthBorder ? monthBorder(day, index: i) : [],
                            onEventTap: tapped,
                            highlighted: proposal?.covers(day) == true || dayEvents[i].contains(where: \.erForslag),
                            dimOthers: dimOthers,
                            onOpen: onOpen)
                        .frame(width: cellWidth, height: height, alignment: .topLeading)
                        .clipped()
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(day) }
                        .overlay(alignment: .leading) {
                            if i > 0 { Rectangle().fill(Color(.separator).opacity(0.5)).frame(width: 0.5) }
                        }
                }
            }

            // Bånd for heldags- og flerdagshendelser: ett bånd med navnet én gang
            ForEach(spans.filter { $0.lane < totalLines }) { span in
              if span.event.isProposal {
                Button { tapped(span.event) } label: {
                    ProposalLine(event: span.event)
                        .frame(width: CGFloat(span.til - span.fra) * cellWidth - 3, height: CellMetrics.bar)
                        .contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .offset(x: CGFloat(span.fra) * cellWidth + 1.5,
                            y: CellMetrics.header + CGFloat(span.lane) * CellMetrics.line)
              } else {
                let cal = calendar.calendar(span.event.calendarKey)
                // Vakt endret i TPO som venter på Godta/Avvis: oransje bånd med ⚠ (Tor 20.12.2026, skisse 1)
                let endret = JobbNotat.erJobb(cal?.name) && JobbNotat.harForslag(span.event.notes)
                let color = endret ? Color.orange : (cal?.color ?? Theme.accent)
                let width = CGFloat(span.til - span.fra) * cellWidth - 3
                // Vakter uten parentesen bak, bare her i månedsoversikten (Tor 14.12.2026)
                let tittel = JobbNotat.kortTittel(span.event.title, kalendernavn: cal?.name)
                // Trykkflaten er litt høyere enn båndet, så et trykk like under eller over ikke åpner dagen (Tor 20.12.2026)
                let luft: CGFloat = 4
                let stil = span.slutten ? vaktsluttStil : .vanlig
                Button { onEventTap(span.event) } label: {
                    (endret ? Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(tittel)") : Text(tittel))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(endret ? Color.orange : (cal?.text(for: scheme) ?? color))
                        .lineLimit(1)   // kutt-ok: klippes ved kanten av båndet, uten prikker
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 4)
                        .frame(width: width, height: CellMetrics.bar, alignment: .leading)
                        .clipped()
                        // Mørk modus: sterkere farge og en tynn kant, så du ser hvor båndet slutter (Tor 20.12.2026)
                        .background {
                            if stil == .skravert { Skravering(farge: color).clipShape(RoundedRectangle(cornerRadius: 3)) }
                        }
                        .background(color.opacity((scheme == .dark ? (endret ? 0.32 : 0.42) : 0.22) * stil.styrke),
                                    in: RoundedRectangle(cornerRadius: 3))
                        .overlay {
                            if endret || scheme == .dark {
                                RoundedRectangle(cornerRadius: 3)
                                    .strokeBorder(color.opacity(endret ? 1 : 0.75), lineWidth: endret ? 1.5 : 0.75)
                            }
                        }
                        .padding(.vertical, luft)
                        .contentShape(Rectangle())
                }
                .buttonStyle(BaandTrykk())
                .opacity(dimOthers ? 0.35 : 1)
                .offset(x: CGFloat(span.fra) * cellWidth + 1.5,
                        y: CellMetrics.header + CGFloat(span.lane) * CellMetrics.line - luft)
              }
            }
        }
        }
        .frame(height: height)
        // Søndagens bakgrunn og månedsstreken fortsetter under søylen
        .overlay(alignment: .trailing) {
            if kant > 0 {
                let sondag = days[6]
                Rectangle()
                    .fill(CalendarMath.sameMonth(sondag, displayedMonth) ? Color(.systemBackground) : Color(.secondarySystemBackground))
                    .overlay { MonthBorder(edges: showsMonthBorder ? monthBorder(sondag, index: 6) : []) }
                    .frame(width: kant, height: height)
                    .offset(x: kant)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(.separator).opacity(0.6)).frame(height: 0.5).padding(.trailing, -kant)
        }
    }

    /// Vaktbåndene over midnatt står litt til venstre for midten av vakta, så «Kveld» og «Natt» akkurat får plass på
    /// søndager (Tor 22. og 23.12.2026). I dagbredder: ca. 10 punkter. Bare iPhone – på Mac er dagene brede nok.
    static let vaktNudge = 0.18

    /// Flytter plassen fra `Nattbaand` til venstre. Den er alt klippet til uka, så den hele bredden (én dag) regnes ut
    /// igjen først – ellers ville båndet på søndag bare flyttet seg i stedet for å bli bredere.
    static func nudget(_ p: (fra: Double, til: Double)) -> (fra: Double, til: Double) {
        let start = (p.fra > 0 ? p.fra : p.til - 1) - vaktNudge
        return (max(0, start), min(7, start + 1))
    }

    /// Fordeler båndene på linjer, så de ikke overlapper (lengste først)
    static func layout(_ dayEvents: [[CalEvent]], monday: Date? = nil,
                       nesteMandag: [CalEvent] = [], vaktslutt: Vaktslutt = .skjult, kortDobbelttur: Bool = false,
                       kalenderNavn: (CalEvent) -> String? = { _ in nil }) -> [WeekSpan] {
        var spans: [WeekSpan] = []
        var seen = Set<String>()
        for i in 0..<8 {
            for e in i < 7 ? dayEvents[i] : nesteMandag where !seen.contains(e.id) {
                let vakt = monday != nil && !e.isProposal && Nattbaand.gjelder(e, kalenderNavn: kalenderNavn(e))
                guard vakt || CellMetrics.isSpanning(e) else { continue }
                seen.insert(e.id)
                if let monday, vakt {
                    // Slutten av søndagsvakta: skjult, avkortet eller lang nok til hele navnet (Tor 23.12.2026)
                    let slutten = Nattbaand.erSlutten(e, forsteDag: monday)
                    if slutten && vaktslutt == .skjult { continue }
                    // Nattevakt i Jobb-kalenderen: én dag bred, midtstilt over midnatt
                    var p = nudget(Nattbaand.plass(e, forsteDag: monday))
                    if slutten && vaktslutt == .heleTeksten {
                        let tittel = JobbNotat.kortTittel(e.title, kalendernavn: kalenderNavn(e))
                        p.til = max(p.til, Nattbaand.breddeForTekst(tittel, dagbredde: 54))
                    }
                    guard p.til > p.fra else { continue }
                    let first = max(0, Int(p.fra.rounded(.down)))
                    let last = min(6, Int(p.til.rounded(.up)) - 1)
                    var span = WeekSpan(event: e, startCol: first, endCol: max(first, last), fra: p.fra, til: p.til)
                    span.slutten = slutten
                    spans.append(span)
                    continue
                }
                var last = i
                while last < 6 && dayEvents[last + 1].contains(where: { $0.id == e.id }) { last += 1 }
                var span = WeekSpan(event: e, startCol: i, endCol: last)
                // Dobbelttur: båndet slutter tidlig den siste dagen, som nattevaktene (Tor 23.12.2026)
                if let monday, kortDobbelttur, !e.isProposal, Nattbaand.erDobbelttur(e, kalenderNavn: kalenderNavn(e)),
                   Nattbaand.sluttKolonne(e, forsteDag: monday) == last {
                    span.til = Double(last) + Nattbaand.dobbeltturSlutt
                    // Bare siste morgen ligger i denne uka: samme valg som for andre søndagsvakter
                    span.slutten = last == 0 && e.start < monday
                    if span.slutten && vaktslutt == .skjult { continue }
                    if span.slutten && vaktslutt == .heleTeksten {
                        let tittel = JobbNotat.kortTittel(e.title, kalendernavn: kalenderNavn(e))
                        span.til = max(span.til, Nattbaand.breddeForTekst(tittel, dagbredde: 54))
                    }
                }
                spans.append(span)
            }
        }
        spans.sort { ($0.fra, $1.til - $1.fra, $0.event.title) < ($1.fra, $0.til - $0.fra, $1.event.title) }
        var laneEnds: [Double] = []
        for k in spans.indices {
            if let l = laneEnds.firstIndex(where: { $0 <= spans[k].fra + 0.0001 }) {
                spans[k].lane = l
                laneEnds[l] = spans[k].til
            } else {
                spans[k].lane = laneEnds.count
                laneEnds.append(spans[k].til)
            }
        }
        return spans
    }

    /// Kantene der måneden som vises grenser mot en annen måned (blå linje som i Fantastical)
    private func monthBorder(_ day: Date, index: Int) -> Edge.Set {
        guard CalendarMath.sameMonth(day, displayedMonth) else { return [] }
        func inMonth(_ offset: Int) -> Bool {
            CalendarMath.sameMonth(CalendarMath.add(.day, offset, to: day), displayedMonth)
        }
        var edges: Edge.Set = []
        if !inMonth(-7) { edges.insert(.top) }
        if !inMonth(7) { edges.insert(.bottom) }
        if index > 0 && !inMonth(-1) { edges.insert(.leading) }
        if index < 6 && !inMonth(1) { edges.insert(.trailing) }
        return edges
    }
}

/// Blå strek langs kantene av måneden
struct MonthBorder: View {
    let edges: Edge.Set
    private let width: CGFloat = 2

    var body: some View {
        ZStack {
            if edges.contains(.top) {
                VStack { Rectangle().fill(Theme.accent).frame(height: width); Spacer(minLength: 0) }
            }
            if edges.contains(.bottom) {
                VStack { Spacer(minLength: 0); Rectangle().fill(Theme.accent).frame(height: width) }
            }
            if edges.contains(.leading) {
                HStack { Rectangle().fill(Theme.accent).frame(width: width); Spacer(minLength: 0) }
            }
            if edges.contains(.trailing) {
                HStack { Spacer(minLength: 0); Rectangle().fill(Theme.accent).frame(width: width) }
            }
        }
        .allowsHitTesting(false)
    }
}

struct DayCell: View {
    let day: Date
    let weekNumber: Int?
    let inMonth: Bool
    /// Hendelser med klokkeslett (heldags og flerdags tegnes som bånd av WeekRow)
    let timedEvents: [CalEvent]
    /// Linjer øverst som båndene bruker
    let reservedLanes: Int
    /// Bånd som ikke fikk plass
    let hiddenSpans: Int
    let totalLines: Int
    var border: Edge.Set = []
    var onEventTap: (CalEvent) -> Void = { _ in }
    /// Dagen invitasjonen gjelder (Brev): oransje ramme
    var highlighted = false
    /// Demp alt annet enn invitasjonen (Brev)
    var dimOthers = false
    /// «Åpne» i menyen ved langt trykk: alltid selve hendelsen (Tor 15.12.2026)
    var onOpen: ((CalEvent) -> Void)? = nil
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore

    var body: some View {
        let free = max(0, totalLines - reservedLanes)
        let fits = timedEvents.count + hiddenSpans <= free
        let shown = fits ? timedEvents : Array(timedEvents.prefix(max(0, free - 1)))
        let hidden = timedEvents.count - shown.count + hiddenSpans

        VStack(alignment: .leading, spacing: 0) {
            // Datolinja: hvis det ikke er plass til været, droppes været – datoen kuttes aldri
            ViewThatFits(in: .horizontal) {
                headerLine(withWeather: true)
                headerLine(withWeather: false)
            }
            .padding(.horizontal, 3)
            .frame(height: CellMetrics.header - 4)
            .padding(.top, 4)

            Color.clear.frame(height: CGFloat(reservedLanes) * CellMetrics.line)

            ForEach(shown) { event in
                EventLine(event: event, calendar: calendar.calendar(event.calendarKey))
                    .frame(height: CellMetrics.line)
                    .opacity(dimOthers && !event.isProposal ? 0.35 : 1)
                    .contentShape(Rectangle())
                    .onTapGesture { onEventTap(event) }
                    // Langt trykk på en hendelse: Åpne og Del (design-review 1.12.2026)
                    .contextMenu {
                      if !event.isProposal {
                        Button { (onOpen ?? onEventTap)(event) } label: { Label("Åpne", systemImage: "info.circle") }
                        // Andres jobbkalendere: bare Åpne, som i dagslista (Hendelsemeny, skisse A1 15.12.2026)
                        if !calendar.erAndresJobbkalender(event.calendarKey) {
                            ShareLink(item: Kalenderdeling(event: event), preview: SharePreview(event.title, image: Image(systemName: "calendar"))) { Label("Del", systemImage: "square.and.arrow.up") }
                        }
                        // Bare egne, enkle hendelser (ikke serier, ikke møter med andre)
                        if !event.recurring && !event.attendees.contains(where: { !$0.isSelf }), calendar.kanEndres(event) {
                            Button { calendar.flyttTilDagenEtter(event) } label: { Label("Flytt til dagen etter", systemImage: "arrow.turn.up.right") }
                        }
                      }
                    }
            }
            if hidden > 0 {
                Text("\(hidden) til")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 3)
                    .frame(height: CellMetrics.line)
            }
            Spacer(minLength: 0)
        }
        .background(inMonth ? Color(.systemBackground) : Color(.secondarySystemBackground),
                    ignoresSafeAreaEdges: [])
        .overlay { MonthBorder(edges: border) }
        .overlay {
            if highlighted {
                Rectangle().strokeBorder(ProposalLine.color, lineWidth: 2).allowsHitTesting(false)
            }
        }
        .clipped()
    }

    private var isToday: Bool { CalendarMath.cal.isDateInToday(day) }
    private var isCurrentWeek: Bool { CalendarMath.cal.isDate(day, equalTo: Date(), toGranularity: .weekOfYear) }

    private func headerLine(withWeather: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if let weekNumber {
                // Ukenummer som tall, aldri «CW» (Tor 30.11.2026)
                Text("\(weekNumber)").font(.system(size: 10, weight: .bold))
                    .accessibilityLabel("Uke \(weekNumber)")
                .foregroundStyle(isCurrentWeek ? Theme.accent : .secondary)
                .fixedSize()
            }
            Spacer(minLength: 2)
            if withWeather, let w = weather.weather(on: day) {
                VaerIkon(navn: w.icon)
                    .font(.system(size: 10))
                    .padding(.trailing, 2)
                    .fixedSize()
            }
            dayLabel.fixedSize()
        }
    }

    @ViewBuilder
    private var dayLabel: some View {
        let number = CalendarMath.day(day)
        if isToday {
            Text(number == 1 ? Self.firstOfMonth.string(from: day) : "\(number)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, number == 1 ? 5 : 0)
                .frame(minWidth: 22, minHeight: 22)
                .background(Theme.accent, in: Capsule())
        } else if number == 1 {
            Text(Self.firstOfMonth.string(from: day))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color.gray, in: Capsule())
        } else {
            Text("\(number)")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(inMonth ? Color.primary : Color.secondary)
                .padding(.trailing, 2)
        }
    }

    private static let firstOfMonth: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d. MMM"
        return f
    }()
}

/// Trykk på et bånd: båndet blir lysere mens fingeren ligger på det, og et lite klikk når det åpnes (Tor 20.12.2026)
struct BaandTrykk: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.55 : 1)
            .sensoryFeedback(.selection, trigger: configuration.isPressed) { _, ny in ny }
    }
}

struct EventLine: View {
    let event: CalEvent
    let calendar: GCalendar?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let color = calendar?.color ?? Theme.accent
        // Vakter uten parentesen bak, bare her i månedsoversikten (Tor 14.12.2026)
        let tittel = JobbNotat.kortTittel(event.title, kalendernavn: calendar?.name)
        if event.isProposal {
            ProposalLine(event: event)
        } else if event.allDay || event.end.timeIntervalSince(event.start) >= 20 * 3600 {
            Text(tittel)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(calendar?.text(for: scheme) ?? color)
                .lineLimit(1)   // kutt-ok: klippes ved kanten, uten prikker
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 3)
                .padding(.vertical, 1)
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                .clipped()
                .background(color.opacity(scheme == .dark ? 0.32 : 0.22), ignoresSafeAreaEdges: [])
        } else if JobbNotat.erJobb(calendar?.name) && JobbNotat.harForslag(event.notes) {
            // Vakt endret i TPO: oransje ⚠ i stedet for prikken (Tor 20.12.2026)
            HStack(spacing: 2) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8, weight: .bold))
                Text(tittel)
                    .font(.system(size: 11, weight: .semibold))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(.orange)
            .padding(.leading, 2)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
        } else {
            HStack(spacing: 3) {
                Circle().fill(color).frame(width: 7, height: 7)
                Text(tittel)
                    .font(.system(size: 11))
                    .lineLimit(1)   // kutt-ok: klippes ved kanten, uten prikker
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.leading, 3)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
        }
    }
}

// MARK: Dagsliste

struct DayEventsView: View {
    let day: Date
    /// I panelet på den indre skjermen (ikke et ark): ingen lukking ved «+»
    var iPanel = false
    /// Panelet: åpne hendelsen (som ark) i stedet for å navigere
    var onOpen: ((CalEvent) -> Void)? = nil
    let onNew: () -> Void
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var weather: WeatherStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    /// Tidslinje med timer i stedet for liste (0.9). Huskes mellom gangene.
    @AppStorage("dagTidslinje") private var tidslinje = false
    @State private var apen: CalEvent?
    @Environment(\.dagskort) private var dagskort

    private var visningsknapp: some View {
        Button { withAnimation(.snappy) { tidslinje.toggle() } } label: {
            Image(systemName: tidslinje ? "list.bullet" : "calendar.day.timeline.left")
                .frame(minWidth: 44, minHeight: 44)
        }
        .accessibilityLabel(tidslinje ? "Vis som liste" : "Vis som tidslinje")
    }

    var body: some View {
        if iPanel && !tidslinje && dagskort != nil {
            VStack(spacing: 0) {
                HStack {
                    Text(title).font(.title3.bold())
                    Spacer()
                    visningsknapp
                }
                .padding(.leading, 20).padding(.trailing, 12).padding(.top, 12)
                List {
                    Group { rows }
                        .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                        .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        } else if iPanel && tidslinje {
            VStack(spacing: 0) {
                HStack {
                    Text(title).font(.title3.bold())
                    Spacer()
                    visningsknapp
                }
                .padding(.horizontal, 16)
                DagTidslinje(day: day, events: calendar.visteHendelser(day)) { e in if e.erForslag { calendar.aapneForslag() } else { onOpen?(e) } }
            }
        } else if iPanel {
            // I panelet på den indre skjermen: ingen egen NavigationStack. En stack inne i appens stack
            // er ikke støttet – tittelen og «+» havnet i hovedlinja over hele skjermen (1.12.2026).
            List {
                Section {
                    rows
                } header: {
                    HStack {
                        Text(title)
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                            .textCase(nil)
                        Spacer()
                        visningsknapp
                    }
                }
            }
            .listStyle(.plain)
        } else {
            NavigationStack {
                Group {
                    if tidslinje {
                        DagTidslinje(day: day, events: calendar.visteHendelser(day)) { e in if e.erForslag { calendar.aapneForslag() } else { apen = e } }
                    } else {
                        List { rows }.listStyle(.plain)
                    }
                }
                    .navigationDestination(item: $apen) { e in EventDetailView(eventID: e.id) }
                    // Slett/skjul i kortet tar deg rett til månedsvisningen, ikke tilbake til dagslista (Tor 18.12.2026)
                    .environment(\.lukkKalenderArk, { dismiss() })
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { visningsknapp }
                        ToolbarItem(placement: .confirmationAction) {
                            Button {
                                dismiss()
                                onNew()
                            } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Ny hendelse")
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var rows: some View {
                let events: [CalEvent] = calendar.visteHendelser(day)
                if let w = weather.weather(on: day) {
                    HStack(spacing: 8) {
                        VaerIkon(navn: w.icon)
                        Text(w.temperatureText)
                        Spacer()
                        Text("Yr").font(.caption2).foregroundStyle(.secondary)
                    }
                    .font(.subheadline)
                }
                if events.isEmpty {
                    Text("Ingen hendelser").foregroundStyle(.secondary)
                }
                ForEach(events) { event in
                    if event.erForslag {
                        Button { calendar.aapneForslag() } label: { DayEventRow(event: event, dag: day) }
                            .buttonStyle(.plain)
                    } else if let onOpen {
                        // Panelet: hendelseskortet åpnes som ark over begge halvdelene
                        Button { onOpen(event) } label: { DayEventRow(event: event, dag: day) }
                            .buttonStyle(.plain)
                            .hendelsemeny(event) { onOpen(event) }
                    } else {
                        NavigationLink { EventDetailView(eventID: event.id) } label: { DayEventRow(event: event, dag: day) }
                            .hendelsemeny(event) { apen = event }
                    }
                }
    }

    private var title: String {
        KalFmt.nb("EEEE d. MMMM").string(from: day).capitalizedFirst
    }

}

extension EnvironmentValues {
    /// Av i Hjemmes kalenderfliser (Tor 27.12.2026). Almanakk og Brev viser kalendernavnet som før.
    @Entry var visKalendernavn: Bool = true
    /// Luft mellom måneden og dagen på den brede skjermen, med dagen som et avrundet kort. Bare Hjemme setter den (Tor
    /// 28.12.2026); uten den er det en strek imellom, som før.
    @Entry var dagskort: CGFloat? = nil
}

/// Én hendelse i dagslista (arket og panelet på den indre skjermen)
struct DayEventRow: View {
    let event: CalEvent
    /// Dagen raden står under. Begynte hendelsen før den, vises «til 10:00» i stedet for gårsdagens klokkeslett.
    var dag: Date? = nil
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.colorScheme) private var scheme
    @Environment(\.visKalendernavn) private var visKalendernavn

    var body: some View {
        let cal = calendar.calendar(event.calendarKey)
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.erForslag ? Color.orange : (cal?.color ?? Theme.accent))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(event.title).font(.body.weight(.medium))
                Text(timeText).font(.subheadline).foregroundStyle(.secondary)
                if let location = event.location, !location.isEmpty {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if event.erForslag {
                    Label("Åpne i Gjøreliste", systemImage: "arrow.up.forward.app").font(.caption).foregroundStyle(.orange)
                }
                if visKalendernavn, let cal {
                    Text(cal.name).font(.caption2).foregroundStyle(cal.text(for: scheme))
                }
            }
            Spacer(minLength: 0)
            if AlarmMerker.gjelder(event) {
                AlarmKnapp(event: event)
            }
        }
        .padding(.vertical, event.erForslag ? 6 : 2)
        .padding(.horizontal, event.erForslag ? 6 : 0)
        .modifier(ForslagHvis(event.erForslag))
        .contentShape(Rectangle())
    }

    /// Med dato over midnatt og sluttdag for flerdags heldag (gjennomgang 7.12.2026)
    private var timeText: String { dag.map { KalFmt.tid(event, paa: $0) } ?? KalFmt.tid(event) }
}

/// «Husk alarm» på kommende digitale møter (Tor 7.12.2026). Trykk åpner Klokke på Alarmer og merker alarmen som satt.
struct AlarmKnapp: View {
    let event: CalEvent
    @ObservedObject private var merker = AlarmMerker.shared

    var body: some View {
        let satt = merker.erSatt(event)
        Button {
            #if os(iOS)
            AlarmMerker.apneKlokke()
            #endif
            merker.merkSatt(event)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "alarm").font(.title3)
                Text(satt ? "Satt" : "Husk alarm").font(.caption2)
            }
            .foregroundStyle(satt ? Color.green : Color.orange)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .frame(minWidth: 44, minHeight: 44)
            .background((satt ? Color.green : Color.orange).opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.selection, trigger: satt)
        .accessibilityLabel(satt ? "Alarm satt. Åpne Klokke" : "Husk alarm. Åpne Klokke")
    }
}

extension Notification.Name {
    /// «I dag» i søylen: måneden ruller til i dag (design-review 30.11.2026). Brukes av Almanakk; Brev kan sende den også.
    static let almanakkIDag = Notification.Name("almanakk.idag")
}
